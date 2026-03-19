-- Migration to add max_holidays_for_accrual to leave_policy_configuration
ALTER TABLE leave_policy_configuration 
ADD COLUMN IF NOT EXISTS max_holidays_for_accrual INTEGER DEFAULT 4;

-- Default for Casual Leave as per user request
UPDATE leave_policy_configuration SET max_holidays_for_accrual = 4 WHERE leave_type = 'casual';
