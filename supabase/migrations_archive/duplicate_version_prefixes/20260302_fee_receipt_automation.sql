-- ========================================================
-- Fee Receipt Automation: Storage & Tracking
-- Author: Antigravity
-- ========================================================

-- 1. Create Storage Bucket for Fee Receipts
INSERT INTO storage.buckets (id, name, public)
VALUES ('fee-receipts', 'fee-receipts', true)
ON CONFLICT (id) DO NOTHING;

-- 2. Set up Storage Policies for the bucket
-- Allow public read access to receipts
CREATE POLICY "Public Receipt Read"
ON storage.objects FOR SELECT
USING (bucket_id = 'fee-receipts');

-- Allow admins to upload/manage receipts
CREATE POLICY "Admin Receipt Access"
ON storage.objects FOR ALL
USING (bucket_id = 'fee-receipts' AND (SELECT role FROM public.profiles WHERE id = auth.uid()) = 'admin');

-- 3. Update fee_payments table with tracking columns
ALTER TABLE public.fee_payments 
ADD COLUMN IF NOT EXISTS pdf_url TEXT,
ADD COLUMN IF NOT EXISTS whatsapp_status TEXT DEFAULT 'pending',
ADD COLUMN IF NOT EXISTS whatsapp_error TEXT,
ADD COLUMN IF NOT EXISTS whatsapp_message_id TEXT,
ADD COLUMN IF NOT EXISTS collected_by_name TEXT;

-- 4. Index for status filtering (admin UX)
CREATE INDEX IF NOT EXISTS idx_fee_payments_wa_status ON public.fee_payments(whatsapp_status);

-- 5. Helper function to get admin name for a payment (optional but useful)
-- This can be used later to auto-populate collected_by_name if missing.
