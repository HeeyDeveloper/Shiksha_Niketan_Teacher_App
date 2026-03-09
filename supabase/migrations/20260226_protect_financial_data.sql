-- Migration: Protect Financial Records from Academic Year Deletion
-- Run this in the Supabase SQL Editor to apply changes to the live database.

-- 1. Update Fee Invoices
ALTER TABLE fee_invoices 
DROP CONSTRAINT IF EXISTS fee_invoices_academic_year_id_fkey,
ADD CONSTRAINT fee_invoices_academic_year_id_fkey 
FOREIGN KEY (academic_year_id) 
REFERENCES academic_years(id) 
ON DELETE RESTRICT;

-- 2. Update Salaries
ALTER TABLE salaries 
DROP CONSTRAINT IF EXISTS salaries_academic_year_id_fkey,
ADD CONSTRAINT salaries_academic_year_id_fkey 
FOREIGN KEY (academic_year_id) 
REFERENCES academic_years(id) 
ON DELETE RESTRICT;
