-- Phase A: Fix Schema Mismatch in Profiles Table
ALTER TABLE profiles 
ADD COLUMN IF NOT EXISTS base_salary DECIMAL DEFAULT 0,
ADD COLUMN IF NOT EXISTS late_penalty_amount DECIMAL DEFAULT 50;

-- Comment for clarity
COMMENT ON COLUMN profiles.base_salary IS 'Monthly base salary of the staff member';
COMMENT ON COLUMN profiles.late_penalty_amount IS 'Deduction amount per late check-in';
