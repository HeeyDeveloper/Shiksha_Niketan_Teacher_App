-- Add Admin Override columns to attendance table
ALTER TABLE attendance 
ADD COLUMN IF NOT EXISTS is_admin_override BOOLEAN DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS admin_id UUID REFERENCES profiles(id),
ADD COLUMN IF NOT EXISTS override_timestamp TIMESTAMPTZ,
ADD COLUMN IF NOT EXISTS previous_status TEXT,
ADD COLUMN IF NOT EXISTS override_reason TEXT,
ADD COLUMN IF NOT EXISTS original_check_in TIMESTAMP WITH TIME ZONE,
ADD COLUMN IF NOT EXISTS original_check_out TIMESTAMP WITH TIME ZONE;

-- Create an index to quickly find overrides if needed
CREATE INDEX IF NOT EXISTS idx_attendance_is_admin_override ON attendance(is_admin_override) WHERE is_admin_override = TRUE;

-- Update RLS: Allow admins to update attendance
-- (Existing policies might already cover this via profiles role check, but let's ensure)
DO $$ 
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies 
        WHERE tablename = 'attendance' AND policyname = 'Admins can update attendance records'
    ) THEN
        CREATE POLICY "Admins can update attendance records" ON attendance
        FOR UPDATE TO authenticated
        USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));
    END IF;
END $$;
