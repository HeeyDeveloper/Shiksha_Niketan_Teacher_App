-- Create Purchase Requests Table
CREATE TABLE IF NOT EXISTS public.purchase_requests (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    material_id UUID REFERENCES public.materials(material_id) ON DELETE SET NULL, -- Optional link to existing material
    item_name TEXT NOT NULL, -- Name of the item (if not in materials)
    description TEXT,
    quantity INTEGER NOT NULL DEFAULT 1,
    estimated_price DECIMAL(12,2) NOT NULL DEFAULT 0.00,
    status TEXT NOT NULL DEFAULT 'Pending' CHECK (status IN ('Pending', 'Approved', 'Rejected', 'Fulfilled', 'Cancelled')),
    admin_notes TEXT,
    is_urgent BOOLEAN DEFAULT false,
    auto_log_expense BOOLEAN DEFAULT true, -- Whether to auto-log as expense on approval
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable RLS
ALTER TABLE public.purchase_requests ENABLE ROW LEVEL SECURITY;

-- Policies
DROP POLICY IF EXISTS "Users can view their own requests" ON public.purchase_requests;
CREATE POLICY "Users can view their own requests" 
    ON public.purchase_requests FOR SELECT 
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can create their own requests" ON public.purchase_requests;
CREATE POLICY "Users can create their own requests" 
    ON public.purchase_requests FOR INSERT 
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Admins can view all requests" ON public.purchase_requests;
CREATE POLICY "Admins can view all requests" 
    ON public.purchase_requests FOR SELECT 
    USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

DROP POLICY IF EXISTS "Admins can update all requests" ON public.purchase_requests;
CREATE POLICY "Admins can update all requests" 
    ON public.purchase_requests FOR UPDATE 
    USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- Update updated_at trigger
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

DROP TRIGGER IF EXISTS update_purchase_requests_updated_at ON public.purchase_requests;
CREATE TRIGGER update_purchase_requests_updated_at
    BEFORE UPDATE ON public.purchase_requests
    FOR EACH ROW
    EXECUTE PROCEDURE update_updated_at_column();

-- Function to auto-log expense on approval
CREATE OR REPLACE FUNCTION log_purchase_as_expense()
RETURNS TRIGGER AS $$
DECLARE
    active_year_id UUID;
BEGIN
    -- Only log when status changes to 'Approved' and auto_log_expense is true
    IF (NEW.status = 'Approved' AND OLD.status = 'Pending' AND NEW.auto_log_expense = true) THEN
        -- Get active academic year
        SELECT id INTO active_year_id FROM public.academic_years WHERE is_active = true LIMIT 1;
        
        -- Insert into expenses
        INSERT INTO public.expenses (
            academic_year_id,
            amount,
            description,
            category_id, -- We'll need to find or assume a category ID for 'Inventory'
            created_by,
            created_at
        ) VALUES (
            active_year_id,
            NEW.estimated_price * NEW.quantity,
            'Purchase Approved: ' || NEW.item_name || ' (Qty: ' || NEW.quantity || ')',
            (SELECT id FROM public.expense_categories WHERE name ILIKE '%Inventory%' OR name ILIKE '%Stationary%' LIMIT 1),
            NEW.user_id,
            NOW()
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS tr_log_purchase_as_expense ON public.purchase_requests;
CREATE TRIGGER tr_log_purchase_as_expense
    AFTER UPDATE ON public.purchase_requests
    FOR EACH ROW
    EXECUTE FUNCTION log_purchase_as_expense();
