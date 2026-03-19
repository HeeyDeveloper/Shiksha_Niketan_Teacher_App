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

const AccrualRequestSchema = z.object({
  month: z.number().min(1).max(12).optional(),
  year: z.number().min(2000).max(2100).optional(),
  force_reprocess: z.boolean().default(false)
});

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  const startTime = Date.now();
  const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
  const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const supabase = createClient(supabaseUrl, supabaseKey);

  try {
    // 1. Resolve Target Month (Default to previous month)
    const now = new Date();
    const targetDate = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    
    let month = targetDate.getMonth() + 1;
    let year = targetDate.getFullYear();

    try {
      const body = await req.json();
      const result = AccrualRequestSchema.safeParse(body);
      if (result.success) {
        if (result.data.month) month = result.data.month;
        if (result.data.year) year = result.data.year;
      }
    } catch { /* Use defaults */ }

    const monthKey = `${year}-${String(month).padStart(2, '0')}`;
    const jobKey = `leave_accrual:${monthKey}:${LOGIC_VERSION}`;

    // 2. Idempotency Check
    const { data: existingJob } = await supabase
      .from('job_logs')
      .select('status')
      .eq('job_key', jobKey)
      .maybeSingle();

    if (existingJob?.status === 'completed' && !req.headers.get('x-force-refresh')) {
      return createEnterpriseResponse('success', 'ALREADY_PROCESSED', `Accrual for ${monthKey} already completed.`);
    }

    const { data: job } = await supabase.from('job_logs').upsert({
      job_name: 'monthly-leave-accrual',
      job_key: jobKey,
      status: 'processing',
      logic_version: LOGIC_VERSION,
      payload: { month, year, monthKey }
    }).select().single();

    // 3. Fetch Policy
    const { data: policy } = await supabase
      .from('leave_policy_configuration')
      .select('*')
      .eq('leave_type', 'casual')
      .eq('is_active', true)
      .single();

    if (!policy || policy.monthly_accrual_amount <= 0) {
      throw new Error("No active CL policy with monthly accrual enabled.");
    }

    // 4. Fetch Active Academic Year
    const { data: activeAY } = await supabase
      .from('academic_years')
      .select('id')
      .eq('is_active', true)
      .single();

    if (!activeAY) throw new Error("No active academic year found.");

    // 5. Process Staff
    const staff = await getActiveStaff(supabase);
    let creditedCount = 0;

    for (const s of staff) {
      const status = await checkEligibility(supabase, s.id, activeAY.id, month, year, policy);
      
      if (status.eligible) {
        await creditLeave(supabase, s.id, activeAY.id, monthKey, policy.monthly_accrual_amount, status.reason);
        creditedCount++;
      } else {
        await recordIneligibility(supabase, s.id, activeAY.id, monthKey, status.status, status.reason);
      }
    }

    // 6. Finalize
    await supabase.from('job_logs').update({ 
      status: 'completed', 
      completed_at: new Date().toISOString(),
      result: { credited: creditedCount }
    }).eq('id', job.id);

    await logToCronMetrics(supabase, 'monthly-leave-accrual', true, creditedCount, startTime);

    return createEnterpriseResponse('success', 'ACCRUAL_COMPLETED', `Successfully processed accruals for ${monthKey}.`, { credited: creditedCount });

  } catch (err: any) {
    console.error('[Monthly-Accrual] Fatal Error:', err.message);
    return createEnterpriseResponse('error', 'INTERNAL_ERROR', err.message);
  }
});

async function getActiveStaff(supabase: any) {
  const { data } = await supabase.from('profiles').select('id').neq('role', 'admin');
  return data || [];
}

