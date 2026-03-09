-- Shiksha Niketan Staff Portal - Salary Schema Refinement
-- Resolves 'Sync Payroll' PostgrestException (missing metadata column)

DO $$ 
BEGIN
    -- 1. Add 'metadata' column for payroll breakdown
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salaries' AND column_name='metadata') THEN
        ALTER TABLE salaries ADD COLUMN metadata JSONB DEFAULT '{}'::jsonb;
    END IF;

    -- 2. Add 'status' column (replaces or supplements is_approved for workflow)
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salaries' AND column_name='status') THEN
        ALTER TABLE salaries ADD COLUMN status TEXT DEFAULT 'pending';
    END IF;

    -- 3. Add adjustment columns for appeals and corrections
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salaries' AND column_name='adjustment_amount') THEN
        ALTER TABLE salaries ADD COLUMN adjustment_amount DECIMAL DEFAULT 0;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salaries' AND column_name='adjustment_remarks') THEN
        ALTER TABLE salaries ADD COLUMN adjustment_remarks TEXT;
    END IF;

    -- 4. Add 'approved_at' for audit tracking
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salaries' AND column_name='approved_at') THEN
        ALTER TABLE salaries ADD COLUMN approved_at TIMESTAMP WITH TIME ZONE;
    END IF;

END $$;

-- Migrate data from is_approved to status if necessary
UPDATE salaries SET status = 'approved' WHERE is_approved = true AND status = 'pending';
UPDATE salaries SET status = 'pending' WHERE is_approved = false AND status = 'pending';
