-- Follow-up fix: remote fee_payments does not have invoice_id, so scope
-- financial RPC income by student_id + academic year membership instead.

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
     WHERE fp.student_id IS NOT NULL
       AND EXISTS (
            SELECT 1
              FROM public.student_academic_records sar
             WHERE sar.student_id = fp.student_id
               AND sar.academic_year_id = p_academic_year_id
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
     WHERE fp.student_id IS NOT NULL
       AND EXISTS (
            SELECT 1
              FROM public.student_academic_records sar
             WHERE sar.student_id = fp.student_id
               AND sar.academic_year_id = p_academic_year_id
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
     WHERE fp.student_id IS NOT NULL
       AND EXISTS (
            SELECT 1
              FROM public.student_academic_records sar
             WHERE sar.student_id = fp.student_id
               AND sar.academic_year_id = p_academic_year_id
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
             WHERE fp.student_id IS NOT NULL
               AND EXISTS (
                    SELECT 1
                      FROM public.student_academic_records sar
                     WHERE sar.student_id = fp.student_id
                       AND sar.academic_year_id = p_academic_year_id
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
