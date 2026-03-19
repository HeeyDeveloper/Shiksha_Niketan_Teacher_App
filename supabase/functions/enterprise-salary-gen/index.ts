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

const SalaryRequestSchema = z.object({
  user_id: z.string().uuid().optional(), // If null, process all active
  month: z.number().min(1).max(12),
  year: z.number().min(2000).max(2100),
  force_refresh: z.boolean().default(false)
});

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  const startTime = Date.now();
  const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
  const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!; // Use service role for batch/system ops
  const supabase = createClient(supabaseUrl, supabaseKey);

  try {
    // 1. Security Check (Admin Only)
    const adminUser = await validateAdmin(
      supabase,
      req.headers.get('Authorization') ?? '',
    );

    // 2. Input Validation
    const body = await req.json();
    const result = SalaryRequestSchema.safeParse(body);
    if (!result.success) {
      return createEnterpriseResponse('error', 'INVALID_INPUT', 'Invalid request payload', result.error.format());
    }
    const { user_id, month, year, force_refresh } = result.data;
    const monthYear = `${year}-${String(month).padStart(2, '0')}-01`;

    // 3. Batch vs Single User
    const targetUsers = user_id ? [user_id] : await getActiveStaff(supabase);
    let processedCount = 0;

    for (const uid of targetUsers) {
      const jobKey = `salary_gen:${year}:${month}:${uid}:${LOGIC_VERSION}`;
      
      // 4. Idempotency Check
      const { data: existingJob } = await supabase
        .from('job_logs')
        .select('id, status')
        .eq('job_key', jobKey)
        .maybeSingle();

      if (existingJob?.status === 'completed' && !force_refresh) continue;

      // 5. Start Processing Job
      const { data: job } = await supabase.from('job_logs').upsert({
        job_name: 'calculate-salary',
        job_key: jobKey,
        status: 'processing',
        logic_version: LOGIC_VERSION,
        payload: { uid, month, year }
      }).select().single();

      try {
        // 6. Core Logic (Prorated Base + Deductions)
        // Note: For brevity, this assumes a helper function calculateSalaryResult
        const salaryData = await calculateSalaryDetails(supabase, uid, month, year);

        // 7. Atomic Write (Using transaction-like sequence with job log status)
        const { error: upsertError } = await supabase.from('salaries').upsert({
          user_id: uid,
          month_year: monthYear,
          base_salary: salaryData.base,
          bonus: salaryData.bonus,
          deductions: salaryData.deductions,
          net_salary: salaryData.net,
          is_approved: false,
          logic_version: LOGIC_VERSION // Requires addition to schema
        }, { onConflict: 'user_id, month_year, academic_year_id' });

        if (upsertError) throw upsertError;

        // 8. Log Audit & Update Job
        await logAudit(supabase, 'GENERATE_SALARY', 'salaries', uid, adminUser.id, salaryData, LOGIC_VERSION);
        await supabase.from('job_logs').update({ status: 'completed', completed_at: new Date().toISOString() }).eq('id', job.id);
        
        processedCount++;
      } catch (err) {
        console.error(`Failed to process salary for ${uid}:`, err);
        await supabase.from('job_logs').update({ status: 'failed', error_message: err.message }).eq('id', job.id);
        // Move to Dead Letter Queue
        await supabase.from('dead_jobs').insert({
          original_job_id: job.id,
          job_name: 'calculate-salary',
          payload: { uid, month, year },
          last_error: err.message,
          retry_count: 0,
          max_retries: 3
        });
      }
    }

    // 9. Log Metrics
    await logToCronMetrics(supabase, 'calculate-salary', true, processedCount, startTime);

    return createEnterpriseResponse('success', 'SALARY_GENERATED', `Successfully processed ${processedCount} records.`, { processed: processedCount });

  } catch (err: any) {
    console.error('[Enterprise-Salary-Gen] Fatal Error:', err.message);
    return createEnterpriseResponse('error', 'INTERNAL_ERROR', err.message);
  }
});

async function getActiveStaff(supabase: any) {
  const { data } = await supabase.from('profiles').select('id').neq('role', 'admin');
  return data?.map((p: any) => p.id) || [];
}

async function calculateSalaryDetails(supabase: any, uid: string, month: number, year: number) {
  // Mock logic porting from SalaryCalculator
  const { data: profile } = await supabase.from('profiles').select('basic_salary').eq('id', uid).single();
  const base = Number(profile?.basic_salary || 0);
  
  // Simplified logic for brevity in this step
  // In real implementation, this fetching attendance, penalties etc.
  return {
    base,
    bonus: 0,
    deductions: 0,
    net: base,
    meta: { version: LOGIC_VERSION, timestamp: new Date().toISOString() }
  };
}
