-- Feature 1: Late Fee Penalty
-- Table for configurable system settings
CREATE TABLE IF NOT EXISTS system_settings (
    id TEXT PRIMARY KEY,
    value JSONB NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Seed late fee setting
INSERT INTO system_settings (id, value) 
VALUES ('late_fee_config', '{"amount": 50, "day_of_month": 10}')
ON CONFLICT (id) DO NOTHING;

-- Add late_fee_amount to fee_invoices
ALTER TABLE fee_invoices ADD COLUMN IF NOT EXISTS late_fee_amount DOUBLE PRECISION DEFAULT 0;

-- Feature 2: Teacher Phone Usage Penalty & Appeals
-- Table for teacher appeals against penalties
CREATE TABLE IF NOT EXISTS penalty_appeals (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES profiles(id) NOT NULL,
    salary_id UUID REFERENCES salaries(id),
    penalty_type TEXT NOT NULL, -- e.g., 'phone_usage', 'late_login'
    amount DOUBLE PRECISION NOT NULL,
    appeal_reason TEXT NOT NULL,
    status TEXT DEFAULT 'pending', -- pending, approved, rejected
    admin_response TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Add adjustments to salaries table
ALTER TABLE salaries ADD COLUMN IF NOT EXISTS adjustment_amount DOUBLE PRECISION DEFAULT 0;
ALTER TABLE salaries ADD COLUMN IF NOT EXISTS adjustment_remarks TEXT;
