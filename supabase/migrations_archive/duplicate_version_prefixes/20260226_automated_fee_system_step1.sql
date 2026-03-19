-- ========================================================
-- Step 1: Automated Fee System Relational Structure
-- Author: Antigravity
-- ========================================================

-- 1. Create Parents Table
CREATE TABLE IF NOT EXISTS public.parents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    parent_name TEXT NOT NULL,
    phone_number TEXT NOT NULL,
    alternate_phone TEXT,
    email TEXT,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

-- 2. Update Students Table
-- Adding parent_id (foreign key) and balance tracking fields
ALTER TABLE public.students 
ADD COLUMN IF NOT EXISTS parent_id UUID REFERENCES public.parents(id) ON DELETE SET NULL;

ALTER TABLE public.students 
ADD COLUMN IF NOT EXISTS total_fee NUMERIC(15,2) DEFAULT 0;

ALTER TABLE public.students 
ADD COLUMN IF NOT EXISTS current_balance NUMERIC(15,2) DEFAULT 0;

-- 3. Update Fee Payments Table
-- Adding direct student link and balance snapshot fields
ALTER TABLE public.fee_payments 
ADD COLUMN IF NOT EXISTS student_id UUID REFERENCES public.students(id) ON DELETE CASCADE;

ALTER TABLE public.fee_payments 
ADD COLUMN IF NOT EXISTS previous_balance NUMERIC(15,2) DEFAULT 0;

ALTER TABLE public.fee_payments 
ADD COLUMN IF NOT EXISTS remaining_balance NUMERIC(15,2) DEFAULT 0;

-- Optional: If invoice_id is still used but we want to make it nullable
-- ALTER TABLE public.fee_payments ALTER COLUMN invoice_id DROP NOT NULL;

-- 4. Enable Row Level Security
ALTER TABLE public.parents ENABLE ROW LEVEL SECURITY;

-- 5. RLS Policies for Parents
CREATE POLICY "parents_admin_all" ON public.parents
    FOR ALL USING (current_user_role() = 'admin');

CREATE POLICY "parents_read" ON public.parents
    FOR SELECT USING (TRUE); -- Allow authenticated users to browse parents for selection

-- 6. Indexes for Performance
CREATE INDEX IF NOT EXISTS idx_students_parent ON public.students(parent_id);
CREATE INDEX IF NOT EXISTS idx_fee_payments_student ON public.fee_payments(student_id);
CREATE INDEX IF NOT EXISTS idx_parents_phone ON public.parents(phone_number);
