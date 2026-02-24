-- 1. Create a temporary mapping or just update based on creation time (id/created_at)
-- This will reset and re-assign IDs to follow the user's requested SN100, SN101... pattern
-- based on when the profile was created.

WITH reindexed AS (
    SELECT 
        id,
        'SN' || (99 + ROW_NUMBER() OVER (ORDER BY created_at ASC)) as new_id
    FROM profiles
)
UPDATE profiles
SET employee_id = reindexed.new_id
FROM reindexed
WHERE profiles.id = reindexed.id;

-- Verify
SELECT full_name, employee_id FROM profiles ORDER BY employee_id ASC;
