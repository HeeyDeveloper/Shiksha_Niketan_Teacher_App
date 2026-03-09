-- Phase A: Security Lockdown (RLS Enforcement)

-- 1. Profiles: Restrict visibility to authenticated users only (previously public)
DROP POLICY IF EXISTS "Public profiles are viewable by everyone." ON profiles;
CREATE POLICY "Profiles viewable by authenticated users" ON profiles 
FOR SELECT USING (auth.role() = 'authenticated');

-- 2. Notifications: Enable RLS and restrict access
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Users can view own notifications" ON notifications;
CREATE POLICY "Users can view own notifications" ON notifications 
FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Admins can manage notifications" ON notifications 
FOR ALL USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

-- 3. Audit Logs: Restricted to Admins only
ALTER TABLE audit_logs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins can view audit logs" ON audit_logs 
FOR SELECT USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

-- 4. Salaries: Enable RLS and restrict access
ALTER TABLE salaries ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can view own salaries" ON salaries 
FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Admins can manage salaries" ON salaries 
FOR ALL USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));

-- 5. System Settings: Restricted to Admins
ALTER TABLE system_settings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Authenticated users can view settings" ON system_settings 
FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "Admins can manage settings" ON system_settings 
FOR ALL USING (EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin'));
