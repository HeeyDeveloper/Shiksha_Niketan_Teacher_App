-- Fix RLS for Inventory Tables
ALTER TABLE public.materials ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.material_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.student_material_allocations ENABLE ROW LEVEL SECURITY;

-- 1. Materials Policies
DROP POLICY IF EXISTS "Admins can manage materials" ON public.materials;
CREATE POLICY "Admins can manage materials" ON public.materials 
FOR ALL USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

DROP POLICY IF EXISTS "Authenticated users can view materials" ON public.materials;
CREATE POLICY "Authenticated users can view materials" ON public.materials 
FOR SELECT USING (auth.role() = 'authenticated');

-- 2. Material Transactions Policies
DROP POLICY IF EXISTS "Admins can manage transactions" ON public.material_transactions;
CREATE POLICY "Admins can manage transactions" ON public.material_transactions 
FOR ALL USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

DROP POLICY IF EXISTS "Admins can view transactions" ON public.material_transactions;
CREATE POLICY "Admins can view transactions" ON public.material_transactions 
FOR SELECT USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

-- 3. Student Material Allocations Policies
DROP POLICY IF EXISTS "Admins can manage allocations" ON public.student_material_allocations;
CREATE POLICY "Admins can manage allocations" ON public.student_material_allocations 
FOR ALL USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

DROP POLICY IF EXISTS "Users can view own allocations" ON public.student_material_allocations;
CREATE POLICY "Users can view own allocations" ON public.student_material_allocations 
FOR SELECT USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));
