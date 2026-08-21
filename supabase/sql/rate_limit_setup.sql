-- MindMesh rate-limit setup.
--
-- Paste this whole file into Supabase's SQL Editor and click Run.
-- It's safe to run more than once.
--
-- This backs the groq-proxy Edge Function's per-IP rate limiting
-- (see supabase/functions/groq-proxy/index.ts) — without this
-- table, that function still runs fine, it just can't remember how
-- many requests an IP has made recently, so it fails open (allows
-- every request through) until this is set up.

create table if not exists public.rate_limit_log (
  id bigint generated always as identity primary key,
  client_ip text not null,
  created_at timestamptz not null default now()
);

create index if not exists rate_limit_log_ip_time_idx
  on public.rate_limit_log (client_ip, created_at);

-- Lock this table down from the app entirely. Only the Edge
-- Function (using your project's service role key, which bypasses
-- RLS) should ever read or write it — no one calling this from the
-- Flutter app with the public anon key has any business touching
-- it. Enabling RLS with zero policies for anon/authenticated blocks
-- both by default.
alter table public.rate_limit_log enable row level security;

-- Optional housekeeping so this table doesn't grow forever. Safe to
-- skip — it's just IP addresses and timestamps, nothing sensitive —
-- but if you want to trim it occasionally, run:
--
--   delete from public.rate_limit_log
--   where created_at < now() - interval '7 days';
