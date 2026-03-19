-- Fix remote database lint function errors without changing app-side realtime behavior.

-- 1. Financial summary RPC: remove hard dependency on expenses.is_deleted
-- and scope fee payments to the requested academic year.
CREATE OR REPLACE FUNCTION public.rpc_get_financial_summary(p_academic_year_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
    total_income NUMERIC := 0;
    total_expenses NUMERIC := 0;
    total_salaries NUMERIC := 0;
    count_income INT := 0;
    count_expenses INT := 0;
    count_salaries INT := 0;
    month_start DATE := date_trunc('month', NOW())::date;
BEGIN
    SELECT COALESCE(SUM(fp.amount_paid), 0)
      INTO total_income
      FROM public.fee_payments fp
      LEFT JOIN public.fee_invoices fi
        ON fi.id = fp.invoice_id
     WHERE fi.academic_year_id = p_academic_year_id
        OR (
            fi.id IS NULL
            AND fp.student_id IS NOT NULL
            AND EXISTS (
                SELECT 1
                  FROM public.student_academic_records sar
                 WHERE sar.student_id = fp.student_id
                   AND sar.academic_year_id = p_academic_year_id
            )
        );

    SELECT COALESCE(SUM(e.amount), 0)
      INTO total_expenses
      FROM public.expenses e
     WHERE e.academic_year_id = p_academic_year_id
       AND COALESCE((to_jsonb(e) ->> 'is_deleted')::boolean, false) = false;

    SELECT COALESCE(SUM(ss.net_pay), 0)
      INTO total_salaries
      FROM public.salary_slips ss
     WHERE ss.academic_year_id = p_academic_year_id;

    SELECT COUNT(*)
      INTO count_income
      FROM public.fee_payments fp
      LEFT JOIN public.fee_invoices fi
        ON fi.id = fp.invoice_id
     WHERE (
            fi.academic_year_id = p_academic_year_id
            OR (
                fi.id IS NULL
                AND fp.student_id IS NOT NULL
                AND EXISTS (
                    SELECT 1
                      FROM public.student_academic_records sar
                     WHERE sar.student_id = fp.student_id
                       AND sar.academic_year_id = p_academic_year_id
                )
            )
        )
       AND COALESCE(fp.payment_date::date, fp.created_at::date) >= month_start;

    SELECT COUNT(*)
      INTO count_expenses
      FROM public.expenses e
     WHERE e.academic_year_id = p_academic_year_id
       AND COALESCE((to_jsonb(e) ->> 'is_deleted')::boolean, false) = false
       AND e.date >= month_start;

    SELECT COUNT(*)
      INTO count_salaries
      FROM public.salary_slips ss
     WHERE ss.academic_year_id = p_academic_year_id
       AND ss.created_at::date >= month_start;

    RETURN jsonb_build_object(
        'total_income', total_income,
        'total_expenses', total_expenses + total_salaries,
        'breakdown', jsonb_build_object(
            'fees', total_income,
            'expenses', total_expenses,
            'salaries', total_salaries
        ),
        'month_counts', jsonb_build_object(
            'fees', count_income,
            'expenses', count_expenses,
            'salaries', count_salaries
        ),
        'net_balance', total_income - (total_expenses + total_salaries),
        'timestamp', NOW()
    );
END;
$$;

-- 2. Financial analytics RPC: remove hard dependency on expenses.is_deleted,
-- use category names, and produce combined monthly expenses.
CREATE OR REPLACE FUNCTION public.rpc_get_financial_analytics(p_academic_year_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
    income_total NUMERIC := 0;
    salary_total NUMERIC := 0;
    expense_total NUMERIC := 0;
    categories JSONB := '{}'::jsonb;
    monthly_revenue JSONB := '{}'::jsonb;
    monthly_expenses JSONB := '{}'::jsonb;
BEGIN
    SELECT COALESCE(SUM(fp.amount_paid), 0)
      INTO income_total
      FROM public.fee_payments fp
      LEFT JOIN public.fee_invoices fi
        ON fi.id = fp.invoice_id
     WHERE fi.academic_year_id = p_academic_year_id
        OR (
            fi.id IS NULL
            AND fp.student_id IS NOT NULL
            AND EXISTS (
                SELECT 1
                  FROM public.student_academic_records sar
                 WHERE sar.student_id = fp.student_id
                   AND sar.academic_year_id = p_academic_year_id
            )
        );

    SELECT COALESCE(SUM(ss.net_pay), 0)
      INTO salary_total
      FROM public.salary_slips ss
     WHERE ss.academic_year_id = p_academic_year_id;

    SELECT COALESCE(SUM(e.amount), 0)
      INTO expense_total
      FROM public.expenses e
     WHERE e.academic_year_id = p_academic_year_id
       AND COALESCE((to_jsonb(e) ->> 'is_deleted')::boolean, false) = false;

    SELECT COALESCE(jsonb_object_agg(cat, amt), '{}'::jsonb)
      INTO categories
      FROM (
            SELECT COALESCE(ec.name, 'General') AS cat,
                   SUM(e.amount) AS amt
              FROM public.expenses e
              LEFT JOIN public.expense_categories ec
                ON ec.id = e.category_id
             WHERE e.academic_year_id = p_academic_year_id
               AND COALESCE((to_jsonb(e) ->> 'is_deleted')::boolean, false) = false
             GROUP BY COALESCE(ec.name, 'General')

            UNION ALL

            SELECT 'Salaries' AS cat,
                   COALESCE(SUM(ss.net_pay), 0) AS amt
              FROM public.salary_slips ss
             WHERE ss.academic_year_id = p_academic_year_id
        ) t;

    SELECT COALESCE(jsonb_object_agg(month_num, amt), '{}'::jsonb)
      INTO monthly_revenue
      FROM (
            SELECT EXTRACT(MONTH FROM COALESCE(fp.payment_date::timestamp, fp.created_at))::int AS month_num,
                   SUM(fp.amount_paid) AS amt
              FROM public.fee_payments fp
              LEFT JOIN public.fee_invoices fi
                ON fi.id = fp.invoice_id
             WHERE fi.academic_year_id = p_academic_year_id
                OR (
                    fi.id IS NULL
                    AND fp.student_id IS NOT NULL
                    AND EXISTS (
                        SELECT 1
                          FROM public.student_academic_records sar
                         WHERE sar.student_id = fp.student_id
                           AND sar.academic_year_id = p_academic_year_id
                    )
                )
             GROUP BY 1
        ) t;

    SELECT COALESCE(jsonb_object_agg(month_num, amt), '{}'::jsonb)
      INTO monthly_expenses
      FROM (
            SELECT month_num, SUM(amt) AS amt
              FROM (
                    SELECT EXTRACT(MONTH FROM e.date)::int AS month_num,
                           SUM(e.amount) AS amt
                      FROM public.expenses e
                     WHERE e.academic_year_id = p_academic_year_id
                       AND COALESCE((to_jsonb(e) ->> 'is_deleted')::boolean, false) = false
                     GROUP BY 1

                    UNION ALL

                    SELECT EXTRACT(MONTH FROM ss.created_at)::int AS month_num,
                           SUM(ss.net_pay) AS amt
                      FROM public.salary_slips ss
                     WHERE ss.academic_year_id = p_academic_year_id
                     GROUP BY 1
                ) combined
             GROUP BY month_num
        ) t;

    RETURN jsonb_build_object(
        'totals', jsonb_build_object(
            'income', income_total,
            'salaries', salary_total,
            'expenses', expense_total
        ),
        'categories', categories,
        'monthly_revenue', monthly_revenue,
        'monthly_expenses', monthly_expenses,
        'timestamp', NOW()
    );
END;
$$;

-- 3. Student list RPC: remove hard dependency on missing legacy columns while
-- keeping the returned JSON shape backward compatible.
CREATE OR REPLACE FUNCTION public.rpc_get_student_list(
    p_academic_year_id uuid,
    p_class_name text DEFAULT 'All'::text,
    p_search_query text DEFAULT ''::text,
    p_limit integer DEFAULT 50,
    p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
    v_class_name TEXT := COALESCE(p_class_name, 'All');
    v_search_query TEXT := COALESCE(p_search_query, '');
BEGIN
    RETURN (
        SELECT COALESCE(jsonb_agg(t), '[]'::jsonb)
          FROM (
                SELECT
                    sar.id,
                    sar.class_name,
                    to_jsonb(sar) ->> 'roll_no' AS roll_no,
                    sar.status,
                    sar.student_id,
                    jsonb_build_object(
                        'id', s.id,
                        'full_name', s.full_name,
                        'admission_no', s.admission_no,
                        'guardian_name', COALESCE(to_jsonb(s) ->> 'guardian_name', s.father_name, s.mother_name, p.parent_name),
                        'contact_no', s.contact_no,
                        'profile_url', COALESCE(to_jsonb(s) ->> 'profile_url', s.photo_url)
                    ) AS student,
                    COALESCE((
                        SELECT SUM(fp.amount_paid)
                          FROM public.fee_payments fp
                         WHERE fp.student_id = s.id
                    ), 0) AS total_paid,
                    COALESCE((
                        SELECT SUM(fi.due_amount)
                          FROM public.fee_invoices fi
                         WHERE fi.student_id = s.id
                    ), 0) AS net_balance
                  FROM public.student_academic_records sar
                  JOIN public.students s
                    ON sar.student_id = s.id
                  LEFT JOIN public.parents p
                    ON p.id = s.parent_id
                 WHERE sar.academic_year_id = p_academic_year_id
                   AND (sar.status <> 'inactive' OR sar.status IS NULL)
                   AND (v_class_name = 'All' OR sar.class_name = v_class_name)
                   AND (
                        v_search_query = ''
                        OR s.full_name ILIKE '%' || v_search_query || '%'
                        OR s.admission_no ILIKE '%' || v_search_query || '%'
                   )
                 ORDER BY sar.class_name,
                          COALESCE(to_jsonb(sar) ->> 'roll_no', s.admission_no, s.full_name)
                 LIMIT p_limit OFFSET p_offset
            ) t
    );
END;
$$;

-- 4. Event notification functions: replace generic RECORD usage with the
-- actual campus_events row type so lint can validate the function body.
DROP FUNCTION IF EXISTS public.fn_notify_event_targets(record, integer, boolean);

CREATE OR REPLACE FUNCTION public.fn_notify_event_targets(
    event_row public.campus_events,
    reminder_val integer,
    is_immediate boolean DEFAULT false
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
    u RECORD;
    final_title TEXT;
    final_message TEXT;
BEGIN
    final_title := CASE
        WHEN is_immediate THEN 'New Event Today: ' || COALESCE(event_row.event_name, 'Event')
        ELSE COALESCE(event_row.notification_title_template, 'Upcoming Event Reminder')
    END;

    final_message := COALESCE(
        event_row.reminder_message_template,
        'Reminder: The event "{event_name}" will take place on {start_date}. Please make necessary preparations.'
    );

    final_message := replace(final_message, '{event_name}', COALESCE(event_row.event_name, 'Event'));
    final_message := replace(final_message, '{event_date}', to_char(event_row.start_date, 'DD Mon YYYY'));
    final_message := replace(final_message, '{start_date}', to_char(event_row.start_date, 'DD Mon YYYY'));
    final_message := replace(final_message, '{location}', COALESCE(event_row.location, 'TBA'));

    IF is_immediate THEN
        final_message := 'ALERT: ' || final_message;
    END IF;

    FOR u IN
        SELECT p.id
          FROM public.profiles p
         WHERE event_row.visibility_scope = 'All Users'
            OR (event_row.visibility_scope = 'Staff Only' AND p.role::text IN ('teacher', 'accountant', 'office_staff', 'inventory_manager', 'admin'))
            OR (event_row.visibility_scope = 'Admin Only' AND p.role::text = 'admin')
    LOOP
        IF NOT EXISTS (
            SELECT 1
              FROM public.event_reminders_sent ers
             WHERE ers.event_id = event_row.id
               AND ers.user_id = u.id
               AND ers.reminder_day = reminder_val
        ) THEN
            INSERT INTO public.notifications (user_id, title, message, type, is_read)
            VALUES (u.id, final_title, final_message, 'calendar', false);

            INSERT INTO public.event_reminders_sent (event_id, user_id, reminder_day)
            VALUES (event_row.id, u.id, reminder_val);
        END IF;
    END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_immediate_event_notification()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
    IF NEW.start_date = CURRENT_DATE
       AND NEW.reminder_enabled = true
       AND NEW.event_status = 'Scheduled' THEN
        PERFORM public.fn_notify_event_targets(NEW, 0, true);
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.proc_process_event_reminders_frequent()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
    r public.campus_events%ROWTYPE;
BEGIN
    FOR r IN
        SELECT *
          FROM public.campus_events
         WHERE reminder_enabled = true
           AND event_status = 'Scheduled'
           AND start_date = CURRENT_DATE
           AND start_time::time <= (current_time + interval '15 minutes')
           AND start_time::time >= (current_time - interval '5 minutes')
    LOOP
        PERFORM public.fn_notify_event_targets(r, -1, false);
    END LOOP;
END;
$$;

-- 5. Staff activity summary: rebuild the drifted function with role cast to
-- text so lint no longer fails on the enum/text mismatch.
DO $$
DECLARE
    fn regprocedure;
BEGIN
    FOR fn IN
        SELECT p.oid::regprocedure
          FROM pg_proc p
          JOIN pg_namespace n ON n.oid = p.pronamespace
         WHERE n.nspname = 'public'
           AND p.proname = 'get_all_staff_activity_summary'
    LOOP
        EXECUTE format('DROP FUNCTION %s', fn);
    END LOOP;
END;
$$;

CREATE FUNCTION public.get_all_staff_activity_summary()
RETURNS TABLE (
    user_id uuid,
    full_name text,
    email text,
    role text,
    last_login_at timestamptz,
    login_count bigint,
    last_activity_at timestamptz,
    last_activity_module text,
    last_activity_action text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
    IF (SELECT public.current_user_role()) IS DISTINCT FROM 'admin' THEN
        RETURN;
    END IF;

    RETURN QUERY
    WITH login_stats AS (
        SELECT
            ulh.user_id,
            MAX(ulh.login_at) AS last_login_at,
            COUNT(*)::bigint AS login_count
          FROM public.user_login_history ulh
         GROUP BY ulh.user_id
    ),
    latest_activity AS (
        SELECT DISTINCT ON (al.user_id)
            al.user_id,
            COALESCE(al.timestamp, al.created_at) AS last_activity_at,
            al.module_name AS last_activity_module,
            al.action_type AS last_activity_action
          FROM public.audit_logs al
         ORDER BY al.user_id, COALESCE(al.timestamp, al.created_at) DESC
    )
    SELECT
        p.id,
        p.full_name,
        p.email,
        p.role::text,
        ls.last_login_at,
        COALESCE(ls.login_count, 0)::bigint,
        la.last_activity_at,
        la.last_activity_module,
        la.last_activity_action
      FROM public.profiles p
      LEFT JOIN login_stats ls
        ON ls.user_id = p.id
      LEFT JOIN latest_activity la
        ON la.user_id = p.id
     WHERE p.role::text <> 'admin'
     ORDER BY p.full_name NULLS LAST, p.email NULLS LAST;
END;
$$;
