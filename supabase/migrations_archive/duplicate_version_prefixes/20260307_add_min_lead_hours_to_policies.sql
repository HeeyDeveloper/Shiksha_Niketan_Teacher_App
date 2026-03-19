-- Migration to add min_lead_hours to leave_policy_configuration
-- This column stores the minimum hours before the leave start that the request must be submitted.

ALTER TABLE leave_policy_configuration 
ADD COLUMN IF NOT EXISTS min_lead_hours INTEGER DEFAULT 0;

-- Initializing defaults based on User Request
UPDATE leave_policy_configuration SET min_lead_hours = 12 WHERE leave_type = 'casual';
UPDATE leave_policy_configuration SET min_lead_hours = 720 WHERE leave_type = 'maternity'; -- 30 days * 24h
UPDATE leave_policy_configuration SET min_lead_hours = 360 WHERE leave_type = 'paternity'; -- 15 days * 24h
