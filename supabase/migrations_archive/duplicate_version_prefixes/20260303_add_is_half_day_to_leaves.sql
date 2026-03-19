-- Add is_half_day column to leave_requests table
ALTER TABLE leave_requests ADD COLUMN IF NOT EXISTS is_half_day BOOLEAN DEFAULT FALSE;

-- Update RLS policies if necessary (usually not needed for just adding a column, 
-- but ensuring the table remains accessible)
COMMENT ON COLUMN leave_requests.is_half_day IS 'Indicates if the leave request is for a half-day (0.5 days deduction).';
