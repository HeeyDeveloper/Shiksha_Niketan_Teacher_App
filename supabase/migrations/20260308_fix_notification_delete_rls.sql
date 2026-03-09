-- ========================================================
-- Fix Notification Delete RLS
-- Migration: 20260308_fix_notification_delete_rls.sql
-- ========================================================

-- 1. Allow users to delete their own notifications
DROP POLICY IF EXISTS "notif_self_delete" ON public.notifications;
CREATE POLICY "notif_self_delete" ON public.notifications
  FOR DELETE USING (user_id = auth.uid());

-- 2. Allow users to delete their own broadcast receipts (this "deletes" the alert for the user)
DROP POLICY IF EXISTS "receipt_self_delete" ON public.broadcast_receipts;
CREATE POLICY "receipt_self_delete" ON public.broadcast_receipts
  FOR DELETE USING (staff_id = auth.uid());
