-- Shiksha Niketan ERP: Enterprise Backend Infrastructure

-- 1. Schema Versioning
CREATE TABLE IF NOT EXISTS system_config (
    key TEXT PRIMARY KEY,
    value JSONB NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

INSERT INTO system_config (key, value) 
VALUES ('schema_version', '{"version": "1.0.0", "description": "Enterprise Backend Initial Setup"}')
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value;

-- 2. Job Status & Idempotency Tracking
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT FROM pg_tables WHERE schemaname = 'public' AND tablename = 'job_logs') THEN
        CREATE TABLE job_logs (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            job_name TEXT NOT NULL,
            job_key TEXT UNIQUE NOT NULL,
            status TEXT NOT NULL CHECK (status IN ('processing', 'completed', 'failed')),
            payload JSONB,
            result JSONB,
            error_message TEXT,
            started_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
            completed_at TIMESTAMP WITH TIME ZONE,
            retry_count INT DEFAULT 0,
            logic_version TEXT NOT NULL
        );
    ELSE
        -- Ensure columns exist
        ALTER TABLE job_logs ADD COLUMN IF NOT EXISTS started_at TIMESTAMP WITH TIME ZONE DEFAULT NOW();
        ALTER TABLE job_logs ADD COLUMN IF NOT EXISTS completed_at TIMESTAMP WITH TIME ZONE;
        ALTER TABLE job_logs ADD COLUMN IF NOT EXISTS logic_version TEXT;
        ALTER TABLE job_logs ADD COLUMN IF NOT EXISTS error_message TEXT;
    END IF;
END $$;

-- 3. Cron Observability (Metrics)
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT FROM pg_tables WHERE schemaname = 'public' AND tablename = 'cron_metrics') THEN
        CREATE TABLE cron_metrics (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            job_name TEXT NOT NULL,
            batch_date DATE DEFAULT CURRENT_DATE,
            total_processed INT DEFAULT 0,
            success_count INT DEFAULT 0,
            failure_count INT DEFAULT 0,
            avg_execution_time_ms REAL DEFAULT 0,
            metrics JSONB,
            created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
        );
    ELSE
        ALTER TABLE cron_metrics ADD COLUMN IF NOT EXISTS created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW();
        ALTER TABLE cron_metrics ADD COLUMN IF NOT EXISTS metrics JSONB;
    END IF;
END $$;

-- 4. Dead Letter Queue (Failure Handling)
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT FROM pg_tables WHERE schemaname = 'public' AND tablename = 'dead_jobs') THEN
        CREATE TABLE dead_jobs (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            original_job_id UUID REFERENCES job_logs(id),
            job_name TEXT NOT NULL,
            payload JSONB,
            last_error TEXT,
            retry_count INT NOT NULL,
            max_retries INT NOT NULL,
            is_resolved BOOLEAN DEFAULT FALSE,
            resolution_note TEXT,
            created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
        );
    ELSE
        ALTER TABLE dead_jobs ADD COLUMN IF NOT EXISTS created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW();
    END IF;
END $$;

-- 5. Standardized Audit Logs (Immutable)
-- Check if table exists first, then ensure columns
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT FROM pg_tables WHERE schemaname = 'public' AND tablename = 'audit_logs') THEN
        CREATE TABLE audit_logs (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            action_type TEXT NOT NULL,
            module_name TEXT NOT NULL,
            record_id TEXT,
            performed_by UUID REFERENCES auth.users(id),
            details JSONB,
            logic_version TEXT,
            checksum TEXT, -- Optional integrity check
            created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
        );
    ELSE
        -- Add missing columns if table exists
        ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS logic_version TEXT;
        ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS checksum TEXT;
        ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW();
        ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS module_name TEXT;
        ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS action_type TEXT;
    END IF;
END $$;

