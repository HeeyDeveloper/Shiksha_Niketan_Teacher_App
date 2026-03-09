-- Rule 6: Add phone field to profiles for WhatsApp notifications
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS phone TEXT;

-- Update RLS if necessary (it usually inherits from table)
-- But we should ensure admins can update it
COMMENT ON COLUMN profiles.phone IS 'Contact number for WhatsApp notifications';