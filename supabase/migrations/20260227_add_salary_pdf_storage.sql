-- 1. Create Storage Bucket for Salary Slips
INSERT INTO storage.buckets (id, name, public)
VALUES ('salary-slips', 'salary-slips', true)
ON CONFLICT (id) DO NOTHING;

-- 2. Set up Storage Policies for the bucket
-- Allow public read access
CREATE POLICY "Public Read Access"
ON storage.objects FOR SELECT
USING (bucket_id = 'salary-slips');

-- Allow admins to upload/delete
CREATE POLICY "Admin All Access"
ON storage.objects FOR ALL
USING (bucket_id = 'salary-slips' AND (SELECT role FROM public.profiles WHERE id = auth.uid()) = 'admin');

-- 3. Add pdf_url column to salary_slips
ALTER TABLE public.salary_slips ADD COLUMN IF NOT EXISTS pdf_url TEXT;

-- 4. Enable RLS on the new column if needed (already enabled for the table)
-- Updating the existing select policy to include the new column is automatic
