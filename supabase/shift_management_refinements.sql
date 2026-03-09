-- Shiksha Niketan - Feature 13: Shift Management System Refinements

-- 1. Add assigned_shift_id to profiles for direct mapping
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS assigned_shift_id UUID REFERENCES shifts(id) ON DELETE SET NULL;

-- 2. Ensure shifts have required threshold columns (if not already present)
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS minimum_full_day_hours DECIMAL DEFAULT 8;
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS minimum_half_day_hours DECIMAL DEFAULT 4;

-- 3. Add reporting flags to attendance
ALTER TABLE attendance ADD COLUMN IF NOT EXISTS is_late BOOLEAN DEFAULT false;
ALTER TABLE attendance ADD COLUMN IF NOT EXISTS is_early_exit BOOLEAN DEFAULT false;

-- 3. Audit Logging for Shift Assignments
CREATE OR REPLACE FUNCTION log_shift_assignment_changes()
RETURNS TRIGGER AS $$
BEGIN
    IF (OLD.assigned_shift_id IS DISTINCT FROM NEW.assigned_shift_id) THEN
        INSERT INTO audit_logs (user_id, action_type, module_name, record_id, old_value, new_value, reason)
        VALUES (auth.uid(), 'SHIFT_UPDATE', 'PROFILES', NEW.id::text, 
                jsonb_build_object('shift_id', OLD.assigned_shift_id), 
                jsonb_build_object('shift_id', NEW.assigned_shift_id),
                'Manual shift assignment update');
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_log_shift_assignment_changes ON profiles;
CREATE TRIGGER trigger_log_shift_assignment_changes
AFTER UPDATE ON profiles
FOR EACH ROW EXECUTE FUNCTION log_shift_assignment_changes();
