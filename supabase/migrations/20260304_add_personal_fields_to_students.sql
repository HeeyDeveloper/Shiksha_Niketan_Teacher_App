-- Add DOB, Gender, and Address columns to students table
ALTER TABLE students ADD COLUMN IF NOT EXISTS dob DATE;
ALTER TABLE students ADD COLUMN IF NOT EXISTS gender TEXT;
ALTER TABLE students ADD COLUMN IF NOT EXISTS address TEXT;

-- Add comments for clarity
COMMENT ON COLUMN students.dob IS 'Date of birth of the student.';
COMMENT ON COLUMN students.gender IS 'Gender of the student (Male, Female, Other).';
COMMENT ON COLUMN students.address IS 'Residential address of the student.';
