-- Add enrollment_date to students table
ALTER TABLE students ADD COLUMN IF NOT EXISTS enrollment_date DATE DEFAULT CURRENT_DATE;

COMMENT ON COLUMN students.enrollment_date IS 'The official date the student was enrolled in the school.';
