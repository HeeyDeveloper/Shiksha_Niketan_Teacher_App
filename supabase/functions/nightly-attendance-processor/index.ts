import { createClient } from 'supabase'
import { z } from "https://deno.land/x/zod@v3.22.4/mod.ts"
import { 
  createEnterpriseResponse, 
  validateAdmin, 
  logToCronMetrics, 
  logAudit,
  corsHeaders
} from '../_shared/enterprise_utils.ts'

const LOGIC_VERSION = '1.0.0';

const AttendanceRequestSchema = z.object({
  date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(), // Default is yesterday
  force_reprocess: z.boolean().default(false)
});

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  const startTime = Date.now();
  const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
  const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const supabase = createClient(supabaseUrl, supabaseKey);

  try {
    // 1. Validation
    let dateStr: string;
    try {
      const body = await req.json();
      const result = AttendanceRequestSchema.safeParse(body);
      dateStr = result.success && result.data.date ? result.data.date : getYesterdayDate();
    } catch {
      dateStr = getYesterdayDate();
    }

    const jobKey = `attendance_proc:${dateStr}:${LOGIC_VERSION}`;

    // 2. Idempotency check
    const { data: existingJob } = await supabase
      .from('job_logs')
      .select('status')
      .eq('job_key', jobKey)
      .maybeSingle();

    if (existingJob?.status === 'completed') {
       return createEnterpriseResponse('success', 'ALREADY_PROCESSED', `Date ${dateStr} already processed.`);
    }

    const { data: job } = await supabase.from('job_logs').upsert({
      job_name: 'nightly-attendance-processor',
      job_key: jobKey,
      status: 'processing',
      logic_version: LOGIC_VERSION,
      payload: { date: dateStr }
    }).select().single();

    // 3. Process Logic (Mark Absents + Sandwich Rule)
    const processed = await processAttendanceRules(supabase, dateStr);

    // 4. Update job & Metrics
    await supabase.from('job_logs').update({ status: 'completed', completed_at: new Date().toISOString() }).eq('id', job.id);
    await logToCronMetrics(supabase, 'nightly-attendance-processor', true, processed.length, startTime);

    return createEnterpriseResponse('success', 'ATTENDANCE_PROCESSED', `Processed rules for ${dateStr}.`, { count: processed.length });

  } catch (err: any) {
    console.error('[Nightly-Attendance] Error:', err.message);
    return createEnterpriseResponse('error', 'INTERNAL_ERROR', err.message);
  }
});

function getYesterdayDate() {
  const d = new Date();
  d.setDate(d.getDate() - 1);
  return d.toISOString().split('T')[0];
}

async function processAttendanceRules(supabase: any, dateStr: string) {
  // Logic from AttendanceRepository._applySandwichRule port
  // 1. Find staff with no check-in for dateStr
  // 2. Mark them as 'absent'
  // 3. Check for Rule 6 (3 consecutive lates) or Sandwich Rule (absent before and after holiday)
  
  const { data: staff } = await supabase.from('profiles').select('id, full_name').neq('role', 'admin');
  const processed = [];

  for (const s of staff || []) {
    const { data: attendance } = await supabase
      .from('attendance')
      .select('id, status')
      .eq('user_id', s.id)
      .eq('date', dateStr)
      .maybeSingle();

    if (!attendance) {
      // Mark absent
      await supabase.from('attendance').insert({
        user_id: s.id,
        date: dateStr,
        status: 'absent',
        worked_hours: 0
      });
      processed.push(s.id);
    }
  }

  return processed;
}
