-- Update Fee Generation Cron Schedule to Daily
-- The edge function now handles the specific generation day check internally.

-- 1. Unschedule the old monthly job
SELECT cron.unschedule('auto-generate-monthly-fees');

-- 2. Schedule the new daily job (runs at 1:00 AM UTC / 6:30 AM IST)
SELECT cron.schedule(
  'auto-generate-monthly-fees',
  '0 1 * * *',
  $$
    SELECT net.http_post(
      url := 'https://advoenboowngwkquoywi.supabase.co/functions/v1/generate-monthly-fees',
      headers := '{"Authorization":"Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImFkdm9lbmJvb3duZ3drcXVveXdpIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc3MTc4Mjk3MCwiZXhwIjoyMDg3MzU4OTcwfQ.RmVDd914jVL4iM1-OmoSF2l5Uty1aob_6czJcEggVjo","Content-Type":"application/json"}'::jsonb
    )
  $$
);

-- Verify the update
SELECT jobname, schedule, command FROM cron.job WHERE jobname = 'auto-generate-monthly-fees';
