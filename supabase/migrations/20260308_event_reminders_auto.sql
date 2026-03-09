-- ========================================================
-- Automated Event Reminders
-- Migration: 20260308_event_reminders_auto.sql
-- ========================================================

-- 1. Create a tracking table to prevent duplicate notifications
CREATE TABLE IF NOT EXISTS public.event_reminders_sent (
    id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    event_id uuid REFERENCES public.campus_events(id) ON DELETE CASCADE,
    user_id uuid REFERENCES public.profiles(id) ON DELETE CASCADE,
    reminder_day integer NOT NULL,
    sent_at timestamptz DEFAULT now(),
    UNIQUE(event_id, user_id, reminder_day)
);

-- 2. Procedure to process reminders
CREATE OR REPLACE FUNCTION public.proc_process_event_reminders()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    r RECORD;
    u RECORD;
    final_title TEXT;
    final_message TEXT;
    reminder_val INTEGER;
BEGIN
    -- Iterate through events that have reminders enabled
    FOR r IN 
        SELECT id, event_name, start_date, location, visibility_scope, 
               reminder_days, reminder_message_template, notification_title_template
        FROM public.campus_events
        WHERE reminder_enabled = true 
          AND event_status = 'Scheduled'
          AND start_date >= CURRENT_DATE
    LOOP
        -- Check each reminder day offset (e.g., 1 day before, 7 days before)
        FOREACH reminder_val IN ARRAY r.reminder_days
        LOOP
            -- Check if today is the day to send the reminder
            IF (r.start_date - reminder_val) = CURRENT_DATE THEN
                
                -- Identify target users based on visibility_scope
                FOR u IN 
                    SELECT id FROM public.profiles
                    WHERE 
                        (r.visibility_scope = 'All Users')
                        OR (r.visibility_scope = 'Staff Only' AND role::TEXT IN ('teacher', 'accountant', 'office_staff', 'inventory_manager', 'admin'))
                        OR (r.visibility_scope = 'Admin Only' AND role::TEXT = 'admin')
                LOOP
                    -- Check if we already sent this specific reminder to this user
                    IF NOT EXISTS (
                        SELECT 1 FROM public.event_reminders_sent 
                        WHERE event_id = r.id AND user_id = u.id AND reminder_day = reminder_val
                    ) THEN
                        
                        -- Prepare Personalized Message
                        final_title := r.notification_title_template;
                        final_message := replace(
                            replace(
                                replace(r.reminder_message_template, '{event_name}', r.event_name),
                                '{event_date}', to_char(r.start_date, 'DD Mon YYYY')
                            ),
                            '{location}', COALESCE(r.location, 'TBA')
                        );

                        -- Insert Notification
                        INSERT INTO public.notifications (user_id, title, message, type, is_read)
                        VALUES (u.id, final_title, final_message, 'calendar', false);

                        -- Mark as Sent
                        INSERT INTO public.event_reminders_sent (event_id, user_id, reminder_day)
                        VALUES (r.id, u.id, reminder_val);
                    END IF;
                END LOOP; -- Close Users loop
            END IF; -- Close Date check
        END LOOP; -- Close Reminder Days loop
    END LOOP; -- Close Events loop
END;
$$;

-- 3. Schedule the job to run daily at 7:30 AM IST (2:00 AM UTC)
-- Note: Requires pg_cron extension to be enabled in Supabase extensions
SELECT cron.schedule(
  'event-reminders-daily',
  '0 2 * * *',
  'SELECT public.proc_process_event_reminders()'
);
