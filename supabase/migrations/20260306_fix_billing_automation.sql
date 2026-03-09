-- ========================================================
-- Billing Automation Fix: Daily Reminders & Settings Sync
-- Migration: 20260306_fix_billing_automation.sql
-- ========================================================

-- 1. Ensure default settings exist in system_settings if not already present
INSERT INTO public.system_settings (id, value)
VALUES ('billing_config', '{
    "auto_monthly_charges": true,
    "auto_reminders": true,
    "reminder_days": [1, 25],
    "whatsapp_template_name": "fee_statement_notification",
    "reminder_template": "Here is the latest fee statement for [Student Name]:\n• Previous Dues: ₹[Previous Dues]\n• Current Month Charges: ₹[Monthly Debit]\n• Amount Paid: ₹[Monthly Credit]\n\nTotal Outstanding Balance: ₹[Outstanding]"
}'::jsonb)
ON CONFLICT (id) DO NOTHING;

-- 2. Clean up old hardcoded cron jobs
SELECT cron.unschedule('fee-reminder-1st');
SELECT cron.unschedule('fee-reminder-11th');
SELECT cron.unschedule('fee-reminder-25th');

-- 3. Schedule Daily Fee Reminder Checker
-- This job runs every day at 8:00 AM IST (2:30 AM UTC).
-- The Edge Function will check if "today" is a scheduled reminder day.
SELECT cron.schedule(
  'daily-fee-reminder-check',
  '30 2 * * *',
  $$
    SELECT net.http_post(
      url := 'https://advoenboowngwkquoywi.supabase.co/functions/v1/fee-reminder',
      headers := '{"Authorization":"Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImFkdm9lbmJvb3duZ3drcXVveXdpIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc3MTc4Mjk3MCwiZXhwIjoyMDg3MzU4OTcwfQ.RmVDd914jVL4iM1-OmoSF2l5Uty1aob_6czJcEggVjo","Content-Type":"application/json"}'::jsonb,
      body := '{"type":"daily_check"}'::jsonb
    )
  $$
);

-- 4. Ensure Auto-generate Monthly Fee job is still valid (runs on 1st)
-- No changes needed to 'auto-generate-monthly-fees' cron, 
-- but we will update the Edge Function it calls to check the toggle.
