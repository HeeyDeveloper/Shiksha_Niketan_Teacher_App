-- ========================================================
-- Fix Admin Leave Transaction RLS Error
-- Migration: 20260307_fix_admin_leave_transaction_rls.sql
-- ========================================================

-- Ensure the leave_transactions table exists
CREATE TABLE IF NOT EXISTS public.leave_transactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    balance_id UUID REFERENCES public.leave_balances(id) ON DELETE CASCADE,
    transaction_type TEXT CHECK (transaction_type IN ('credit', 'debit', 'adjustment', 'cash_out')),
    amount NUMERIC NOT NULL,
    reason TEXT,
    admin_id UUID REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Enable RLS on leave_transactions if not already enabled
ALTER TABLE public.leave_transactions ENABLE ROW LEVEL SECURITY;

-- Drop existing admin/management policies if any exist to ensure a clean state
DROP POLICY IF EXISTS "Admins can view all transactions" ON public.leave_transactions;
DROP POLICY IF EXISTS "Admins can manage transactions" ON public.leave_transactions;

-- Re-create the read policy for admins (usually exists, but making sure)
CREATE POLICY "Admins can view all transactions" ON public.leave_transactions
    FOR SELECT USING (public.current_user_role() = 'admin');

-- Add the missing policy that allows admins to insert/update/delete transactions
-- This is critical for the "Adjust casual" feature in the Leave Console
CREATE POLICY "Admins can manage transactions" ON public.leave_transactions
    FOR ALL USING (public.current_user_role() = 'admin');

-- ======================================================
-- VERIFY OUTPUT
-- ======================================================
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check 
FROM pg_policies 
WHERE tablename = 'leave_transactions';
