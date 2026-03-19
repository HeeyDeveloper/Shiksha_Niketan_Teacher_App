-- Migration to add missing columns to leave_requests table
-- Added: is_half_day, is_admin_applied, previous_status, leave_source

ALTER TABLE leave_requests 
ADD COLUMN IF NOT EXISTS is_half_day BOOLEAN DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS is_admin_applied BOOLEAN DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS previous_status TEXT,
ADD COLUMN IF NOT EXISTS leave_source TEXT;

-- Index for performance on common queries
CREATE INDEX IF NOT EXISTS idx_leave_requests_user_date ON leave_requests (user_id, start_date);
