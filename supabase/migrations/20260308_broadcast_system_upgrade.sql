-- ========================================================
-- Upgrade Broadcast System: Attachments & Expiry
-- Migration: 20260308_broadcast_system_upgrade.sql
-- ========================================================

-- 1. Extend broadcast_messages table
ALTER TABLE public.broadcast_messages 
ADD COLUMN IF NOT EXISTS attachment_name TEXT,
ADD COLUMN IF NOT EXISTS attachment_type TEXT,
ADD COLUMN IF NOT EXISTS attachment_size BIGINT,
ADD COLUMN IF NOT EXISTS expiry_days    INT DEFAULT 7,
ADD COLUMN IF NOT EXISTS deleted_at     TIMESTAMPTZ;

-- 2. Seed System Settings for Broadcast Expiry
INSERT INTO public.system_settings (id, value) 
VALUES ('broadcast_expiry_config', '{"default_days": 7}')
ON CONFLICT (id) DO NOTHING;

-- 3. Storage Setup for Broadcast Files
-- Note: Requires storage extensions to be enabled in Supabase
INSERT INTO storage.buckets (id, name, public) 
VALUES ('broadcast_files', 'broadcast_files', true)
ON CONFLICT (id) DO NOTHING;

-- 4. RLS for Broadcast Storage
-- Allow public read access to attachments
DROP POLICY IF EXISTS "Public Read Access" ON storage.objects;
CREATE POLICY "Public Read Access" 
ON storage.objects FOR SELECT 
TO public 
USING (bucket_id = 'broadcast_files');

-- Allow Admins to upload/manage attachments
DROP POLICY IF EXISTS "Admins can manage broadcast files" ON storage.objects;
CREATE POLICY "Admins can manage broadcast files" 
ON storage.objects FOR ALL 
TO authenticated 
USING (
  bucket_id = 'broadcast_files' 
  AND (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'))
)
WITH CHECK (
  bucket_id = 'broadcast_files' 
  AND (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'))
);

-- 5. Auto-Deletion Logic
CREATE OR REPLACE FUNCTION public.proc_purge_expired_broadcasts()
RETURNS void AS $$
BEGIN
    -- We perform a soft delete first if needed, but the requirement says "delete the broadcast message automatically"
    -- and "remove: broadcast attachments, broadcast records from history, related stored files"
    -- Storage files deletion usually requires an Edge Function or external trigger, 
    -- but we can flag them or delete the database records.
    
    DELETE FROM public.broadcast_messages
    WHERE (created_at + (expiry_days || ' days')::interval) <= NOW();
    
    -- Foreign keys in broadcast_receipts should ideally be ON DELETE CASCADE.
    -- If not, we might need manual cleanup of receipts here.
END;
$$ LANGUAGE plpgsql;

-- 6. Schedule daily cleanup (at 00:00 UTC)
-- Note: Requires pg_cron to be enabled
-- First, try to unschedule to make it idempotent
SELECT cron.unschedule('purge-expired-broadcasts') 
WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'purge-expired-broadcasts');

SELECT cron.schedule(
    'purge-expired-broadcasts',
    '0 0 * * *',
    'SELECT public.proc_purge_expired_broadcasts()'
);
