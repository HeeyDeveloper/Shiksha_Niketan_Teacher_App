-- Shiksha Niketan - Features 8, 9, 10 Implementation

-- 1. Seed System Settings for Overrides
INSERT INTO system_settings (id, value) 
VALUES 
    ('sandwich_rule_config', '{"enabled": true}'),
    ('attendance_freeze_config', '{"frozen_until": null}')
ON CONFLICT (id) DO NOTHING;

-- 2. Create Attendance Correction Request Table
CREATE TABLE IF NOT EXISTS attendance_corrections (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
    attendance_id UUID REFERENCES attendance(id) ON DELETE CASCADE,
    request_date DATE NOT NULL,
    reason TEXT NOT NULL,
    original_status attendance_status,
    requested_status attendance_status,
    status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
    admin_remarks TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 3. Ensure columns in attendance (already partially handled but for completeness)
ALTER TABLE attendance ADD COLUMN IF NOT EXISTS is_sandwich_applied BOOLEAN DEFAULT false;
ALTER TABLE attendance ADD COLUMN IF NOT EXISTS correction_status TEXT; -- Link to latest correction state

-- 4. RLS for Corrections
ALTER TABLE attendance_corrections ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own corrections" ON attendance_corrections;
CREATE POLICY "Users can view own corrections" ON attendance_corrections
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can submit own corrections" ON attendance_corrections;
CREATE POLICY "Users can submit own corrections" ON attendance_corrections
    FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Admins can manage all corrections" ON attendance_corrections;
CREATE POLICY "Admins can manage all corrections" ON attendance_corrections
    FOR ALL USING (
        EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')
    );

-- INDEXES
CREATE INDEX IF NOT EXISTS idx_corrections_user_id ON attendance_corrections(user_id);
CREATE INDEX IF NOT EXISTS idx_corrections_attendance_id ON attendance_corrections(attendance_id);
CREATE INDEX IF NOT EXISTS idx_corrections_status ON attendance_corrections(status);
