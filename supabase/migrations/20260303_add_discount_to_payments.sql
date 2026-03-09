-- Add discount_amount to fee_payments to track discounts on receipts
ALTER TABLE fee_payments ADD COLUMN IF NOT EXISTS discount_amount numeric DEFAULT 0;
