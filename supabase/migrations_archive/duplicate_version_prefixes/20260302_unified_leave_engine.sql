-- Unified Leave Engine: Policy Configuration Table
CREATE TABLE IF NOT EXISTS leave_policy_configuration (
    leave_type TEXT PRIMARY KEY, -- sick, casual, emergency, etc.
    display_name TEXT NOT NULL,
    is_limited BOOLEAN DEFAULT true,
    academic_year_limit NUMERIC DEFAULT 0,
    monthly_accrual_amount NUMERIC DEFAULT 0,
    accrual_eligibility_min_days INTEGER DEFAULT 0,
    max_carry_forward NUMERIC DEFAULT 0,
    salary_deduction_rule TEXT DEFAULT 'unpaid' CHECK (salary_deduction_rule IN ('paid', 'unpaid')),
    documentation_required_days INTEGER DEFAULT 0,
    reversal_behavior TEXT DEFAULT 'credit_back' CHECK (reversal_behavior IN ('credit_back', 'no_reversion')),
    is_active BOOLEAN DEFAULT true,
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Enable Realtime
ALTER PUBLICATION supabase_realtime ADD TABLE leave_policy_configuration;

-- Populate Initial Default Policies
INSERT INTO leave_policy_configuration 
(leave_type, display_name, is_limited, academic_year_limit, monthly_accrual_amount, accrual_eligibility_min_days, salary_deduction_rule, reversal_behavior)
VALUES
('casual', 'Casual Leave', true, 12, 1, 15, 'paid', 'credit_back'),
('sick', 'Sick Leave', true, 8, 0, 0, 'unpaid', 'no_reversion'),
('emergency', 'Emergency Leave', false, 0, 0, 0, 'unpaid', 'no_reversion'),
('maternity', 'Maternity Leave', true, 90, 0, 0, 'paid', 'credit_back'),
('paternity', 'Paternity Leave', true, 15, 0, 0, 'paid', 'credit_back'),
('unpaid_emergency', 'Unpaid Emergency', false, 0, 0, 0, 'unpaid', 'no_reversion'),
('other', 'Other', false, 0, 0, 0, 'unpaid', 'no_reversion')
ON CONFLICT (leave_type) DO NOTHING;

-- Policies for Admin Control
ALTER TABLE leave_policy_configuration ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admins can manage leave policies" 
ON leave_policy_configuration FOR ALL 
USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

CREATE POLICY "Everyone can view leave policies" 
ON leave_policy_configuration FOR SELECT 
TO authenticated 
USING (true);
