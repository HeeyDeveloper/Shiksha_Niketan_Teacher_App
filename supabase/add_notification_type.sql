-- Run this in your Supabase SQL Editor to fix the notification error
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS type TEXT;
