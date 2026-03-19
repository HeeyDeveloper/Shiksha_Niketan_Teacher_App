-- Migration: Fix Leave Balance RLS
-- Allows teachers to auto-initialize their own Casual Leave (CL) on first visit.

-- 1. Leave Balances RLS
DROP POLICY IF EXISTS "Users can view own balances" ON leave_balances;
CREATE POLICY "Users can view own balances" ON leave_balances FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can initialize own balances" ON leave_balances;
CREATE POLICY "Users can initialize own balances" ON leave_balances FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update own accruals" ON leave_balances;
CREATE POLICY "Users can update own accruals" ON leave_balances FOR UPDATE USING (auth.uid() = user_id);

-- 2. Leave Transactions RLS
DROP POLICY IF EXISTS "Users can view own transactions" ON leave_transactions;
CREATE POLICY "Users can view own transactions" ON leave_transactions FOR SELECT USING (
    EXISTS (SELECT 1 FROM leave_balances WHERE id = leave_transactions.balance_id AND user_id = auth.uid())
);

DROP POLICY IF EXISTS "Users can record own initialization" ON leave_transactions;
CREATE POLICY "Users can record own initialization" ON leave_transactions FOR INSERT WITH CHECK (
    EXISTS (SELECT 1 FROM leave_balances WHERE id = leave_transactions.balance_id AND user_id = auth.uid())
);
