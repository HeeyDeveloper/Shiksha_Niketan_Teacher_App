-- Migrate existing IDs from 'SN2026-101' to 'SN101'
-- This replaces the first occurrence of 'SN2026-' with 'SN'
UPDATE profiles
SET employee_id = REPLACE(employee_id, 'SN2026-', 'SN')
WHERE employee_id LIKE 'SN2026-%';

-- Optional: If you had any with other years
UPDATE profiles
SET employee_id = REPLACE(employee_id, 'SN2027-', 'SN')
WHERE employee_id LIKE 'SN2027-%';
