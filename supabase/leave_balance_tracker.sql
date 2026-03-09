-- Feature 11: Leave Balance Tracker

-- 1. Create Leave Balances Table
CREATE TABLE IF NOT EXISTS leave_balances (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE CASCADE,
    leave_type TEXT NOT NULL,
    current_balance DECIMAL DEFAULT 0,
    accumulated_balance DECIMAL DEFAULT 0,
    monthly_accruals JSONB DEFAULT '{}', -- Store status per month: {"2024-03": "credited", "2024-04": "ineligible"}
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, academic_year_id, leave_type)
);

-- 2. Create Leave Transactions Table for Audit
CREATE TABLE IF NOT EXISTS leave_transactions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    balance_id UUID REFERENCES leave_balances(id) ON DELETE CASCADE,
    transaction_type TEXT CHECK (transaction_type IN ('credit', 'debit', 'adjustment', 'cash_out')),
    amount DECIMAL NOT NULL,
    reason TEXT,
    admin_id UUID REFERENCES profiles(id),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 3. Function to check CL eligibility for a specific month
CREATE OR REPLACE FUNCTION check_cl_eligibility(p_user_id UUID, p_academic_year_id UUID, p_date DATE)
RETURNS BOOLEAN AS $$
DECLARE
    v_holiday_count INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_holiday_count
    FROM calendar
    WHERE academic_year_id = p_academic_year_id
      AND EXTRACT(MONTH FROM date) = EXTRACT(MONTH FROM p_date)
      AND EXTRACT(YEAR FROM date) = EXTRACT(YEAR FROM p_date)
      AND type = 'holiday';
    
    RETURN v_holiday_count = 0;
END;
$$ LANGUAGE plpgsql;

-- 4. Enable RLS
ALTER TABLE leave_balances ENABLE ROW LEVEL SECURITY;
ALTER TABLE leave_transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own balances" ON leave_balances;
CREATE POLICY "Users can view own balances" ON leave_balances FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can initialize own balances" ON leave_balances;
CREATE POLICY "Users can initialize own balances" ON leave_balances FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update own accruals" ON leave_balances;
CREATE POLICY "Users can update own accruals" ON leave_balances FOR UPDATE USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Admins can view all balances" ON leave_balances;
CREATE POLICY "Admins can view all balances" ON leave_balances FOR SELECT USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

DROP POLICY IF EXISTS "Admins can manage balances" ON leave_balances;
CREATE POLICY "Admins can manage balances" ON leave_balances FOR ALL USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

DROP POLICY IF EXISTS "Users can view own transactions" ON leave_transactions;
CREATE POLICY "Users can view own transactions" ON leave_transactions FOR SELECT USING (EXISTS (SELECT 1 FROM leave_balances WHERE id = leave_transactions.balance_id AND user_id = auth.uid()));

DROP POLICY IF EXISTS "Users can record own initialization" ON leave_transactions;
CREATE POLICY "Users can record own initialization" ON leave_transactions FOR INSERT WITH CHECK (EXISTS (SELECT 1 FROM leave_balances WHERE id = leave_transactions.balance_id AND user_id = auth.uid()));

DROP POLICY IF EXISTS "Admins can view all transactions" ON leave_transactions;
CREATE POLICY "Admins can view all transactions" ON leave_transactions FOR SELECT USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));
