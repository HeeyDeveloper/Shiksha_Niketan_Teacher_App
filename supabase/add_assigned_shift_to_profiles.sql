-- Add assigned_shift_id column to profiles table to link teachers to shifts
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS assigned_shift_id UUID REFERENCES shifts(id);
