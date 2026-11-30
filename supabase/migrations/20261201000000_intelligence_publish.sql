-- =============================================================================
-- NZ Charities Map — intelligence: the script publishes a run itself
--
-- Apply after 20261124000000_intelligence.sql with the Supabase CLI
-- (`supabase db push`) or paste into the SQL editor. Idempotent: re-running is safe.
--
-- publish_intel_run() switched the pages to a new run and deleted the run before it in one
-- statement. Deleting that run's 29,000 charities took longer than a statement that arrives
-- through the API is given, so the first run with an earlier one to replace failed (30 November 2026).
-- scripts/intelligence.py now sets `published` on the new run, then deletes the old one a few
-- hundred charities at a time, and nothing calls this function any more.
--
-- The script doesn't need this to have been run: it only clears away what is no longer used.
-- =============================================================================

drop function if exists public.publish_intel_run(bigint);
