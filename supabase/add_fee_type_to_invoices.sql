-- 1. Add missing columns to fee_invoices (if not already added)
ALTER TABLE public.fee_invoices 
ADD COLUMN IF NOT EXISTS fee_type TEXT,
ADD COLUMN IF NOT EXISTS remarks TEXT;

-- 2. Drop the restrictive unique constraint that prevents multiple invoices per month
-- This allows one student to have separate invoices for 'tuition', 'admission', 'books', etc.
ALTER TABLE public.fee_invoices 
DROP CONSTRAINT IF EXISTS fee_invoices_student_id_month_year_academic_year_id_key;

-- 3. Add a more flexible unique constraint (student + month + year + fee_type)
-- This prevents accidental DUPLICATE tuition invoices while allowing different types of charges.
ALTER TABLE public.fee_invoices
ADD CONSTRAINT fee_invoices_type_unique 
UNIQUE (student_id, month_year, academic_year_id, fee_type);

-- 4. Backfill existing records
UPDATE public.fee_invoices 
SET fee_type = 'tuition', remarks = 'Monthly Tuition Fee' 
WHERE fee_type IS NULL;
