-- Run this SQL in the Supabase Dashboard SQL Editor to fix existing 0-balance students
UPDATE students s
SET current_balance = COALESCE((
    SELECT SUM(due_amount)
    FROM fee_invoices i
    WHERE i.student_id = s.id
    AND i.status = 'unpaid'
), 0)
WHERE current_balance = 0;
