-- 1. ADD COLUMN FOR DOCUMENTS
ALTER TABLE leave_requests ADD COLUMN IF NOT EXISTS document_url TEXT;

-- 2. CREATE STORAGE BUCKET FOR PROOFS
INSERT INTO storage.buckets (id, name, public) 
VALUES ('leave-documents', 'leave-documents', true)
ON CONFLICT (id) DO NOTHING;

-- 3. STORAGE POLICIES (With Drop-if-exists for safety)
DROP POLICY IF EXISTS "Public Access to Leave Docs" ON storage.objects;
CREATE POLICY "Public Access to Leave Docs" ON storage.objects FOR SELECT USING (bucket_id = 'leave-documents');

DROP POLICY IF EXISTS "Staff can upload leave proofs" ON storage.objects;
CREATE POLICY "Staff can upload leave proofs" ON storage.objects FOR INSERT WITH CHECK (bucket_id = 'leave-documents' AND auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Admins can manage leave docs" ON storage.objects;
CREATE POLICY "Admins can manage leave docs" ON storage.objects FOR ALL USING (bucket_id = 'leave-documents' AND (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')));

-- 4. ALLOCATE MATERNITY, PATERNITY, AND SICK LEAVE (EXCLUDING CL as requested)
INSERT INTO leave_balances (user_id, academic_year_id, leave_type, current_balance, accumulated_balance)
SELECT 
    p.id as user_id, 
    ay.id as academic_year_id, 
    pol.leave_type::leave_type, -- Correctly cast text to the leave_type enum
    pol.academic_year_limit as current_balance,
    pol.academic_year_limit as accumulated_balance
FROM profiles p
CROSS JOIN academic_years ay
JOIN leave_policy_configuration pol ON pol.leave_type IN ('maternity', 'paternity', 'sick')
WHERE ay.is_active = true
ON CONFLICT (user_id, academic_year_id, leave_type) DO NOTHING;

-- 5. LOG THE ALLOCATION IN HISTORY
INSERT INTO leave_transactions (balance_id, transaction_type, amount, reason)
SELECT lb.id, 'credit', pol.academic_year_limit, 'Initial System Allocation'
FROM leave_balances lb
JOIN leave_policy_configuration pol ON lb.leave_type::text = pol.leave_type
WHERE lb.leave_type IN ('maternity', 'paternity', 'sick')
AND NOT EXISTS (SELECT 1 FROM leave_transactions lt WHERE lt.balance_id = lb.id);
