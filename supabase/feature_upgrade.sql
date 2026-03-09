-- 1. Transport Locations
CREATE TABLE IF NOT EXISTS transport_locations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    location_name TEXT UNIQUE NOT NULL,
    monthly_fee DECIMAL(10,2) NOT NULL DEFAULT 0,
    status TEXT DEFAULT 'active',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 2. Uniform Sizes logic
CREATE TABLE IF NOT EXISTS uniform_sizes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    size_name TEXT UNIQUE NOT NULL,
    shirt_pant_price DECIMAL(10,2) NOT NULL DEFAULT 0,
    lower_tshirt_price DECIMAL(10,2) NOT NULL DEFAULT 0,
    status TEXT DEFAULT 'active',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 3. Global Items (Tie, Belt, Socks)
CREATE TABLE IF NOT EXISTS global_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    item_name TEXT UNIQUE NOT NULL,
    price DECIMAL(10,2) NOT NULL DEFAULT 0,
    auto_assign BOOLEAN DEFAULT true,
    reassignable BOOLEAN DEFAULT true,
    status TEXT DEFAULT 'active',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Seed Global Items if empty
INSERT INTO global_items (item_name, price, auto_assign)
VALUES 
('Tie', 100.00, true),
('Belt', 100.00, true),
('Socks', 50.00, true)
ON CONFLICT (item_name) DO NOTHING;

-- 4. Class Fee Configuration (Annual Charge support)
CREATE TABLE IF NOT EXISTS class_fee_config (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE CASCADE,
    class_name TEXT NOT NULL,
    annual_charge DECIMAL(10,2) NOT NULL DEFAULT 0,
    book_charge DECIMAL(10,2) NOT NULL DEFAULT 0,
    monthly_tuition DECIMAL(10,2) NOT NULL DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(academic_year_id, class_name)
);

-- 5. Campus Calendar (Improved structure)
CREATE TABLE IF NOT EXISTS campus_calendar (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    date DATE UNIQUE NOT NULL,
    day_type TEXT NOT NULL DEFAULT 'Working', -- Working, Holiday
    holiday_type TEXT DEFAULT 'None', -- National, School, Custom
    override_by_admin BOOLEAN DEFAULT false,
    notes TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Add index for performance on calendar
CREATE INDEX IF NOT EXISTS idx_campus_calendar_date ON campus_calendar(date);

-- 6. Update Students table
ALTER TABLE students 
ADD COLUMN IF NOT EXISTS transport_location_id UUID REFERENCES transport_locations(id),
ADD COLUMN IF NOT EXISTS transport_fee_override DECIMAL(10,2),
ADD COLUMN IF NOT EXISTS is_transport_applicable BOOLEAN DEFAULT false,
ADD COLUMN IF NOT EXISTS shirt_pant_size_id UUID REFERENCES uniform_sizes(id),
ADD COLUMN IF NOT EXISTS lower_tshirt_size_id UUID REFERENCES uniform_sizes(id),
ADD COLUMN IF NOT EXISTS annual_charge_applied BOOLEAN DEFAULT false,
ADD COLUMN IF NOT EXISTS annual_charge_year_id UUID REFERENCES academic_years(id);

-- 7. Fee Change Logs (Audit)
CREATE TABLE IF NOT EXISTS fee_change_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    module_name TEXT NOT NULL,
    changed_by UUID REFERENCES profiles(id),
    old_value TEXT,
    new_value TEXT,
    timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Data Migration: calendar -> campus_calendar
INSERT INTO campus_calendar (date, day_type, notes)
SELECT date::DATE, 
       CASE WHEN type = 'holiday' THEN 'Holiday' ELSE 'Working' END,
       title
FROM calendar
ON CONFLICT (date) DO NOTHING;

-- Data Migration: charges_panel -> class_fee_config
INSERT INTO class_fee_config (academic_year_id, class_name, monthly_tuition, annual_charge)
SELECT 
    academic_year_id, 
    class_name, 
    MAX(CASE WHEN fee_type = 'tuition' THEN amount ELSE 0 END),
    MAX(CASE WHEN fee_type = 'annual' THEN amount ELSE 0 END)
FROM charges_panel
GROUP BY academic_year_id, class_name
ON CONFLICT (academic_year_id, class_name) DO NOTHING;

-- ============================================================
-- Book & Custom Charges Migration (Run this after initial setup)
-- ============================================================

-- Add book_charge column if it doesn't exist (for existing databases)
ALTER TABLE class_fee_config ADD COLUMN IF NOT EXISTS book_charge DECIMAL(10,2) NOT NULL DEFAULT 0;

-- ============================================================
-- Dynamic Charge Categories Migration
-- ============================================================

-- Add registration and admission fee columns to class_fee_config
ALTER TABLE class_fee_config ADD COLUMN IF NOT EXISTS registration_charge DECIMAL(10,2) NOT NULL DEFAULT 0;
ALTER TABLE class_fee_config ADD COLUMN IF NOT EXISTS admission_fee DECIMAL(10,2) NOT NULL DEFAULT 0;

-- Custom fee category groups (e.g. "Lab Fees", "Sports Club")
CREATE TABLE IF NOT EXISTS fee_categories (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT UNIQUE NOT NULL,
    icon TEXT DEFAULT 'label',
    status TEXT DEFAULT 'active',
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Individual charge items within each category
CREATE TABLE IF NOT EXISTS fee_category_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    category_id UUID REFERENCES fee_categories(id) ON DELETE CASCADE,
    item_name TEXT NOT NULL,
    amount DECIMAL(10,2) NOT NULL DEFAULT 0,
    auto_assign BOOLEAN DEFAULT false,
    status TEXT DEFAULT 'active',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(category_id, item_name)
);
