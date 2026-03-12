-- =============================================================
-- Fee Structure Templates
-- Run this in the Supabase SQL Editor (Dashboard → SQL Editor)
-- =============================================================

-- 1. Create the templates table
CREATE TABLE IF NOT EXISTS fee_structure_templates (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    academic_year_id UUID REFERENCES academic_years(id) ON DELETE CASCADE,
    class_name TEXT NOT NULL,
    template_name TEXT NOT NULL DEFAULT 'Standard Template',

    -- Fee head inclusion toggles (amounts come from class_fee_config)
    apply_tuition      BOOLEAN DEFAULT true,
    apply_annual       BOOLEAN DEFAULT false,
    apply_books        BOOLEAN DEFAULT false,
    apply_registration BOOLEAN DEFAULT false,
    apply_admission    BOOLEAN DEFAULT false,
    apply_transport    BOOLEAN DEFAULT false,

    is_active BOOLEAN DEFAULT true,

    -- Tracking
    last_applied_at TIMESTAMPTZ,
    applied_to_student_count INTEGER DEFAULT 0,

    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),

    UNIQUE(academic_year_id, class_name)
);

-- 2. Row-Level Security: Admins only
ALTER TABLE fee_structure_templates ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admins can manage fee templates."
    ON fee_structure_templates
    FOR ALL
    USING (
        EXISTS (
            SELECT 1 FROM profiles
            WHERE id = auth.uid() AND role = 'admin'
        )
    );

-- 3. Auto-update the updated_at timestamp on edits
CREATE OR REPLACE FUNCTION update_fee_template_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_fee_template_updated_at ON fee_structure_templates;

CREATE TRIGGER trigger_fee_template_updated_at
BEFORE UPDATE ON fee_structure_templates
FOR EACH ROW EXECUTE FUNCTION update_fee_template_timestamp();
