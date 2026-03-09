-- WhatsApp OTP Verification System
-- This script adds the necessary table and functions for custom OTP handling.

-- 1. OTP Verifications Table
CREATE TABLE IF NOT EXISTS public.otp_verifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email TEXT NOT NULL,
    phone TEXT NOT NULL,
    token TEXT NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    used_at TIMESTAMPTZ,
    is_valid BOOLEAN DEFAULT TRUE
);

-- Index for fast lookup by email and token
CREATE INDEX IF NOT EXISTS idx_otp_email_token ON public.otp_verifications(email, token);

-- 2. Function to request WhatsApp OTP
CREATE OR REPLACE FUNCTION public.request_whatsapp_otp(target_email TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
    v_phone TEXT;
    v_otp TEXT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    -- 1. Find the phone number for the given email
    SELECT phone INTO v_phone FROM public.profiles WHERE email = target_email;
    
    IF v_phone IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'No phone number found for this account.');
    END IF;

    -- 2. Generate 6-digit OTP
    v_otp := lpad(floor(random() * 1000000)::text, 6, '0');
    v_expires_at := now() + interval '10 minutes';

    -- 3. Invalidate previous OTPs for this email
    UPDATE public.otp_verifications SET is_valid = FALSE WHERE email = target_email AND is_valid = TRUE;

    -- 4. Insert new OTP
    INSERT INTO public.otp_verifications (email, phone, token, expires_at)
    VALUES (target_email, v_phone, v_otp, v_expires_at);

    -- 5. Return details for the Edge Function to send the message
    RETURN jsonb_build_object(
        'success', true, 
        'phone', v_phone, 
        'otp', v_otp,
        'message', 'OTP generated and stored.'
    );
END;
$$;

-- 3. Function to verify WhatsApp OTP
CREATE OR REPLACE FUNCTION public.verify_whatsapp_otp(target_email TEXT, input_token TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
    v_record_id UUID;
BEGIN
    SELECT id INTO v_record_id 
    FROM public.otp_verifications 
    WHERE email = target_email 
      AND token = input_token 
      AND expires_at > now() 
      AND used_at IS NULL 
      AND is_valid = TRUE;

    IF v_record_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Invalid or expired OTP.');
    END IF;

    -- Mark OTP as used
    UPDATE public.otp_verifications SET used_at = now(), is_valid = FALSE WHERE id = v_record_id;

    RETURN jsonb_build_object('success', true, 'message', 'OTP verified successfully.');
END;
$$;

-- 4. RLS (Strict Lockdown)
ALTER TABLE public.otp_verifications ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Service Role only" ON public.otp_verifications FOR ALL USING (auth.role() = 'service_role');
