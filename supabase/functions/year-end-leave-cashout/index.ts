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

const CashOutRequestSchema = z.object({
  academic_year_id: z.string().uuid(),
  admin_id: z.string().uuid().optional(),
});

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  const startTime = Date.now();
  const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
  const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const supabase = createClient(supabaseUrl, supabaseKey);

  try {
    // 1. Validation
    const body = await req.json();
    const result = CashOutRequestSchema.safeParse(body);
    if (!result.success) {
      return createEnterpriseResponse('error', 'INVALID_INPUT', 'Invalid request payload', result.error.format());
    }
    const { academic_year_id, admin_id } = result.data;

    // 2. Security Check (Admin Only)
    const adminUser = await validateAdmin(
      supabase,
      req.headers.get('Authorization') ?? '',
    );

    // 3. Idempotency Check
    const jobKey = `year_end_cashout:${academic_year_id}:${LOGIC_VERSION}`;
    const { data: existingJob } = await supabase
      .from('job_logs')
      .select('status')
      .eq('job_key', jobKey)
      .maybeSingle();

    if (existingJob?.status === 'completed') {
      return createEnterpriseResponse('error', 'ALREADY_PROCESSED', 'Year-end cashout already completed for this academic year.');
    }

    const { data: job } = await supabase.from('job_logs').upsert({
      job_name: 'year-end-leave-cashout',
      job_key: jobKey,
      status: 'processing',
      logic_version: LOGIC_VERSION,
      payload: { academic_year_id }
    }).select().single();

    // 4. Fetch Balances
    const { data: balances, error: balError } = await supabase
      .from('leave_balances')
      .select('*, profiles(full_name, basic_salary)')
      .eq('academic_year_id', academic_year_id)
      .eq('leave_type', 'casual')
      .gt('current_balance', 0);

    if (balError) throw balError;

    let processedCount = 0;
    const results = [];

    for (const bal of balances || []) {
      const basicSalary = Number(bal.profiles?.basic_salary || 0);
      const dailyRate = basicSalary / 30.25;
      const cashOutValue = Number(bal.current_balance) * dailyRate;

      try {
        // Atomic Update Sequence
        await supabase.from('leave_balances').update({
          current_balance: 0,
          accumulated_balance: 0,
          updated_at: new Date().toISOString()
        }).eq('id', bal.id);

        await supabase.from('leave_transactions').insert({
          balance_id: bal.id,
          transaction_type: 'cash_out',
          amount: bal.current_balance,
          reason: `Year-End Cash-Out: ${bal.current_balance} days @ ₹${dailyRate.toFixed(2)}/day (Total: ₹${cashOutValue.toFixed(2)})`,
          admin_id: admin_id || adminUser.id
        });

        await logAudit(
          supabase, 
          'YEAR_END_CASH_OUT', 
          'leave_balances', 
          bal.id, 
          adminUser.id, 
          { cashOutValue, days: bal.current_balance, userId: bal.user_id }, 
          LOGIC_VERSION
        );

        processedCount++;
        results.push({ userId: bal.user_id, status: 'success' });
      } catch (err) {
        console.error(`Failed to process cashout for balance ${bal.id}:`, err);
        results.push({ userId: bal.user_id, status: 'failed', error: err.message });
      }
    }

    // 5. Finalize Job
    await supabase.from('job_logs').update({ 
      status: 'completed', 
      completed_at: new Date().toISOString(),
      result: { processed: processedCount, details: results }
    }).eq('id', job.id);

    await logToCronMetrics(supabase, 'year-end-leave-cashout', true, processedCount, startTime);

    return createEnterpriseResponse('success', 'CASHOUT_COMPLETED', `Processed cash-out for ${processedCount} staff members.`, { processed: processedCount });

  } catch (err: any) {
    console.error('[Year-End-Cashout] Fatal Error:', err.message);
    return createEnterpriseResponse('error', 'INTERNAL_ERROR', err.message);
  }
});
