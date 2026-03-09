-- Add approved_amount to penalty_appeals
ALTER TABLE public.penalty_appeals 
ADD COLUMN IF NOT EXISTS approved_amount NUMERIC(15,2);

-- Update RLS if needed (already broad enough from previous migration but good to be explicit for new column if there were specific column-level RLS, which there isn't)