-- RLX: Prevent Audit Log tampering
-- Note: Service role will still have access
ALTER TABLE audit_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Audit Logs are Immutable" ON audit_logs;
CREATE POLICY "Audit Logs are Immutable" ON audit_logs
    FOR UPDATE USING (FALSE);

DROP POLICY IF EXISTS "Audit Logs cannot be deleted" ON audit_logs;
CREATE POLICY "Audit Logs cannot be deleted" ON audit_logs
    FOR DELETE USING (FALSE);

-- 7. Performance Tuning: Audit Log Indices
CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON audit_logs(created_at);
-- Partial Index for Finance/Salary retention performance
CREATE INDEX IF NOT EXISTS idx_audit_logs_finance 
ON audit_logs(created_at) 
WHERE module_name IN ('SALARY', 'FINANCE', 'PAYMENT');

-- 7. Add logic_version to salaries
ALTER TABLE salaries ADD COLUMN IF NOT EXISTS logic_version TEXT;

-- 8. Enterprise Cron Scheduling (via pg_cron)
-- Note: Requires pg_cron extension to be enabled in Supabase dashboard
-- Replacement of older cron jobs if they exist
SELECT cron.unschedule('nightly-attendance-process') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'nightly-attendance-process');
SELECT cron.unschedule('monthly-leave-accrual') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'monthly-leave-accrual');
SELECT cron.unschedule('monthly-salary-generation') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'monthly-salary-generation');
SELECT cron.unschedule('system-maintenance-gc') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'system-maintenance-gc');

-- Schedule Nightly Attendance (1:00 AM daily)
SELECT cron.schedule(
    'nightly-attendance-process',
    '0 1 * * *',
    $$ SELECT net.http_post(
        url := 'https://' || current_setting('request.headers')::jsonb->>'host' || '/functions/v1/nightly-attendance-processor',
        headers := '{"Content-Type": "application/json", "Authorization": "Bearer ' || current_setting('app.settings.service_role_key') || '"}'::jsonb,
        body := '{}'::jsonb
    ) $$
);

-- Schedule Monthly Leave Accrual (1st of month at 2:00 AM)
SELECT cron.schedule(
    'monthly-leave-accrual',
    '0 2 1 * *',
    $$ SELECT net.http_post(
        url := 'https://' || current_setting('request.headers')::jsonb->>'host' || '/functions/v1/monthly-leave-accrual',
        headers := '{"Content-Type": "application/json", "Authorization": "Bearer ' || current_setting('app.settings.service_role_key') || '"}'::jsonb,
        body := '{}'::jsonb
    ) $$
);

-- Schedule Monthly Salary Generation (1st of month at 3:00 AM)
SELECT cron.schedule(
    'monthly-salary-generation',
    '0 3 1 * *',
    $$ SELECT net.http_post(
        url := 'https://' || current_setting('request.headers')::jsonb->>'host' || '/functions/v1/enterprise-salary-gen',
        headers := '{"Content-Type": "application/json", "Authorization": "Bearer ' || current_setting('app.settings.service_role_key') || '"}'::jsonb,
        body := '{"force_refresh": false}'::jsonb
    ) $$
);

-- Schedule System Maintenance Garbage Collector (Sunday at 3:00 AM)
SELECT cron.schedule(
    'system-maintenance-gc',
    '0 3 * * 0',
    $$ SELECT rpc_system_maintenance_gc() $$
);

