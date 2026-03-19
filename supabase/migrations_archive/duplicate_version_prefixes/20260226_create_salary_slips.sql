-- ========================================================
-- Create Salary Slips and Related Tables
-- Standardized for Shiksha Niketan ERP Payslip Feature
-- Includes 'bonus' and 'salary_type' as per UI structure
-- ========================================================

-- 1. Create Salary Slips Table
CREATE TABLE IF NOT EXISTS public.salary_slips (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    employee_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    salary_type TEXT DEFAULT 'monthly', -- monthly, daily, hourly
    basic_salary NUMERIC(15,2) NOT NULL DEFAULT 0,
    number_of_referred_students INTEGER DEFAULT 0,
    incentive_amount NUMERIC(15,2) DEFAULT 0,
    bonus NUMERIC(15,2) DEFAULT 0, -- Bonus / Incentive
    total_working_days INTEGER DEFAULT 0,
    paid_leaves INTEGER DEFAULT 0,
    unpaid_leaves INTEGER DEFAULT 0,
    leave_deduction_amount NUMERIC(15,2) DEFAULT 0,
    advance_money NUMERIC(15,2) DEFAULT 0,
    miscellaneous NUMERIC(15,2) DEFAULT 0,
    total_earnings NUMERIC(15,2) NOT NULL DEFAULT 0,
    total_deductions NUMERIC(15,2) NOT NULL DEFAULT 0,
    net_pay NUMERIC(15,2) NOT NULL DEFAULT 0,
    status TEXT DEFAULT 'draft', -- draft, approved
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

-- 2. Create Salary Additional Deductions Table
CREATE TABLE IF NOT EXISTS public.salary_additional_deductions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    salary_slip_id UUID NOT NULL REFERENCES public.salary_slips(id) ON DELETE CASCADE,
    category TEXT NOT NULL,
    amount NUMERIC(15,2) NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now()
);

-- 3. Create Penalty Appeals Table (if not exists)
CREATE TABLE IF NOT EXISTS public.penalty_appeals (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    salary_id UUID NOT NULL REFERENCES public.salary_slips(id) ON DELETE CASCADE,
    penalty_type TEXT,
    amount NUMERIC(15,2),
    appeal_reason TEXT,
    status TEXT DEFAULT 'pending', -- pending, approved, rejected
    admin_remarks TEXT,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

-- 4. Enable Row Level Security
ALTER TABLE public.salary_slips ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.salary_additional_deductions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.penalty_appeals ENABLE ROW LEVEL SECURITY;

-- 5. RLS Policies for Salary Slips
DROP POLICY IF EXISTS "salary_slips_admin_all" ON public.salary_slips;
CREATE POLICY "salary_slips_admin_all" ON public.salary_slips
    FOR ALL USING (current_user_role() = 'admin');

DROP POLICY IF EXISTS "salary_slips_self_read" ON public.salary_slips;
CREATE POLICY "salary_slips_self_read" ON public.salary_slips
    FOR SELECT USING (employee_id = auth.uid());

-- 6. RLS Policies for Additional Deductions
DROP POLICY IF EXISTS "additional_deductions_admin_all" ON public.salary_additional_deductions;
CREATE POLICY "additional_deductions_admin_all" ON public.salary_additional_deductions
    FOR ALL USING (current_user_role() = 'admin');

DROP POLICY IF EXISTS "additional_deductions_self_read" ON public.salary_additional_deductions;
CREATE POLICY "additional_deductions_self_read" ON public.salary_additional_deductions
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM public.salary_slips 
            WHERE id = salary_additional_deductions.salary_slip_id 
            AND employee_id = auth.uid()
        )
    );

-- 7. RLS Policies for Penalty Appeals
DROP POLICY IF EXISTS "penalty_appeals_admin_all" ON public.penalty_appeals;
CREATE POLICY "penalty_appeals_admin_all" ON public.penalty_appeals
    FOR ALL USING (current_user_role() = 'admin');

DROP POLICY IF EXISTS "penalty_appeals_self_read" ON public.penalty_appeals;
CREATE POLICY "penalty_appeals_self_read" ON public.penalty_appeals
    FOR SELECT USING (user_id = auth.uid());

DROP POLICY IF EXISTS "penalty_appeals_self_insert" ON public.penalty_appeals;
CREATE POLICY "penalty_appeals_self_insert" ON public.penalty_appeals
    FOR INSERT WITH CHECK (user_id = auth.uid());

-- 8. Add Indexes
CREATE INDEX IF NOT EXISTS idx_salary_slips_employee ON public.salary_slips(employee_id);
CREATE INDEX IF NOT EXISTS idx_salary_slips_dates ON public.salary_slips(start_date, end_date);
CREATE INDEX IF NOT EXISTS idx_additional_deductions_slip ON public.salary_additional_deductions(salary_slip_id);
CREATE INDEX IF NOT EXISTS idx_penalty_appeals_user ON public.penalty_appeals(user_id);
