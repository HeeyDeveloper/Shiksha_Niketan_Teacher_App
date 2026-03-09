-- Fix foreign key constraint for penalty_appeals
-- The table was originally created referencing 'salaries' but should reference 'salary_slips'

ALTER TABLE public.penalty_appeals 
  DROP CONSTRAINT IF EXISTS penalty_appeals_salary_id_fkey;

ALTER TABLE public.penalty_appeals 
  ADD CONSTRAINT penalty_appeals_salary_id_fkey 
  FOREIGN KEY (salary_id) REFERENCES public.salary_slips(id) ON DELETE CASCADE;