async function checkEligibility(supabase: any, userId: string, ayId: string, month: number, year: number, policy: any) {
  const monthKey = `${year}-${String(month).padStart(2, '0')}`;
  
  // 1. Holiday Check
  const hCount = await countMonthHolidays(supabase, month, year);
  if (hCount >= policy.max_holidays_for_accrual) {
    return { eligible: false, status: 'blocked_by_holiday', reason: `High holidays count (${hCount}) in ${monthKey}` };
  }

  // 2. Worked Days Check
  const workedDays = await countWorkedDays(supabase, userId, monthKey);
  if (workedDays < 15) {
    return { eligible: false, status: 'insufficient_work', reason: `Only ${workedDays} days worked in ${monthKey}` };
  }

  // 3. Prev Month Check
  const prevDate = new Date(year, month - 2, 1);
  const prevHCount = await countMonthHolidays(supabase, prevDate.getMonth() + 1, prevDate.getFullYear());
  if (prevHCount >= policy.max_holidays_for_accrual) {
    return { eligible: false, status: 'blocked_by_prev_month', reason: `Previous month had high holidays (${prevHCount})` };
  }

  return { eligible: true, reason: `Meets Rule 6: 15+ worked days and < ${policy.max_holidays_for_accrual} holidays.` };
}

async function countMonthHolidays(supabase: any, month: number, year: number) {
  const start = `${year}-${String(month).padStart(2, '0')}-01`;
  const end = new Date(year, month, 0).toISOString().split('T')[0];

  const { data: holidays } = await supabase
    .from('campus_calendar')
    .select('date, override_by_admin')
    .eq('day_type', 'Holiday')
    .gte('date', start)
    .lte('date', end);

  let count = 0;
  for (const h of holidays || []) {
    const d = new Date(h.date);
    if (d.getDay() === 0) continue; // Sunday doesn't count towards the 4-holiday limit
    if (h.override_by_admin) continue;
    count++;
  }
  return count;
}

async function countWorkedDays(supabase: any, userId: string, monthKey: string) {
  const { data: attendance } = await supabase
    .from('attendance')
    .select('status')
    .eq('user_id', userId)
    .like('date', `${monthKey}%`);

  let worked = 0;
  for (const a of attendance || []) {
    if (a.status === 'present' || a.status === 'late') worked += 1;
    else if (a.status === 'half_day') worked += 0.5;
  }
  return worked;
}

async function creditLeave(supabase: any, userId: string, ayId: string, monthKey: string, amount: number, reason: string) {
  const { data: balance } = await supabase
    .from('leave_balances')
    .select('*')
    .eq('user_id', userId)
    .eq('academic_year_id', ayId)
    .eq('leave_type', 'casual')
    .maybeSingle();

  if (!balance) {
    const { data: newBal } = await supabase.from('leave_balances').insert({
      user_id: userId,
      academic_year_id: ayId,
      leave_type: 'casual',
      current_balance: amount,
      accumulated_balance: amount,
      monthly_accruals: { [monthKey]: 'credited' }
    }).select().single();

    await supabase.from('leave_transactions').insert({
      balance_id: newBal.id,
      transaction_type: 'credit',
      amount,
      reason
    });
  } else {
    const updatedAccruals = { ...balance.monthly_accruals, [monthKey]: 'credited' };
    await supabase.from('leave_balances').update({
      current_balance: Number(balance.current_balance) + amount,
      accumulated_balance: Number(balance.accumulated_balance) + amount,
      monthly_accruals: updatedAccruals,
      updated_at: new Date().toISOString()
    }).eq('id', balance.id);

    await supabase.from('leave_transactions').insert({
      balance_id: balance.id,
      transaction_type: 'credit',
      amount,
      reason
    });
  }
}

async function recordIneligibility(supabase: any, userId: string, ayId: string, monthKey: string, status: string, reason: string) {
  const { data: balance } = await supabase
    .from('leave_balances')
    .select('*')
    .eq('user_id', userId)
    .eq('academic_year_id', ayId)
    .eq('leave_type', 'casual')
    .maybeSingle();

  if (balance) {
    const updatedAccruals = { ...balance.monthly_accruals, [monthKey]: status };
    await supabase.from('leave_balances').update({
      monthly_accruals: updatedAccruals,
      updated_at: new Date().toISOString()
    }).eq('id', balance.id);
  }
}
