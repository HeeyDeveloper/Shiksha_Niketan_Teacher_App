-- Shiksha Niketan - Attendance & Leave System Updates

-- 1. Create Enums for Leaves
DO $$ BEGIN
    CREATE TYPE leave_status AS ENUM ('pending', 'approved', 'rejected');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE leave_type AS ENUM ('sick', 'casual', 'emergency', 'maternity', 'paternity', 'other');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

-- 2. Update Attendance Table with required fields
ALTER TABLE attendance 
ADD COLUMN IF NOT EXISTS remarks TEXT,
ADD COLUMN IF NOT EXISTS is_sandwich_applied BOOLEAN DEFAULT false,
ADD COLUMN IF NOT EXISTS modified_by UUID REFERENCES profiles(id);

-- 3. Create Leave Requests Table
CREATE TABLE IF NOT EXISTS leave_requests (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
    leave_type leave_type NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    reason TEXT NOT NULL,
    status leave_status DEFAULT 'pending',
    admin_remarks TEXT,
    applied_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    reviewed_at TIMESTAMP WITH TIME ZONE,
    reviewed_by UUID REFERENCES profiles(id),
    
    CONSTRAINT valid_dates CHECK (end_date >= start_date)
);

-- 4. Calendar Improvements
ALTER TABLE calendar ADD COLUMN IF NOT EXISTS is_long_vacation BOOLEAN DEFAULT false;

-- 5. RLS Policies for Leaves
ALTER TABLE leave_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own leaves" ON leave_requests;
CREATE POLICY "Users can view own leaves" 
ON leave_requests FOR SELECT 
USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can apply for leaves" ON leave_requests;
CREATE POLICY "Users can apply for leaves" 
ON leave_requests FOR INSERT 
WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Admins can view all leaves" ON leave_requests;
CREATE POLICY "Admins can view all leaves" 
ON leave_requests FOR SELECT 
USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

DROP POLICY IF EXISTS "Admins can update leaves" ON leave_requests;
CREATE POLICY "Admins can update leaves" 
ON leave_requests FOR UPDATE 
USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

-- 6. Indices for better performance
CREATE INDEX IF NOT EXISTS idx_leave_requests_user_date ON leave_requests(user_id, start_date, end_date);
CREATE INDEX IF NOT EXISTS idx_attendance_user_date ON attendance(user_id, date);
