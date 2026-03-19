-- ============================================================
-- CAMPUS CALENDAR EVENT MANAGEMENT UPGRADE
-- Migration: 20260308_campus_events.sql
-- ============================================================

-- 1. Create Event Types Table
CREATE TABLE IF NOT EXISTS public.event_types (
    id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    name text NOT NULL UNIQUE,
    color text DEFAULT '#F2A23A', -- Default theme color
    icon text DEFAULT 'event',
    created_at timestamptz DEFAULT now()
);

-- 2. Insert Default Event Types
INSERT INTO public.event_types (name, color, icon) VALUES
('School Function', '#4CAF50', 'celebration'),
('Exam', '#F44336', 'assignment'),
('Staff Meeting', '#2196F3', 'groups'),
('Academic Activity', '#9C27B0', 'menu_book'),
('Student Activity', '#FF9800', 'sports_esports'),
('Other', '#607D8B', 'more_horiz')
ON CONFLICT (name) DO NOTHING;

-- 3. Create Campus Events Table
CREATE TABLE IF NOT EXISTS public.campus_events (
    id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    event_name text NOT NULL,
    event_type_id uuid REFERENCES public.event_types(id) ON DELETE SET NULL,
    description text,
    start_date date NOT NULL DEFAULT CURRENT_DATE,
    end_date date NOT NULL DEFAULT CURRENT_DATE,
    start_time time NOT NULL,
    end_time time NOT NULL,
    location text,
    visibility_scope text DEFAULT 'All Users', -- 'Admin Only', 'Staff Only', 'All Users'
    is_holiday boolean DEFAULT false,
    
    -- Reminder Settings
    reminder_enabled boolean DEFAULT true,
    reminder_days integer[] DEFAULT '{1, 7}', -- Days before the event
    reminder_message_template text DEFAULT 'Reminder: The event "{event_name}" will take place on {start_date}. Please make necessary preparations.',
    notification_title_template text DEFAULT 'Upcoming Event Reminder',
    
    -- Status
    event_status text DEFAULT 'Scheduled' CHECK (event_status IN ('Scheduled', 'Completed', 'Cancelled')),
    
    created_by uuid REFERENCES auth.users(id),
    created_at timestamptz DEFAULT now(),
    updated_at timestamptz DEFAULT now()
);

-- Handle migration from single event_date to start_date/end_date if table already existed
DO $$ 
BEGIN
    -- If event_date exists, try to migrate it
    IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='campus_events' AND column_name='event_date') THEN
        -- Add new columns if they don't exist
        IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='campus_events' AND column_name='start_date') THEN
            ALTER TABLE public.campus_events ADD COLUMN start_date date;
            UPDATE public.campus_events SET start_date = event_date;
            ALTER TABLE public.campus_events ALTER COLUMN start_date SET NOT NULL;
        END IF;

        IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='campus_events' AND column_name='end_date') THEN
            ALTER TABLE public.campus_events ADD COLUMN end_date date;
            UPDATE public.campus_events SET end_date = event_date;
            ALTER TABLE public.campus_events ALTER COLUMN end_date SET NOT NULL;
        END IF;

        -- Drop old column
        ALTER TABLE public.campus_events DROP COLUMN event_date;
    END IF;
END $$;

-- 4. Enable RLS
ALTER TABLE public.event_types ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campus_events ENABLE ROW LEVEL SECURITY;

-- 5. RLS Policies for Event Types
DROP POLICY IF EXISTS "read_all_event_types" ON public.event_types;
CREATE POLICY "read_all_event_types" ON public.event_types FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "admin_all_event_types" ON public.event_types;
CREATE POLICY "admin_all_event_types" ON public.event_types FOR ALL USING (
    EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = auth.uid() AND (role::TEXT = 'admin')
    )
);

-- 6. RLS Policies for Campus Events
-- Visibility Rule: Admin sees all, Staff sees Staff Only/All Users, Others see All Users
DROP POLICY IF EXISTS "read_visibility_scope" ON public.campus_events;
CREATE POLICY "read_visibility_scope" ON public.campus_events FOR SELECT USING (
    EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = auth.uid() AND (role::TEXT = 'admin')
    ) OR 
    (EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = auth.uid() AND (role::TEXT IN ('teacher', 'accountant', 'office_staff', 'inventory_manager'))
    ) AND visibility_scope IN ('Staff Only', 'All Users')) OR
    (visibility_scope = 'All Users')
);

DROP POLICY IF EXISTS "admin_all_campus_events" ON public.campus_events;
CREATE POLICY "admin_all_campus_events" ON public.campus_events FOR ALL USING (
    EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE id = auth.uid() AND (role::TEXT = 'admin')
    )
);

-- 7. Trigger for Updated At
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ language 'plpgsql';

DROP TRIGGER IF EXISTS update_campus_events_updated_at ON public.campus_events;
CREATE TRIGGER update_campus_events_updated_at BEFORE UPDATE ON public.campus_events
    FOR EACH ROW EXECUTE PROCEDURE update_updated_at_column();
