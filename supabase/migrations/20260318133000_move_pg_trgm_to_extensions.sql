-- Move pg_trgm out of the public schema to satisfy Security Advisor.
-- This does not change application behavior; it only relocates the extension
-- objects to the dedicated extensions schema.

BEGIN;

CREATE SCHEMA IF NOT EXISTS extensions;

DO $$
DECLARE
  current_schema_name text;
BEGIN
  SELECT n.nspname
    INTO current_schema_name
  FROM pg_extension e
  JOIN pg_namespace n
    ON n.oid = e.extnamespace
  WHERE e.extname = 'pg_trgm';

  IF current_schema_name IS NULL THEN
    EXECUTE 'CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA extensions';
  ELSIF current_schema_name = 'public' THEN
    EXECUTE 'ALTER EXTENSION pg_trgm SET SCHEMA extensions';
  END IF;
END
$$;

COMMIT;
