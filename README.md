# mindmesh

A Flutter study assistant: upload PDFs/text notes, ask questions against them (RAG), and generate summaries, flashcards, and adaptive quizzes via Groq.

## Setup after cloning

1. `flutter pub get`
2. Set up Firebase (`firebase_options.dart` is already generated) and Supabase (URL/anon key are in `lib/main.dart`).
3. **Deploy the `groq-proxy` Edge Function** — the app calls Groq through this function instead of holding an API key itself. See "Groq API key setup" below.

## Groq API key setup (important — read this)

The Groq API key used to be shipped inside `.env` and bundled directly into the compiled app, which meant it could be extracted from any built APK/IPA/web bundle. It has been moved server-side into a Supabase Edge Function (`supabase/functions/groq-proxy`) that holds the key as a secret; the Flutter app now calls that function instead of `api.groq.com` directly.

To finish the setup:

1. **Rotate your Groq key.** The old key was exposed in the app bundle and should be treated as compromised — generate a new one at https://console.groq.com/keys and revoke the old one.
2. **Install the Supabase CLI** if you don't have it: https://supabase.com/docs/guides/cli/getting-started
3. **Log in and link this project:**
   ```
   supabase login
   supabase link --project-ref <your-project-ref>
   ```
   (Your project ref is the subdomain in your Supabase URL, e.g. `jlewykqvktuaiemkggmd`.)
4. **Set the secret** (use your new key, not the old one):
   ```
   supabase secrets set GROQ_API_KEY=your-new-key-here
   ```
5. **Deploy the function:**
   ```
   supabase functions deploy groq-proxy
   ```
6. Run the app as usual (`flutter run`). Chat, summaries, flashcards, and quizzes now go through the Edge Function.

Note: this Edge Function is deployed with Supabase's default JWT verification, which accepts any request carrying your Supabase anon key (the same key already embedded in the app) — it stops the key from being extractable from the binary, but it isn't per-user access control, since the app authenticates through Firebase rather than Supabase Auth. If you want to fully lock the function down to your own signed-in users, the next step would be verifying the Firebase ID token inside the function itself.

### Rate limiting (do this before sharing the app publicly)

Since every user hits `groq-proxy` with the same anon key, there's no per-user quota by default — one person (or a script) could otherwise hammer the chat endpoint and run up your Groq bill. `groq-proxy` now throttles by caller IP (30 requests/hour by default — see `RATE_LIMIT_MAX_REQUESTS` near the top of `supabase/functions/groq-proxy/index.ts` if you want a different number).

To turn it on:

1. Open Supabase's SQL Editor and paste in the entire contents of `supabase/sql/rate_limit_setup.sql`, then click Run. It's safe to run more than once.
2. Redeploy the function so it picks up the new code:
   ```
   supabase functions deploy groq-proxy
   ```

Until step 1 is done, the function fails *open* — it just can't remember request counts yet, so nothing is throttled, but nothing breaks either. This only limits by IP, not by real per-user identity (see the note above), so it's a blunt-but-real backstop rather than a perfect one.

### Data privacy lockdown (do this before sharing the app publicly)

This is the fix for the note above: every MindMesh user hits Supabase with the exact same public anon key (login is handled by Firebase, not Supabase Auth), so Supabase's Row Level Security had no way to tell one user's requests from another's — the app was simply trusting whatever `owner_email` it sent. Until this is set up, anyone with their browser's dev tools open can read or write *any* user's documents, quiz history, or knowledge-map data directly against the Supabase REST API, not just their own.

The fix has two halves:

- **`data-proxy`** (`supabase/functions/data-proxy`) — a new Edge Function that verifies each request's Firebase login for itself (the same cryptographic check Firebase's own servers do), then performs the actual database/storage operation using the *verified* identity, never one the client claims. The app now calls this instead of talking to Supabase's `documents`, `concept_schedule`, and `learning_progress` tables (and the `pdfs` storage bucket) directly — see `lib/services/data_proxy_service.dart`.
- **`lockdown_setup.sql`** — locks those tables so *only* `data-proxy` (using the service role key, which is never shipped in the app) can reach them at all. Without this step, the old direct-access path stays open even after `data-proxy` is deployed.

To turn it on:

1. **Deploy the function:**
   ```
   supabase functions deploy data-proxy
   ```
   This one needs `--no-verify-jwt` behavior, which is already set for it in `supabase/config.toml` — you don't need to pass any extra flag. (It's off for this function specifically because it receives a Firebase ID token, not a Supabase-signed one; `groq-proxy` and `openai-embed` are unaffected and keep Supabase's normal check.)
2. **Confirm the app is using it** — run the app (`flutter run` or a fresh `flutter build web`) and check that uploading, opening, and deleting a document, chatting, and taking a quiz all still work. They now go through `data-proxy` under the hood.
3. **Only once step 2 is confirmed working**, open Supabase's SQL Editor and paste in the entire contents of `supabase/sql/lockdown_setup.sql`, then click Run. It's safe to run more than once. Doing this *before* confirming step 2 will lock the app out of its own data — read the comments at the top of that file for why the order matters.
4. **One manual step SQL can't safely do:** in the Supabase Dashboard, go to Storage > `pdfs` > Policies and delete any existing policies there (a bucket sometimes gets a default "allow authenticated users" policy when it's first created). With none left, direct client access to file storage is blocked the same way the tables are, and `data-proxy` keeps working normally since it uses the service role key.

No extra secrets need to be set for `data-proxy` — like the other functions, `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` are auto-injected by Supabase.

## Phase 2 setup: light/dark mode, spaced repetition, semantic search

Three features shipped together in this update:

- **Light/dark mode** — a toggle in Profile & Settings > Appearance. Works immediately, no setup needed.
- **Spaced repetition** — the Knowledge Map now schedules concepts for review (using the SM-2 algorithm, the same approach behind apps like Anki) and shows a "Due for Review" section with a one-tap mini-quiz. Needs one SQL step below.
- **Semantic search** — chat can find relevant material by meaning, not just exact keywords, once you set up an OpenAI API key. Entirely optional — without it, chat keeps working exactly as it does today via keyword search.

### 1. Run the SQL migration (required for spaced repetition)

Open Supabase's SQL Editor (same place you ran the `storage_path` fix earlier) and paste in the entire contents of `supabase/sql/phase2_setup.sql`, then click Run. It's safe to run more than once. This creates the `concept_schedule` table (spaced repetition) and also prepares the `documents` table for semantic search — the semantic search half only does anything once you complete step 2 below.

### 2. Semantic search setup (optional)

1. **Create an OpenAI account and API key** at https://platform.openai.com/api-keys if you don't already have one. (This uses OpenAI's embeddings API, which is separate from Groq — Groq doesn't offer embeddings.)
2. **Set the secret:**
   ```
   supabase secrets set OPENAI_API_KEY=your-key-here
   ```
3. **Deploy the new function:**
   ```
   supabase functions deploy openai-embed
   ```
4. New uploads will automatically get embeddings from now on. For documents you uploaded before this step, open **Profile & Settings > Smart search > Update older documents** once to backfill them.

Embeddings cost a fraction of a cent per document (OpenAI's `text-embedding-3-small` is $0.02 per 1M tokens) — for a typical study document this is well under $0.01.

### Testing spaced repetition

Take an adaptive quiz as usual. Concepts you answer correctly are scheduled for review starting the next day (that's the point of spaced repetition — it wouldn't be much of a "space" otherwise). Concepts you get **wrong** become due for review immediately, so if you want to see the "Due for Review" section on the Knowledge Map right away without waiting a day, deliberately miss a question and check back.

## Getting Started (Flutter)

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
