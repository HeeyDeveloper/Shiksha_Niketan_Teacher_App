-- Migration: 20260308_event_notifications_enhanced.sql
-- ========================================================

-- 0. ENABLE REALTIME FOR EVENTS (CRITICAL FOR DASHBOARD)
-- This ensures the UI updates instantly when any event is modified.
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;
END $$;

-- Add tables to replication safely
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' AND tablename = 'campus_events'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE campus_events;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' AND tablename = 'event_types'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE event_types;
    END IF;
END $$;

-- 1. Function to insert a notification for an event to target users
CREATE OR REPLACE FUNCTION public.fn_notify_event_targets(
    event_row RECORD,
    reminder_val INTEGER,
    is_immediate BOOLEAN DEFAULT false
) RETURNS void AS $$
DECLARE
    u RECORD;
    final_title TEXT;
    final_message TEXT;
BEGIN
    -- Prepare personalized message
    final_title := CASE 
        WHEN is_immediate THEN 'New Event Today: ' || event_row.event_name
        ELSE event_row.notification_title_template 
    END;

    final_message := replace(
        replace(
            replace(event_row.reminder_message_template, '{event_name}', event_row.event_name),
            '{event_date}', to_char(event_row.start_date, 'DD Mon YYYY')
        ),
        '{location}', COALESCE(event_row.location, 'TBA')
    );

    IF is_immediate THEN
        final_message := 'ALET: ' || final_message;
    END IF;

    -- Iterate through target users based on visibility_scope
    FOR u IN 
        SELECT id FROM public.profiles
        WHERE 
            (event_row.visibility_scope = 'All Users')
            OR (event_row.visibility_scope = 'Staff Only' AND role::TEXT IN ('teacher', 'accountant', 'office_staff', 'inventory_manager', 'admin'))
            OR (event_row.visibility_scope = 'Admin Only' AND role::TEXT = 'admin')
    LOOP
        -- Prevent duplicates using the tracking table
        IF NOT EXISTS (
            SELECT 1 FROM public.event_reminders_sent 
            WHERE event_id = event_row.id AND user_id = u.id AND reminder_day = reminder_val
        ) THEN
            -- Insert Notification
            INSERT INTO public.notifications (user_id, title, message, type, is_read)
            VALUES (u.id, final_title, final_message, 'calendar', false);

            -- Mark as Sent
            INSERT INTO public.event_reminders_sent (event_id, user_id, reminder_day)
            VALUES (event_row.id, u.id, reminder_val);
        END IF;
    END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 2. Trigger for immediate "Today" notifications
CREATE OR REPLACE FUNCTION public.trg_immediate_event_notification()
RETURNS TRIGGER AS $$
BEGIN
    -- If event is for today and reminders are enabled
    IF NEW.start_date = CURRENT_DATE AND NEW.reminder_enabled = true AND NEW.event_status = 'Scheduled' THEN
        -- Send notification (reminder_day = 0 means "same day")
        PERFORM public.fn_notify_event_targets(NEW, 0, true);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_immediate_event_notification_trigger ON public.campus_events;
CREATE TRIGGER trg_immediate_event_notification_trigger
AFTER INSERT OR UPDATE ON public.campus_events
FOR EACH ROW
EXECUTE FUNCTION public.trg_immediate_event_notification();

-- 3. Procedure for "At-Time" and frequent checking
-- This will be scheduled to run every 15 minutes
CREATE OR REPLACE FUNCTION public.proc_process_event_reminders_frequent()
RETURNS void AS $$
DECLARE
    r RECORD;
    reminder_val INTEGER;
BEGIN
    FOR r IN 
        SELECT * FROM public.campus_events
        WHERE reminder_enabled = true 
          AND event_status = 'Scheduled'
          AND start_date = CURRENT_DATE
          -- Only check if the event hasn't started yet or started very recently
          -- Time check: current_time is within 15 minutes of start_time
          AND (start_time::time <= (current_time + interval '15 minutes'))
          AND (start_time::time >= (current_time - interval '5 minutes'))
    LOOP
        -- Use reminder_day = -1 to track "At Time" notifications
        PERFORM public.fn_notify_event_targets(r, -1, false);
    END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 4. Schedule the job to run every 15 minutes
-- First, drop the old daily job if we want to replace it or just add this one
-- SELECT cron.unschedule('event-reminders-daily');

SELECT cron.schedule(
  'event-reminders-frequent',
  '*/15 * * * *',
  'SELECT public.proc_process_event_reminders_frequent()'
);
