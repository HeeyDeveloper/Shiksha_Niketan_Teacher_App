-- Rule 6: Automation for Missing Checkouts
-- This function marks any "Checked In" employee as "Absent" if they haven't checked out by midnight.

CREATE OR REPLACE FUNCTION mark_absent_on_missing_checkout()
RETURNS void AS $$
BEGIN
    -- Update attendance records that were never checked out for today
    UPDATE attendance
    set status = 'absent',
        notes = COALESCE(notes, '') || ' [System: Auto-absent due to missing checkout]'
    WHERE status = 'present'
      AND check_out IS NULL
      AND date = CURRENT_DATE;

    RAISE NOTICE 'Auto-absent process completed for today.';
END;
$$ LANGUAGE plpgsql;

-- To schedule this, run these two lines in Supabase SQL Editor:
-- CREATE EXTENSION IF NOT EXISTS pg_cron;
-- SELECT cron.schedule('0 0 * * *', $$ SELECT mark_absent_on_missing_checkout(); $$);
