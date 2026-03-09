-- ========================================================
-- Automated Financial Ledger & Notification Settings
-- Migration: 20260304_automated_ledger_and_notifications.sql
-- ========================================================

-- 1. Unified Financial Ledger View
-- This unifies Debits (Invoices) and Credits (Payments)
CREATE OR REPLACE VIEW public.financial_ledger AS
SELECT 
    student_id,
    month_year::timestamp as transaction_date,
    'DEBIT' as type,
    COALESCE(fee_type, 'Monthly Fee') as category,
    total_amount as amount,
    COALESCE(remarks, 'Monthly Fee for ' || to_char(month_year::timestamp, 'Month YYYY')) as description,
    id::text as reference_id,
    created_at
FROM public.fee_invoices
UNION ALL
SELECT 
    student_id,
    payment_date::timestamp as transaction_date,
    'CREDIT' as type,
    'Fee Payment' as category,
    amount_paid as amount,
    'Fee Payment via ' || payment_mode as description,
    id::text as reference_id,
    created_at
FROM public.fee_payments;

-- 3. Dynamic Balance Calculation Function
-- SUM(Debit) - SUM(Credit)
CREATE OR REPLACE FUNCTION public.rpc_get_student_balance(p_student_id UUID)
RETURNS NUMERIC 
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    total_debit NUMERIC;
    total_credit NUMERIC;
BEGIN
    SELECT COALESCE(SUM(amount), 0) INTO total_debit 
    FROM public.financial_ledger 
    WHERE student_id = p_student_id AND type = 'DEBIT';
    
    SELECT COALESCE(SUM(amount), 0) INTO total_credit 
    FROM public.financial_ledger 
    WHERE student_id = p_student_id AND type = 'CREDIT';
    
    RETURN total_debit - total_credit;
END;
$$;

-- 4. Update Student Balance Trigger Function
-- Automatically updates the 'current_balance' in students table for performance
-- even though it should be dynamic, we keep it for quick list view queries.
CREATE OR REPLACE FUNCTION public.fn_sync_student_balance()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE public.students
    SET current_balance = public.rpc_get_student_balance(
        CASE 
            WHEN TG_OP = 'DELETE' THEN OLD.student_id 
            ELSE NEW.student_id 
        END
    )
    WHERE id = (CASE WHEN TG_OP = 'DELETE' THEN OLD.student_id ELSE NEW.student_id END);
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- 5. Attach Triggers to Invoices and Payments
DROP TRIGGER IF EXISTS trg_sync_balance_invoices ON public.fee_invoices;
CREATE TRIGGER trg_sync_balance_invoices
AFTER INSERT OR UPDATE OR DELETE ON public.fee_invoices
FOR EACH ROW EXECUTE FUNCTION public.fn_sync_student_balance();

DROP TRIGGER IF EXISTS trg_sync_balance_payments ON public.fee_payments;
CREATE TRIGGER trg_sync_balance_payments
AFTER INSERT OR UPDATE OR DELETE ON public.fee_payments
FOR EACH ROW EXECUTE FUNCTION public.fn_sync_student_balance();

-- 6. Schedule Additional Cron Job for 25th Reminders
-- Note: 1st is already scheduled in cron_jobs.sql
SELECT cron.schedule(
  'fee-reminder-25th',
  '30 2 25 * *', -- 8:00 AM IST (2:30 AM UTC)
  $$
    SELECT net.http_post(
      url := 'https://advoenboowngwkquoywi.supabase.co/functions/v1/fee-reminder',
      headers := '{"Authorization":"Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImFkdm9lbmJvb3duZ3drcXVveXdpIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc3MTc4Mjk3MCwiZXhwIjoyMDg3MzU4OTcwfQ.RmVDd914jVL4iM1-OmoSF2l5Uty1aob_6czJcEggVjo","Content-Type":"application/json"}'::jsonb,
      body := '{"type":"twenty_fifth"}'::jsonb
    )
  $$
);
