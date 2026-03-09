-- SQL Migration: Add unpaid_emergency to leave_type enum

-- IMPORTANT: Run this in your Supabase SQL Editor
DO $$ 
BEGIN
    ALTER TYPE leave_type ADD VALUE 'unpaid_emergency';
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;
