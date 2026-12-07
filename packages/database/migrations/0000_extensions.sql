-- 0000 · Extensions
-- On Supabase, extensions live in schema "extensions" (it already exists there).
-- On plain Postgres (CI, local Docker) we create the schema so both look the same.
CREATE SCHEMA IF NOT EXISTS extensions;

CREATE EXTENSION IF NOT EXISTS pgcrypto   WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS citext     WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS postgis    WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA extensions;

-- pg_cron runs SQL-only sweeps on Supabase (ADR-0012). Plain Postgres images usually
-- lack it; then the jobs project triggers the same SQL instead. Never fail on this.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_available_extensions WHERE name = 'pg_cron') THEN
    BEGIN
      CREATE EXTENSION IF NOT EXISTS pg_cron;
    EXCEPTION WHEN OTHERS THEN
      RAISE NOTICE 'pg_cron is available but could not be enabled: %', SQLERRM;
    END;
  ELSE
    RAISE NOTICE 'pg_cron not available on this server';
  END IF;
END $$;
