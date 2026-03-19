-- Resignation Management System
-- This migration sets up the resignations table and security policies.

CREATE TABLE IF NOT EXISTS resignations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    resignation_date DATE NOT NULL DEFAULT CURRENT_DATE,
    last_working_day DATE NOT NULL,
    reason TEXT NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('pending', 'approved', 'rejected')) DEFAULT 'pending',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    reviewed_by UUID REFERENCES profiles(id),
    review_notes TEXT,
    reviewed_at TIMESTAMPTZ

);

-- Ensure a user can't have multiple pending resignations
CREATE UNIQUE INDEX IF NOT EXISTS unique_pending_resignation ON resignations (user_id) WHERE (status = 'pending');

-- Enable RLS
ALTER TABLE resignations ENABLE ROW LEVEL SECURITY;

-- Policies
-- 1. Staff can view their own resignations
DROP POLICY IF EXISTS "Staff can view own resignations" ON resignations;
CREATE POLICY "Staff can view own resignations" ON resignations
    FOR SELECT USING (auth.uid() = user_id);

-- 2. Staff can insert their own resignations
DROP POLICY IF EXISTS "Staff can insert own resignations" ON resignations;
CREATE POLICY "Staff can insert own resignations" ON resignations
    FOR INSERT WITH CHECK (auth.uid() = user_id);

-- 3. Admins can view all resignations
DROP POLICY IF EXISTS "Admins can view all resignations" ON resignations;
CREATE POLICY "Admins can view all resignations" ON resignations
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM profiles 
            WHERE id = auth.uid() AND role = 'admin'
        )
    );

-- 4. Admins can update resignations (for approval/rejection)
DROP POLICY IF EXISTS "Admins can update resignations" ON resignations;
CREATE POLICY "Admins can update resignations" ON resignations
    FOR UPDATE USING (
        EXISTS (
            SELECT 1 FROM profiles 
            WHERE id = auth.uid() AND role = 'admin'
        )
    ) WITH CHECK (
        EXISTS (
            SELECT 1 FROM profiles 
            WHERE id = auth.uid() AND role = 'admin'
        )
    );

-- Index for performance
CREATE INDEX IF NOT EXISTS idx_resignations_user_id ON resignations(user_id);
CREATE INDEX IF NOT EXISTS idx_resignations_status ON resignations(status);
