-- MindMesh Phase 2 setup.
--
-- Paste this whole file into Supabase's SQL Editor (same place you
-- ran the earlier "alter table ... add column storage_path" fix)
-- and click Run. It's safe to run more than once.

-- ============================================================
-- 1. Spaced repetition (Knowledge Map "Due for Review")
-- ============================================================

create table if not exists public.concept_schedule (
  id bigint generated always as identity primary key,
  owner_email text not null,
  concept text not null,
  document_name text,
  ease_factor double precision not null default 2.5,
  interval_days integer not null default 0,
  repetitions integer not null default 0,
  next_review_date date not null default current_date,
  last_reviewed_at timestamptz,
  updated_at timestamptz not null default now(),
  unique (owner_email, concept)
);

create index if not exists concept_schedule_due_idx
  on public.concept_schedule (owner_email, next_review_date);

-- ============================================================
-- 2. Semantic (meaning-based) search
--
-- This part only takes effect once you've also set an
-- OPENAI_API_KEY secret and deployed the openai-embed function —
-- see the README's "Semantic search setup" section. Until then,
-- MindMesh keeps working exactly as it does today (keyword search).
-- ============================================================

-- Enables the pgvector extension, which lets Postgres store and
-- compare "embeddings" (a document chunk's meaning, as a list of
-- numbers).
create extension if not exists vector;

-- Add a column to hold each chunk's embedding. 1536 matches
-- OpenAI's text-embedding-3-small model.
alter table public.documents
  add column if not exists embedding vector(1536);

-- Speeds up similarity search once you have a reasonable number of
-- chunks. Harmless to create early.
create index if not exists documents_embedding_idx
  on public.documents using ivfflat (embedding vector_cosine_ops)
  with (lists = 100);

-- The function the app calls to find the chunks whose meaning is
-- closest to a question, scoped to one user's own documents.
create or replace function match_documents (
  query_embedding vector(1536),
  match_owner_email text,
  match_count int default 6
)
returns table (
  id bigint,
  content text,
  file_name text,
  chunk_number int,
  similarity float
)
language sql stable
as $$
  select
    documents.id,
    documents.content,
    documents.file_name,
    documents.chunk_number,
    1 - (documents.embedding <=> query_embedding) as similarity
  from documents
  where documents.owner_email = match_owner_email
    and documents.embedding is not null
  order by documents.embedding <=> query_embedding
  limit match_count;
$$;
