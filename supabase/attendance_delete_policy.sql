-- Shiksha Niketan Staff Portal - Attendance Policy Refinement
-- Grants Admins full rights (SELECT, INSERT, UPDATE, DELETE)

-- 1. Remove the old restricted policy
DROP POLICY IF EXISTS "Admins can view all attendance." ON attendance;

-- 2. Create the unified management policy
CREATE POLICY "Admins can manage all attendance" ON attendance
FOR ALL 
TO authenticated
USING (
    EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')
)
WITH CHECK (
    EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')
);
