-- ====================================================================
-- SCHOOL MATERIAL & INVENTORY MANAGEMENT SYSTEM
-- ====================================================================

DO $$ BEGIN
    CREATE TYPE inventory_category AS ENUM (
        'Regular Uniform', 
        'Sports Uniform', 
        'Accessories', 
        'Books', 
        'Custom'
    );
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE inventory_status AS ENUM (
        'In Stock', 
        'Low Stock', 
        'Out of Stock'
    );
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE transaction_action AS ENUM (
        'Add', 
        'Deduct', 
        'Adjust', 
        'Deliver'
    );
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE allocation_payment_status AS ENUM (
        'Paid', 
        'Unpaid'
    );
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE allocation_delivery_status AS ENUM (
        'Delivered', 
        'Pending'
    );
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

-- --------------------------------------------------------------------
-- 1. MATERIALS TABLE
-- --------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.materials (
    material_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    material_name TEXT NOT NULL,
    category inventory_category NOT NULL,
    size TEXT,
    is_set BOOLEAN NOT NULL DEFAULT false,
    unit_price DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    quantity_available INTEGER NOT NULL DEFAULT 0,
    reorder_level INTEGER NOT NULL DEFAULT 0,
    status inventory_status NOT NULL DEFAULT 'In Stock',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Trigger to auto-update the status based on quantity
CREATE OR REPLACE FUNCTION update_material_status()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.quantity_available <= 0 THEN
        NEW.status = 'Out of Stock';
    ELSIF NEW.quantity_available <= NEW.reorder_level THEN
        NEW.status = 'Low Stock';
    ELSE
        NEW.status = 'In Stock';
    END IF;
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_update_material_status ON public.materials;
CREATE TRIGGER trg_update_material_status
BEFORE INSERT OR UPDATE OF quantity_available, reorder_level ON public.materials
FOR EACH ROW EXECUTE FUNCTION update_material_status();

-- --------------------------------------------------------------------
-- 2. MATERIAL TRANSACTIONS TABLE
-- --------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.material_transactions (
    transaction_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    material_id UUID NOT NULL REFERENCES public.materials(material_id) ON DELETE CASCADE,
    action_type transaction_action NOT NULL,
    quantity INTEGER NOT NULL,
    previous_quantity INTEGER NOT NULL,
    updated_quantity INTEGER NOT NULL,
    reference_id UUID,
    notes TEXT,
    performed_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- --------------------------------------------------------------------
-- 3. STUDENT MATERIAL ALLOCATIONS TABLE
-- --------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.student_material_allocations (
    allocation_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    student_id UUID NOT NULL REFERENCES public.students(id) ON DELETE CASCADE,
    material_id UUID NOT NULL REFERENCES public.materials(material_id) ON DELETE RESTRICT,
    quantity INTEGER NOT NULL DEFAULT 1,
    unit_price DECIMAL(10,2) NOT NULL,
    total_price DECIMAL(10,2) NOT NULL,
    payment_status allocation_payment_status NOT NULL DEFAULT 'Unpaid',
    delivery_status allocation_delivery_status NOT NULL DEFAULT 'Delivered',
    allocated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    delivered_at TIMESTAMP WITH TIME ZONE
);
