-- Shiksha Niketan Staff Portal - Supabase Schema
-- Designed for Free Tier Compatibility

-- Enable Extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. ENUMS
CREATE TYPE user_role AS ENUM ('admin', 'teacher', 'accountant');
CREATE TYPE attendance_status AS ENUM ('present', 'absent', 'half_day', 'late');
CREATE TYPE salary_type AS ENUM ('fixed', 'per_day', 'per_hour');

-- 2. ACADEMIC YEARS
CREATE TABLE academic_years (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    year_name TEXT NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    is_active BOOLEAN DEFAULT false,
    is_locked BOOLEAN DEFAULT false,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 3. PROFILES (Extends Auth Users)
CREATE TABLE profiles (
    id UUID REFERENCES auth.users ON DELETE CASCADE PRIMARY KEY,
    email TEXT UNIQUE NOT NULL,
    full_name TEXT,
    role user_role DEFAULT 'teacher',
    salary_type salary_type DEFAULT 'fixed',
    avatar_url TEXT,
    must_change_password BOOLEAN DEFAULT true,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 4. SHIFTS
CREATE TABLE shifts (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    late_after_time TIME NOT NULL,
    minimum_full_day_hours DECIMAL DEFAULT 8,
    minimum_half_day_hours DECIMAL DEFAULT 4,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 5. TEACHER SHIFT ASSIGNMENTS
CREATE TABLE teacher_shift_assignments (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
    shift_id UUID REFERENCES shifts(id) ON DELETE CASCADE,
    valid_from DATE DEFAULT CURRENT_DATE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 6. CALENDAR
CREATE TABLE calendar (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE CASCADE,
    date DATE NOT NULL,
    type TEXT CHECK (type IN ('holiday', 'working_day', 'half_day')),
    description TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(date, academic_year_id)
);

-- 7. ATTENDANCE
CREATE TABLE attendance (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE CASCADE,
    date DATE NOT NULL DEFAULT CURRENT_DATE,
    check_in TIMESTAMP WITH TIME ZONE,
    check_out TIMESTAMP WITH TIME ZONE,
    status attendance_status DEFAULT 'absent',
    worked_hours DECIMAL DEFAULT 0,
    check_in_lat DECIMAL,
    check_in_lng DECIMAL,
    check_out_lat DECIMAL,
    check_out_lng DECIMAL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, date)
);

-- 8. STUDENTS
CREATE TABLE students (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    admission_no TEXT UNIQUE NOT NULL,
    full_name TEXT NOT NULL,
    father_name TEXT,
    mother_name TEXT,
    contact_no TEXT,
    address TEXT,
    photo_url TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 9. STUDENT ACADEMIC RECORDS
CREATE TABLE student_academic_records (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    student_id UUID REFERENCES students(id) ON DELETE CASCADE,
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE CASCADE,
    class_name TEXT NOT NULL,
    section TEXT NOT NULL,
    status TEXT DEFAULT 'active', -- active, promoted, TC issued
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 10. CHARGES PANEL (Class-wise settings)
CREATE TABLE charges_panel (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE CASCADE,
    class_name TEXT NOT NULL,
    fee_type TEXT NOT NULL, -- tuition, transport, admission, annual, book, uniform
    amount DECIMAL NOT NULL DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 11. UNIFORM PRICING
CREATE TABLE uniform_pricing (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE CASCADE,
    item_name TEXT NOT NULL, -- Shirt, Pant, Tie, Belt
    size TEXT,
    price DECIMAL NOT NULL DEFAULT 0
);

-- 12. FEE INVOICES
CREATE TABLE fee_invoices (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    student_id UUID REFERENCES students(id) ON DELETE CASCADE,
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE RESTRICT,
    month_year DATE NOT NULL,
    total_amount DECIMAL DEFAULT 0,
    paid_amount DECIMAL DEFAULT 0,
    due_amount DECIMAL DEFAULT 0,
    status TEXT DEFAULT 'unpaid', -- unpaid, partial, paid
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(student_id, month_year, academic_year_id)
);

-- 13. FEE PAYMENTS (Installments)
CREATE TABLE fee_payments (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    invoice_id UUID REFERENCES fee_invoices(id) ON DELETE CASCADE,
    amount DECIMAL NOT NULL,
    payment_method TEXT,
    receipt_no SERIAL,
    payment_date TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    remarks TEXT
);

-- 14. EXPENSES
CREATE TABLE expense_categories (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT UNIQUE NOT NULL
);

CREATE TABLE expenses (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    category_id UUID REFERENCES expense_categories(id) ON DELETE SET NULL,
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE CASCADE,
    amount DECIMAL NOT NULL,
    date DATE NOT NULL DEFAULT CURRENT_DATE,
    description TEXT,
    receipt_url TEXT,
    created_by UUID REFERENCES profiles(id),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 15. SALARIES
CREATE TABLE salaries (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE RESTRICT,
    month_year DATE NOT NULL,
    base_salary DECIMAL DEFAULT 0,
    bonus DECIMAL DEFAULT 0,
    deductions DECIMAL DEFAULT 0,
    net_salary DECIMAL DEFAULT 0,
    is_approved BOOLEAN DEFAULT false,
    is_locked BOOLEAN DEFAULT false,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, month_year, academic_year_id)
);

-- 16. AUDIT LOGS
CREATE TABLE audit_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES profiles(id),
    action_type TEXT NOT NULL,
    module_name TEXT NOT NULL,
    record_id TEXT,
    old_value JSONB,
    new_value JSONB,
    reason TEXT,
    timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 17. NOTIFICATIONS
CREATE TABLE notifications (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    message TEXT NOT NULL,
    type TEXT,
    is_read BOOLEAN DEFAULT false,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 18. SCHOOL CONFIG (Location for Geo-fencing)
CREATE TABLE school_config (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    school_name TEXT NOT NULL DEFAULT 'Shiksha Niketan',
    latitude DECIMAL NOT NULL,
    longitude DECIMAL NOT NULL,
    allowed_radius_meters INTEGER DEFAULT 50,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 19. FUNCTIONS & TRIGGERS

-- Automatically Mark Absent for missing check-outs
CREATE OR REPLACE FUNCTION mark_absent_on_missing_checkout()
RETURNS void AS $$
BEGIN
    -- Update incomplete attendance records from previous days
    UPDATE attendance
    SET status = 'absent', worked_hours = 0
    WHERE check_out IS NULL 
    AND date < CURRENT_DATE
    AND status != 'absent';
    
    -- Could add audit logging here
END;
$$ LANGUAGE plpgsql;

-- Trigger to log profile changes
CREATE OR REPLACE FUNCTION log_profile_changes()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO audit_logs (user_id, action_type, module_name, record_id, old_value, new_value)
    VALUES (auth.uid(), TG_OP, 'profiles', NEW.id::text, row_to_json(OLD), row_to_json(NEW));
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_log_profile_changes
AFTER UPDATE ON profiles
FOR EACH ROW EXECUTE FUNCTION log_profile_changes();

-- RLS POLICIES

-- Profiles
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public profiles are viewable by everyone." ON profiles FOR SELECT USING (true);
CREATE POLICY "Admins can update all profiles." ON profiles FOR UPDATE USING (
    EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')
);
CREATE POLICY "Users can update own profile." ON profiles FOR UPDATE USING (auth.uid() = id);

-- Attendance
ALTER TABLE attendance ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins can view all attendance." ON attendance FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')
);
CREATE POLICY "Teachers can view own attendance." ON attendance FOR SELECT USING (user_id = auth.uid());
CREATE POLICY "Teachers can insert own attendance." ON attendance FOR INSERT WITH CHECK (user_id = auth.uid());
CREATE POLICY "Teachers can update own attendance check-out." ON attendance FOR UPDATE USING (user_id = auth.uid());

-- Fee Invoices
ALTER TABLE fee_invoices ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins can manage fees." ON fee_invoices FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')
);

-- Continue policies for other tables...

-- STORAGE BUCKETS (Note: Buckets must be created in Dashboard first)
-- Run these after creating 'profiles' bucket in Supabase Dashboard

-- Allow public access to profile pictures
CREATE POLICY "Public Access"
ON storage.objects FOR SELECT
USING ( bucket_id = 'profiles' );

-- Allow admins to upload and update profile pictures
CREATE POLICY "Admins can upload profile pictures"
ON storage.objects FOR INSERT
WITH CHECK (
    bucket_id = 'profiles' AND
    EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')
);

CREATE POLICY "Admins can update profile pictures"
ON storage.objects FOR UPDATE
USING (
    bucket_id = 'profiles' AND
    EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')
);

CREATE POLICY "Admins can delete profile pictures"
ON storage.objects FOR DELETE
USING (
    bucket_id = 'profiles' AND
    EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')
);
