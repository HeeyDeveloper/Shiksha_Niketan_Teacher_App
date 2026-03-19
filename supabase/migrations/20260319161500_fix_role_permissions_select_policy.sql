DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_name = 'role_permissions'
  ) THEN
    EXECUTE 'DROP POLICY IF EXISTS "role_permissions_select_self_or_admin" ON public.role_permissions';
    EXECUTE 'DROP POLICY IF EXISTS "Admins can view role_permissions" ON public.role_permissions';

    EXECUTE 'CREATE POLICY "role_permissions_select_self_or_admin" ON public.role_permissions
      FOR SELECT TO authenticated
      USING (
        (select public.current_user_role()) = ''admin''
        OR lower(role) = lower((select public.current_user_role()))
        OR lower(role) = lower(replace((select public.current_user_role()), '' '', ''_''))
      )';
  END IF;
END
$$;
