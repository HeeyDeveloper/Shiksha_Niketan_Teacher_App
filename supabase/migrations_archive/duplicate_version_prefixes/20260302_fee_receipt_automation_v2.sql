-- Update receipt_no column to support text-based formatting
ALTER TABLE fee_payments 
ALTER COLUMN receipt_no TYPE TEXT;

-- Remove the default value from receipt_no
ALTER TABLE fee_payments 
ALTER COLUMN receipt_no DROP DEFAULT;

-- Comment for clarity
COMMENT ON COLUMN fee_payments.receipt_no IS 'Student-specific receipt number (e.g., SN2026-ADM101-1)';
