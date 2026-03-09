-- Migration for Bulk Leave Support and Salary Deduction Fix
-- Author: Antigravity
-- Date: 2026-03-02

-- 1. Extend leave_requests table with audit columns
ALTER TABLE public.leave_requests 
ADD COLUMN IF NOT EXISTS applied_by_admin UUID REFERENCES public.profiles(id),
ADD COLUMN IF NOT EXISTS leave_source TEXT DEFAULT 'STAFF_PORTAL', -- 'STAFF_PORTAL' or 'ADMIN_CALENDAR'
ADD COLUMN IF NOT EXISTS is_admin_applied BOOLEAN DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS previous_status TEXT;

-- 2. Extend attendance table to track leave type for salary parity
ALTER TABLE public.attendance
ADD COLUMN IF NOT EXISTS leave_type TEXT; -- Stores 'casual', 'sick', etc. to distinguish paid vs unpaid in salary logs

-- 3. Comment for documentation
COMMENT ON COLUMN public.leave_requests.leave_source IS 'Source of the leave application (e.g., ADMIN_CALENDAR, STAFF_PORTAL)';
COMMENT ON COLUMN public.attendance.leave_type IS 'Stores the type of leave if the status is absent due to an approved leave';

-- 4. Update existing attendance records if possible (optional/safety)
-- No mandatory updates for past records needed unless specifically requested.
