-- Update the default template for the 1st of month notifications
UPDATE public.billing_settings
SET reminder_template = 'Dear [Parent Name],

Fee Summary for [Student Name]:

New Charges (This Month): ₹[Monthly Debit]
Previous Outstanding: ₹[Previous Dues]
Total Amount Due: ₹[Outstanding]

Description:
[List of unpaid months or pending charges]

Kindly clear the dues at the earliest.

- School Administration'
WHERE id = 1;
