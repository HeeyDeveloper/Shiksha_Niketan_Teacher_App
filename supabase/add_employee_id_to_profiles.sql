-- 1. Run this first to ensure the column exists (IF NOT EXISTS prevents the error you saw)
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS employee_id TEXT UNIQUE;

-- 2. Run this second to assign the SN-100a, 101a... sequence
WITH numbered_profiles AS (
  SELECT id, row_number() OVER (ORDER BY id) + 99 as seq
  FROM profiles
  WHERE employee_id IS NULL OR employee_id LIKE 'SN-LEGACY-%'
)
UPDATE profiles
SET employee_id = 'SN-' || np.seq || 'a'
FROM numbered_profiles np
WHERE profiles.id = np.id;