-- 9. Dead Letter Queue Automation
CREATE OR REPLACE FUNCTION move_to_dlq_on_failure()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.status = 'failed' AND (OLD.status IS NULL OR OLD.status != 'failed') THEN
        INSERT INTO dead_jobs (
            original_job_id,
            job_name,
            payload,
            last_error,
            retry_count,
            max_retries
        ) VALUES (
            NEW.id,
            NEW.job_name,
            NEW.payload,
            NEW.error_message,
            NEW.retry_count,
            3 -- Default max retries policy
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_move_to_dlq ON job_logs;
CREATE TRIGGER trg_move_to_dlq
    AFTER UPDATE OF status ON job_logs
    FOR EACH ROW
    WHEN (NEW.status = 'failed')
    EXECUTE FUNCTION move_to_dlq_on_failure();

-- 10. SYSTEM MAINTENANCE & GARBAGE COLLECTION
CREATE OR REPLACE FUNCTION rpc_system_maintenance_gc()
RETURNS JSONB AS $$
DECLARE
    deleted_audit_count INT := 0;
    deleted_job_count INT := 0;
    audit_batches INT := 0;
    job_batches INT := 0;
    batch_rows INT := 0;
    total_deleted INT := 0;
    start_time TIMESTAMP := clock_timestamp();
    db_size_mb FLOAT;
    status_text TEXT := 'success';
    safety_cap INT := 100000;
BEGIN
    -- 1. Concurrency & Lock Safety (Session Level)
    IF NOT pg_try_advisory_lock(7142) THEN
        RETURN jsonb_build_object('status', 'aborted', 'reason', 'Maintenance already in progress');
    END IF;

    -- 2. Statement Timeout Safety
    SET LOCAL statement_timeout = '15s'; -- Increased for large cleanup but still capped

    BEGIN
        -- 3. Batched Deletion: audit_logs (Standard: 90 days, Finance: 180 days)
        LOOP
            DELETE FROM audit_logs
            WHERE id IN (
                SELECT id FROM audit_logs
                WHERE (module_name NOT IN ('SALARY', 'FINANCE', 'PAYMENT', 'ADMISSION') AND created_at < NOW() - INTERVAL '90 days')
                   OR (module_name IN ('SALARY', 'FINANCE', 'PAYMENT', 'ADMISSION') AND created_at < NOW() - INTERVAL '180 days')
                LIMIT 1000
            );
            GET DIAGNOSTICS batch_rows = ROW_COUNT;
            deleted_audit_count := deleted_audit_count + batch_rows;
            total_deleted := total_deleted + batch_rows;
            audit_batches := audit_batches + 1;
            
            EXIT WHEN batch_rows = 0 OR total_deleted >= (safety_cap / 2); -- Audit cap
            PERFORM pg_sleep(0.05); -- 50ms Safety Delay
        END LOOP;

        -- 4. Batched Deletion: job_logs (30 days)
        LOOP
            DELETE FROM job_logs
            WHERE id IN (
                SELECT id FROM job_logs
                WHERE started_at < NOW() - INTERVAL '30 days'
                LIMIT 1000
            );
            GET DIAGNOSTICS batch_rows = ROW_COUNT;
            deleted_job_count := deleted_job_count + batch_rows;
            total_deleted := total_deleted + batch_rows;
            job_batches := job_batches + 1;
            
            EXIT WHEN batch_rows = 0 OR total_deleted >= safety_cap;
            PERFORM pg_sleep(0.05);
        END LOOP;

        IF total_deleted >= safety_cap THEN status_text := 'partial'; END IF;

        -- 5. Mandatory Analytics Refresh
        ANALYZE audit_logs;
        ANALYZE job_logs;

        -- 6. Conditional Space Reclamation (VACUUM)
        IF total_deleted > 10000 THEN
            -- Only run if deletion volume warrants it
            EXECUTE 'VACUUM audit_logs';
        END IF;

        -- 7. Proactive Monitoring Snapshots
        db_size_mb := pg_database_size(current_database()) / (1024.0 * 1024.0);
        
        INSERT INTO cron_metrics (job_name, success_count, total_processed, metrics)
        VALUES (
            'system-maintenance-gc', 
            1, 
            total_deleted, 
            jsonb_build_object(
                'audit_deleted', deleted_audit_count,
                'audit_batches', audit_batches,
                'jobs_deleted', deleted_job_count,
                'job_batches', job_batches,
                'db_size_mb', db_size_mb,
                'duration_ms', extract(epoch from (clock_timestamp() - start_time)) * 1000,
                'audit_table_size_mb', pg_total_relation_size('audit_logs') / (1024.0 * 1024.0),
                'job_logs_table_size_mb', pg_total_relation_size('job_logs') / (1024.0 * 1024.0)
            )
        );

        -- 8. Threshold Alerting
        IF db_size_mb > 400 THEN
            INSERT INTO job_logs (job_name, job_key, status, logic_version, error_message)
            VALUES (
                'system-maintenance-gc-warning', 
                'DB_THRESHOLD_ALERT:' || NOW()::DATE, 
                'failed', 
                '1.1.0', 
                'CRITICAL_SYSTEM_WARNING: Database size is ' || ROUND(db_size_mb::numeric, 2) || 'MB. Approaching 500MB Free Tier limit.'
            );
        END IF;

    EXCEPTION WHEN OTHERS THEN
        status_text := 'aborted';
        RAISE NOTICE 'GC Error: %', SQLERRM;
    END;

    PERFORM pg_advisory_unlock(7142);
    
    RETURN jsonb_build_object(
        'status', status_text,
        'total_deleted', total_deleted,
        'db_size_mb', db_size_mb,
        'duration_ms', extract(epoch from (clock_timestamp() - start_time)) * 1000
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
-- 6. SQL Performance Optimization (Stage 2 - Egress Reduction)
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA extensions;

-- 6.1 Search Optimization (GIN Trigram Indexes)
-- Speeds up .ilike searches on large tables
CREATE INDEX IF NOT EXISTS idx_students_full_name_trgm ON students USING gin (full_name extensions.gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_students_adm_no_trgm ON students USING gin (admission_no extensions.gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_profiles_full_name_trgm ON profiles USING gin (full_name extensions.gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_parents_name_trgm ON parents USING gin (parent_name extensions.gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_parents_phone_trgm ON parents USING gin (phone_number extensions.gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_expenses_desc_trgm ON expenses USING gin (description extensions.gin_trgm_ops);

-- 6.2 Indices for performance cleanup
CREATE INDEX IF NOT EXISTS idx_job_logs_status ON job_logs(status);
CREATE INDEX IF NOT EXISTS idx_job_logs_key ON job_logs(job_key);
CREATE INDEX IF NOT EXISTS idx_job_logs_started_at ON job_logs(started_at);
CREATE INDEX IF NOT EXISTS idx_cron_metrics_job_name ON cron_metrics(job_name);

-- 6.3 Selective Realtime (Bandwidth Conservation)
-- Only tables requiring immediate 'Automatic' updates are kept in the publication.
-- Transactional tables (expenses, fees) are moved to a 'Manual Refresh' model.
DO $$
BEGIN
    -- Supabase default publication name is 'supabase_realtime'
    -- We recreate it to exclude non-critical tables
    IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        DROP PUBLICATION supabase_realtime;
    END IF;
    
    CREATE PUBLICATION supabase_realtime FOR TABLE 
        attendance, 
        leave_requests, 
        notifications;
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Realtime Publication Setup Warning: % (Ensure you have superuser or appropriate permissions)', SQLERRM;
END $$;

-- 6.4 Server-Side Aggregates (Egress-Safe Totals)
-- Replaces client-side math that required downloading full tables
CREATE OR REPLACE FUNCTION rpc_get_financial_summary(p_academic_year_id UUID)
RETURNS JSONB AS $$
DECLARE
    total_income NUMERIC;
    total_expenses NUMERIC;
    total_salaries  NUMERIC;
    count_income INT;
    count_expenses INT;
    count_salaries INT;
    month_start TIMESTAMP := date_trunc('month', NOW());
BEGIN
    -- Totals (Global/Academic Year)
    SELECT COALESCE(SUM(amount_paid), 0) INTO total_income FROM fee_payments;
    SELECT COALESCE(SUM(amount), 0) INTO total_expenses FROM expenses WHERE academic_year_id = p_academic_year_id AND (is_deleted IS FALSE OR is_deleted IS NULL);
    SELECT COALESCE(SUM(net_pay), 0) INTO total_salaries FROM salary_slips WHERE academic_year_id = p_academic_year_id;
    
    -- Counts (Current Month Only - for dashboard "Trend" labels)
    SELECT COUNT(*) INTO count_income FROM fee_payments WHERE created_at >= month_start;
    SELECT COUNT(*) INTO count_expenses FROM expenses WHERE "date" >= month_start AND academic_year_id = p_academic_year_id AND (is_deleted IS FALSE OR is_deleted IS NULL);
    SELECT COUNT(*) INTO count_salaries FROM salary_slips WHERE created_at >= month_start AND academic_year_id = p_academic_year_id;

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
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 6.5 Advanced Financial Analytics (Egress-Safe Charting)
CREATE OR REPLACE FUNCTION rpc_get_financial_analytics(p_academic_year_id UUID)
RETURNS JSONB AS $$
DECLARE
    income_total NUMERIC;
    salary_total NUMERIC;
    expense_total NUMERIC;
    categories JSONB;
    monthly_revenue JSONB;
    monthly_expenses JSONB;
BEGIN
    -- 1. Basics (Totals)
    SELECT COALESCE(SUM(amount_paid), 0) INTO income_total FROM fee_payments;
    SELECT COALESCE(SUM(net_pay), 0) INTO salary_total FROM salary_slips WHERE academic_year_id = p_academic_year_id;
    SELECT COALESCE(SUM(amount), 0) INTO expense_total FROM expenses WHERE academic_year_id = p_academic_year_id AND (is_deleted IS FALSE OR is_deleted IS NULL);

    -- 2. Category Breakdown (Combined Expenses + Salaries)
    SELECT jsonb_object_agg(cat, amt) INTO categories
    FROM (
        SELECT COALESCE(category_id, 'General') as cat, SUM(amount) as amt 
        FROM expenses 
        WHERE academic_year_id = p_academic_year_id AND (is_deleted IS FALSE OR is_deleted IS NULL)
        GROUP BY COALESCE(category_id, 'General')
        UNION ALL
        SELECT 'Salaries' as cat, COALESCE(SUM(net_pay), 0) as amt
        FROM salary_slips
        WHERE academic_year_id = p_academic_year_id
    ) t;

    -- 3. Monthly Revenue (Trend Data)
    SELECT jsonb_object_agg(month_num, amt) INTO monthly_revenue
    FROM (
        SELECT extract(month from created_at)::int as month_num, SUM(amount_paid) as amt
        FROM fee_payments
        GROUP BY month_num
    ) t;

    -- 4. Monthly Expenses (Salary Trend Data)
    SELECT jsonb_object_agg(month_num, amt) INTO monthly_expenses
    FROM (
        SELECT extract(month from created_at)::int as month_num, SUM(net_pay) as amt
        FROM salary_slips WHERE academic_year_id = p_academic_year_id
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
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 6.6 Outstanding Heatmap (Class-Wise Aggregation)
CREATE OR REPLACE FUNCTION rpc_get_outstanding_heatmap(p_active_year_id UUID)
RETURNS JSONB AS $$
BEGIN
    RETURN (
        SELECT jsonb_agg(t) FROM (
            SELECT 
                sar.class_name as "class",
                SUM(fi.due_amount) as "amount",
                COUNT(DISTINCT fi.student_id) as "students"
            FROM fee_invoices fi
            JOIN student_academic_records sar ON fi.student_id = sar.student_id
            WHERE sar.academic_year_id = p_active_year_id
              AND fi.due_amount > 0
              AND (sar.status != 'inactive' OR sar.status IS NULL)
            GROUP BY sar.class_name
            ORDER BY SUM(fi.due_amount) DESC
        ) t
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 6.7 Unified Student List (Ultra-Low Egress)
CREATE OR REPLACE FUNCTION rpc_get_student_list(
    p_academic_year_id UUID,
    p_class_name TEXT DEFAULT 'All',
    p_search_query TEXT DEFAULT '',
    p_limit INT DEFAULT 50,
    p_offset INT DEFAULT 0
)
RETURNS JSONB AS $$
BEGIN
    RETURN (
        SELECT COALESCE(jsonb_agg(t), '[]'::jsonb) FROM (
            SELECT 
                sar.id,
                sar.class_name,
                sar.roll_no,
                sar.status,
                sar.student_id,
                jsonb_build_object(
                    'id', s.id,
                    'full_name', s.full_name,
                    'admission_no', s.admission_no,
                    'guardian_name', s.guardian_name,
                    'contact_no', s.contact_no,
                    'profile_url', s.profile_url
                ) as student,
                COALESCE((SELECT SUM(amount_paid) FROM fee_payments WHERE student_id = s.id), 0) as total_paid,
                COALESCE((SELECT SUM(due_amount) FROM fee_invoices WHERE student_id = s.id), 0) as net_balance
            FROM student_academic_records sar
            JOIN students s ON sar.student_id = s.id
            WHERE sar.academic_year_id = p_academic_year_id
              AND (sar.status != 'inactive' OR sar.status IS NULL)
              AND (p_class_name = 'All' OR sar.class_name = p_class_name)
              AND (p_search_query = '' OR s.full_name ILIKE '%' || p_search_query || '%' OR s.admission_no ILIKE '%' || p_search_query || '%')
            ORDER BY sar.class_name, sar.roll_no
            LIMIT p_limit OFFSET p_offset
        ) t
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 6.8 Unified Parent List (Ultra-Low Egress)
CREATE OR REPLACE FUNCTION rpc_get_parent_list(
    p_academic_year_id UUID,
    p_class_name TEXT DEFAULT 'All Classes',
    p_search_query TEXT DEFAULT '',
    p_admission_query TEXT DEFAULT '',
    p_limit INT DEFAULT 50,
    p_offset INT DEFAULT 0
)
RETURNS JSONB AS $$
BEGIN
    RETURN (
        SELECT COALESCE(jsonb_agg(t), '[]'::jsonb) FROM (
            SELECT 
                jsonb_build_object(
                    'id', p.id,
                    'parent_name', p.parent_name,
                    'father_name', p.father_name,
                    'mother_name', p.mother_name,
                    'phone_number', p.phone_number,
                    'email', p.email
                ) as parent,
                COALESCE((
                    SELECT jsonb_agg(jsonb_build_object(
                        'id', s.id,
                        'full_name', s.full_name,
                        'admission_no', s.admission_no,
                        'class_name', sar.class_name
                    ))
                    FROM students s
                    JOIN student_academic_records sar ON s.id = sar.student_id
                    WHERE s.parent_id = p.id 
                      AND sar.academic_year_id = p_academic_year_id
                ), '[]'::jsonb) as students
            FROM parents p
            WHERE (p_search_query = '' OR p.parent_name ILIKE '%' || p_search_query || '%' OR p.phone_number ILIKE '%' || p_search_query || '%' OR p.father_name ILIKE '%' || p_search_query || '%')
              AND (
                p_admission_query = '' OR p.id IN (
                    SELECT parent_id FROM students WHERE full_name ILIKE '%' || p_admission_query || '%' OR admission_no ILIKE '%' || p_admission_query || '%'
                )
              )
              AND (
                p_class_name = 'All Classes' OR p.id IN (
                    SELECT s.parent_id 
                    FROM students s 
                    JOIN student_academic_records sar ON s.id = sar.student_id 
                    WHERE sar.class_name = p_class_name AND sar.academic_year_id = p_academic_year_id
                )
              )
            ORDER BY p.parent_name
            LIMIT p_limit OFFSET p_offset
        ) t
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
