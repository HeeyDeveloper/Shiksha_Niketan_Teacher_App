-- Migration to add 'cancelled' to leave_status enum
-- Author: Antigravity
-- Date: 2026-03-03

ALTER TYPE leave_status ADD VALUE IF NOT EXISTS 'cancelled';

-- Ensure users can update their own pending leaves to cancelled
-- (Although "leave_self_rw" from 20260226_rls_and_indexes.sql should cover this, 
-- we add it here just in case attendance_leave_update.sql's more restrictive policies are masking it)
DROP POLICY IF EXISTS "Users can cancel own pending leaves" ON leave_requests;
CREATE POLICY "Users can cancel own pending leaves"
ON leave_requests FOR UPDATE
TO authenticated
USING (auth.uid() = user_id AND status = 'pending')
WITH CHECK (auth.uid() = user_id AND status = 'cancelled');
