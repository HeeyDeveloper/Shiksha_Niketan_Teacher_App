-- Migration to add department to profiles for advanced filtering
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS department TEXT;

-- Update existing profiles with a default value if needed
UPDATE profiles SET department = 'General' WHERE department IS NULL;
