-- Add date_of_joining to profiles table
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS date_of_joining DATE;

-- Update existing profiles to have a default joining date if needed (optional)
-- UPDATE profiles SET date_of_joining = CURRENT_DATE WHERE date_of_joining IS NULL;
