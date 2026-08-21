-- MindMesh data-privacy lockdown.
--
-- Paste this whole file into Supabase's SQL Editor and click Run.
-- It's safe to run more than once.
--
-- Why this exists: the app authenticates through Firebase, not
-- Supabase Auth, so Supabase's Row Level Security can't tell one
-- signed-in user's requests from another's (auth.uid()/auth.email()
-- are always empty here) — every request from the app carries the
-- exact same public anon key. Up to now that meant the app was
-- simply trusting whatever owner_email it sent, which means anyone
-- who opened their browser's dev tools could read or write ANY
-- user's documents, quiz history, or knowledge-map data directly
-- against the Supabase REST API — not just their own.
--
-- The real fix is the new `data-proxy` Edge Function (see
-- supabase/functions/data-proxy), which verifies each request's
-- Firebase login before touching the database. This file is the
-- other half: it locks the tables themselves so that ONLY the
-- service-role key (which data-proxy uses, and which is never
-- shipped in the app) can read or write them at all. After running
-- this, the app can no longer talk to these tables directly —
-- it must go through data-proxy, which is exactly the point.
--
-- IMPORTANT — do this in order:
--   1. Deploy data-proxy and confirm the app is calling it (i.e.
--      you've picked up the lib/services/data_proxy_service.dart
--      changes) BEFORE running this file, or the app will lose
--      access to its own data the moment you run this.
--   2. Then run this file.

alter table public.documents enable row level security;
alter table public.concept_schedule enable row level security;
alter table public.learning_progress enable row level security;

-- No policies are added for anon/authenticated on any of the three
-- tables above — in Postgres, enabling RLS with zero permissive
-- policies means "no access" by default, which is exactly what we
-- want here. The service role Supabase gives data-proxy bypasses
-- RLS entirely, so it's unaffected.

-- ------------------------------------------------------------
-- Storage (the 'pdfs' bucket)
-- ------------------------------------------------------------
--
-- Storage access is controlled by policies on storage.objects, the
-- same way table access is controlled by the policies above — but
-- unlike the three tables, this bucket may already have policies on
-- it from when it was first created (Supabase's bucket-creation
-- wizard sometimes suggests an "allow authenticated users" policy).
-- This file can't safely guess and drop policies it can't see, so
-- please also do this manually, once:
--
--   Dashboard > Storage > pdfs > Policies — delete any existing
--   policies there. With none left, direct client access is
--   blocked the same way it is for the three tables above, and
--   data-proxy (via the service role key) keeps working normally.
