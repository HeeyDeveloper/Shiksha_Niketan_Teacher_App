-- Fix for broken trigger after column rename in 20260302_saturday_shift_automation.sql

CREATE OR REPLACE FUNCTION log_shift_assignment_changes()
RETURNS TRIGGER AS $$
BEGIN
    -- Only log if any of the three shift assignments have changed
    IF (OLD.weekday_shift_id IS DISTINCT FROM NEW.weekday_shift_id) OR
       (OLD.saturday_shift_id IS DISTINCT FROM NEW.saturday_shift_id) OR
       (OLD.holiday_working_shift_id IS DISTINCT FROM NEW.holiday_working_shift_id) THEN
        
        INSERT INTO audit_logs (user_id, action_type, module_name, record_id, old_value, new_value, reason)
        VALUES (auth.uid(), 'SHIFT_UPDATE', 'PROFILES', NEW.id::text, 
                jsonb_build_object(
                    'weekday_shift_id', OLD.weekday_shift_id,
                    'saturday_shift_id', OLD.saturday_shift_id,
                    'holiday_working_shift_id', OLD.holiday_working_shift_id
                ), 
                jsonb_build_object(
                    'weekday_shift_id', NEW.weekday_shift_id,
                    'saturday_shift_id', NEW.saturday_shift_id,
                    'holiday_working_shift_id', NEW.holiday_working_shift_id
                ),
                'Triple-tier shift assignment update');
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;
