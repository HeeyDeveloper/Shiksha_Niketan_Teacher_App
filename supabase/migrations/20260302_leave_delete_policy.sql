-- Migration to allow admins to delete leave requests
-- Author: Antigravity
-- Date: 2026-03-02

DROP POLICY IF EXISTS "Admins can delete leaves" ON leave_requests;
CREATE POLICY "Admins can delete leaves" 
ON leave_requests FOR DELETE 
USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

-- Also allow admins to delete attendance records (needed for cleaning up synced leaves)
DROP POLICY IF EXISTS "Admins can delete attendance" ON attendance;
CREATE POLICY "Admins can delete attendance" 
ON attendance FOR DELETE 
USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));
