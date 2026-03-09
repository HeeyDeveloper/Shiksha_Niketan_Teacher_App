-- 
-- RPC FUNCTIONS FOR FEE AUTOMATION (Auth Proxy - VERSION 3)
-- 
-- These functions allow the Flutter app to trigger billing workflows 
-- via a secure database call, bypassing client-side JWT issues.
-- Added support for force_month parameter to fix timezone issues.
--

CREATE OR REPLACE FUNCTION rpc_generate_monthly_fees(force_month text DEFAULT NULL)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER -- Runs with elevated privileges
AS $$
DECLARE
  request_id bigint;
  payload jsonb;
BEGIN
  payload := jsonb_build_object('forceMonth', force_month);

  -- pg_net returns a bigint (request_id) for the background task
  SELECT net.http_post(
    url := 'https://advoenboowngwkquoywi.supabase.co/functions/v1/generate-monthly-fees',
    headers := '{"Authorization":"Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImFkdm9lbmJvb3duZ3drcXVveXdpIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc3MTc4Mjk3MCwiZXhwIjoyMDg3MzU4OTcwfQ.RmVDd914jVL4iM1-OmoSF2l5Uty1aob_6czJcEggVjo","Content-Type":"application/json"}'::jsonb,
    body := payload
  ) INTO request_id;
  
  RETURN json_build_object('success', true, 'request_id', request_id);
END;
$$;

CREATE OR REPLACE FUNCTION rpc_send_fee_reminders(type text DEFAULT 'first')
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER -- Runs with elevated privileges
AS $$
DECLARE
  request_id bigint;
  payload jsonb;
BEGIN
  payload := jsonb_build_object('type', type);

  -- pg_net returns a bigint (request_id) for the background task
  SELECT net.http_post(
    url := 'https://advoenboowngwkquoywi.supabase.co/functions/v1/fee-reminder',
    headers := '{"Authorization":"Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImFkdm9lbmJvb3duZ3drcXVveXdpIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc3MTc4Mjk3MCwiZXhwIjoyMDg3MzU4OTcwfQ.RmVDd914jVL4iM1-OmoSF2l5Uty1aob_6czJcEggVjo","Content-Type":"application/json"}'::jsonb,
    body := payload
  ) INTO request_id;
  
  RETURN json_build_object('success', true, 'request_id', request_id);
END;
$$;
