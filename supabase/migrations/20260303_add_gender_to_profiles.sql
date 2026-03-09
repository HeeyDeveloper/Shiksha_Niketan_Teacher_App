-- Add gender column to profiles table
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS gender TEXT DEFAULT 'not_set';

-- Comment for clarity
COMMENT ON COLUMN profiles.gender IS 'Gender of the staff member (male, female, other, not_set)';
