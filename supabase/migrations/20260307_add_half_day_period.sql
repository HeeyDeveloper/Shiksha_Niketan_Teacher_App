-- ========================================================
-- Add Half-Day Period columns
-- Migration: 20260307_add_half_day_period.sql
-- ========================================================

-- Add half_day_period to leave_requests
-- Allowed values: 'first_half', 'second_half', null
ALTER TABLE public.leave_requests
ADD COLUMN IF NOT EXISTS half_day_period TEXT CHECK (half_day_period IN ('first_half', 'second_half'));

-- Comment on column
COMMENT ON COLUMN public.leave_requests.half_day_period IS 'Indicates which half of the day the leave is for, if is_half_day is true';
