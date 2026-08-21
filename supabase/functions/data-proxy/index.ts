// Supabase Edge Function: data-proxy
//
// Every user calls Supabase with the exact same public anon key —
// login is handled entirely by Firebase, and Supabase has no way to
// tell "this request is really from user X" on its own (RLS can't
// help here: the Flutter app never establishes a real Supabase
// session, so auth.uid()/auth.email() are always null). Until now
// that meant the app trusted whatever owner_email the client sent,
// which means anyone who opened dev tools could read or write ANY
// user's documents, quiz history, and knowledge-map data directly
// against the Supabase REST API.
//
// This function is the fix: it verifies the caller's Firebase ID
// token itself (same cryptographic verification Firebase's own
// servers do — checks the signature against Google's public keys,
// the issuer, the audience, and expiry), and only then performs the
// requested database/storage operation, using the *verified* email
// (and Firebase UID) — never a client-supplied one. The Flutter app
// switches from calling Supabase directly to calling this function
// instead; see lib/services/data_proxy_service.dart.
//
// Deploy with:
//   supabase functions deploy data-proxy
//
// No extra secrets need to be set — SUPABASE_URL and
// SUPABASE_SERVICE_ROLE_KEY are auto-injected into every Edge
// Function by Supabase.
//
// Also run supabase/sql/lockdown_setup.sql once (see the README) —
// that's what actually blocks the old direct-access path; this
// function alone doesn't do anything until that's in place.

import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";

// MindMesh's Firebase project ID (from lib/firebase_options.dart —
// this is public information, the same value already shipped inside
// the app bundle, not a secret).
const FIREBASE_PROJECT_ID = "mindmesh-d43d8";
const FIREBASE_ISSUER = `https://securetoken.google.com/${FIREBASE_PROJECT_ID}`;
const FIREBASE_JWKS_URL =
  "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com";

const firebaseJwks = createRemoteJWKSet(new URL(FIREBASE_JWKS_URL));

const STORAGE_BUCKET = "pdfs";
const MAX_UPLOAD_BYTES = 20 * 1024 * 1024; // 20MB — generous for lecture PDFs.

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

interface VerifiedCaller {
  email: string;
  uid: string;
}

// Verifies the Firebase ID token in the Authorization header and
// returns the caller's verified email + UID. Throws on anything
// that doesn't check out — expired token, bad signature, wrong
// Firebase project, missing email claim.
async function verifyCaller(req: Request): Promise<VerifiedCaller> {
  const authHeader = req.headers.get("Authorization") ?? "";
  const match = authHeader.match(/^Bearer (.+)$/);

  if (!match) {
    throw new Error("Missing bearer token.");
  }

  const { payload } = await jwtVerify(match[1], firebaseJwks, {
    issuer: FIREBASE_ISSUER,
    audience: FIREBASE_PROJECT_ID,
  });

  const email = payload.email;
  const uid = payload.sub;

  if (typeof email !== "string" || !email) {
    throw new Error("Token has no email claim.");
  }
  if (typeof uid !== "string" || !uid) {
    throw new Error("Token has no subject (uid) claim.");
  }

  return { email, uid };
}

function adminClient(): SupabaseClient {
  const url = Deno.env.get("SUPABASE_URL")!;
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  return createClient(url, serviceRoleKey, {
    auth: { persistSession: false },
  });
}

// ------------------------------------------------------------
// documents
// ------------------------------------------------------------

async function listDocuments(db: SupabaseClient, email: string) {
  const { data, error } = await db
    .from("documents")
    .select()
    .eq("owner_email", email)
    .order("created_at");
  if (error) throw error;
  return data;
}

async function insertDocuments(
  db: SupabaseClient,
  email: string,
  rows: Record<string, unknown>[],
) {
  if (!Array.isArray(rows) || rows.length === 0) {
    throw new Error("'rows' must be a non-empty array.");
  }
  // Force the real owner on every row — never trust what the client
  // sent, that's the entire point of this function.
  const safeRows = rows.map((row) => ({ ...row, owner_email: email }));
  const { data, error } = await db.from("documents").insert(safeRows).select();
  if (error) throw error;
  return data;
}

async function deleteDocumentsByFileId(
  db: SupabaseClient,
  email: string,
  fileId: string,
) {
  const { error } = await db
    .from("documents")
    .delete()
    .eq("owner_email", email)
    .eq("file_id", fileId);
  if (error) throw error;
  return { ok: true };
}

async function deleteDocumentById(
  db: SupabaseClient,
  email: string,
  id: number,
) {
  // Scoped to owner_email as well as id — the old direct-Supabase
  // code only checked id, so any signed-in user could delete any
  // other user's document row just by guessing/incrementing an id.
  const { error } = await db
    .from("documents")
    .delete()
    .eq("owner_email", email)
    .eq("id", id);
  if (error) throw error;
  return { ok: true };
}

async function keywordSearchDocuments(
  db: SupabaseClient,
  email: string,
  words: string[],
) {
  if (!Array.isArray(words) || words.length === 0) return [];
  const orFilter = words
    .slice(0, 8)
    .map((w) => `content.ilike.%${w}%`)
    .join(",");
  const { data, error } = await db
    .from("documents")
    .select("id, content, file_name, chunk_number")
    .eq("owner_email", email)
    .or(orFilter)
    .limit(30);
  if (error) throw error;
  return data;
}

async function matchDocuments(
  db: SupabaseClient,
  email: string,
  queryEmbedding: number[],
  matchCount: number,
) {
  const { data, error } = await db.rpc("match_documents", {
    query_embedding: queryEmbedding,
    match_owner_email: email,
    match_count: matchCount ?? 6,
  });
  if (error) throw error;
  return data;
}

async function pendingEmbeddings(db: SupabaseClient, email: string) {
  const { data, error } = await db
    .from("documents")
    .select("id, content")
    .eq("owner_email", email)
    .filter("embedding", "is", null);
  if (error) throw error;
  return data;
}

async function updateEmbedding(
  db: SupabaseClient,
  email: string,
  id: number,
  embedding: number[],
) {
  const { error } = await db
    .from("documents")
    .update({ embedding })
    .eq("owner_email", email)
    .eq("id", id);
  if (error) throw error;
  return { ok: true };
}

// ------------------------------------------------------------
// storage (pdfs bucket)
// ------------------------------------------------------------

async function uploadDocumentFile(
  db: SupabaseClient,
  uid: string,
  fileName: string,
  contentType: string,
  bytes: Uint8Array,
): Promise<{ storagePath: string }> {
  if (bytes.byteLength > MAX_UPLOAD_BYTES) {
    throw new Error(
      `File is too large (${(bytes.byteLength / 1024 / 1024).toFixed(1)}MB) — the limit is ${MAX_UPLOAD_BYTES / 1024 / 1024}MB.`,
    );
  }

  // Every user's files live under their own uid folder — this is
  // also what makes the ownership check in getSignedUrl below safe.
  const storagePath = `${uid}/${fileName}`;

  const { error } = await db.storage
    .from(STORAGE_BUCKET)
    .upload(storagePath, bytes, { contentType, upsert: true });

  if (error) throw error;
  return { storagePath };
}

async function getSignedUrl(
  db: SupabaseClient,
  uid: string,
  storagePath: string,
) {
  // A user may only ever get a signed URL for a file inside their
  // own uid folder.
  if (!storagePath.startsWith(`${uid}/`)) {
    throw new Error("Not your file.");
  }

  const { data, error } = await db.storage
    .from(STORAGE_BUCKET)
    .createSignedUrl(storagePath, 3600);

  if (error) throw error;
  return { signedUrl: data.signedUrl };
}

// ------------------------------------------------------------
// concept_schedule
// ------------------------------------------------------------

async function getConceptScheduleOne(
  db: SupabaseClient,
  email: string,
  concept: string,
) {
  const { data, error } = await db
    .from("concept_schedule")
    .select()
    .eq("owner_email", email)
    .eq("concept", concept)
    .maybeSingle();
  if (error) throw error;
  return data;
}

async function upsertConceptSchedule(
  db: SupabaseClient,
  email: string,
  row: Record<string, unknown>,
) {
  const safeRow = { ...row, owner_email: email };
  const { error } = await db
    .from("concept_schedule")
    .upsert(safeRow, { onConflict: "owner_email,concept" });
  if (error) throw error;
  return { ok: true };
}

async function listConceptSchedule(db: SupabaseClient, email: string) {
  const { data, error } = await db
    .from("concept_schedule")
    .select()
    .eq("owner_email", email)
    .order("next_review_date", { ascending: true });
  if (error) throw error;
  return data;
}

// ------------------------------------------------------------
// learning_progress
// ------------------------------------------------------------

async function insertLearningProgress(
  db: SupabaseClient,
  email: string,
  rows: Record<string, unknown>[],
) {
  if (!Array.isArray(rows) || rows.length === 0) {
    throw new Error("'rows' must be a non-empty array.");
  }
  const safeRows = rows.map((row) => ({ ...row, owner_email: email }));
  const { error } = await db.from("learning_progress").insert(safeRows);
  if (error) throw error;
  return { ok: true };
}

async function listLearningProgress(
  db: SupabaseClient,
  email: string,
  documentName?: string,
) {
  let query = db
    .from("learning_progress")
    .select("concept, prerequisite, correct, difficulty, created_at")
    .eq("owner_email", email);

  if (documentName && documentName.trim()) {
    query = query.eq("document_name", documentName);
  }

  const { data, error } = await query.order("created_at", {
    ascending: true,
  });
  if (error) throw error;
  return data;
}

// ------------------------------------------------------------
// dispatch
// ------------------------------------------------------------

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Only POST is supported." }, 405);
  }

  let caller: VerifiedCaller;
  try {
    caller = await verifyCaller(req);
  } catch (e) {
    return jsonResponse({ error: `Not signed in: ${e}` }, 401);
  }

  const url = new URL(req.url);
  const action = url.searchParams.get("action");

  if (!action) {
    return jsonResponse({ error: "Missing 'action' query parameter." }, 400);
  }

  const db = adminClient();

  try {
    // The one binary-body action — everything else below is JSON.
    if (action === "upload_document_file") {
      const fileName = url.searchParams.get("fileName");
      const contentType =
        url.searchParams.get("contentType") ?? "application/octet-stream";

      if (!fileName) {
        return jsonResponse({ error: "Missing 'fileName' query param." }, 400);
      }

      const bytes = new Uint8Array(await req.arrayBuffer());
      const result = await uploadDocumentFile(
        db,
        caller.uid,
        fileName,
        contentType,
        bytes,
      );
      return jsonResponse(result);
    }

    let body: Record<string, unknown> = {};
    try {
      const text = await req.text();
      if (text) body = JSON.parse(text);
    } catch {
      return jsonResponse({ error: "Request body must be JSON." }, 400);
    }

    switch (action) {
      case "list_documents":
        return jsonResponse(await listDocuments(db, caller.email));

      case "insert_documents":
        return jsonResponse(
          await insertDocuments(
            db,
            caller.email,
            body.rows as Record<string, unknown>[],
          ),
        );

      case "delete_documents_by_file_id":
        return jsonResponse(
          await deleteDocumentsByFileId(
            db,
            caller.email,
            String(body.fileId ?? ""),
          ),
        );

      case "delete_document_by_id":
        return jsonResponse(
          await deleteDocumentById(db, caller.email, Number(body.id)),
        );

      case "keyword_search_documents":
        return jsonResponse(
          await keywordSearchDocuments(
            db,
            caller.email,
            (body.words as string[]) ?? [],
          ),
        );

      case "match_documents":
        return jsonResponse(
          await matchDocuments(
            db,
            caller.email,
            (body.queryEmbedding as number[]) ?? [],
            Number(body.matchCount ?? 6),
          ),
        );

      case "pending_embeddings":
        return jsonResponse(await pendingEmbeddings(db, caller.email));

      case "update_embedding":
        return jsonResponse(
          await updateEmbedding(
            db,
            caller.email,
            Number(body.id),
            (body.embedding as number[]) ?? [],
          ),
        );

      case "get_signed_url":
        return jsonResponse(
          await getSignedUrl(db, caller.uid, String(body.storagePath ?? "")),
        );

      case "get_concept_schedule_one":
        return jsonResponse(
          await getConceptScheduleOne(
            db,
            caller.email,
            String(body.concept ?? ""),
          ),
        );

      case "upsert_concept_schedule":
        return jsonResponse(
          await upsertConceptSchedule(
            db,
            caller.email,
            (body.row as Record<string, unknown>) ?? {},
          ),
        );

      case "list_concept_schedule":
        return jsonResponse(await listConceptSchedule(db, caller.email));

      case "insert_learning_progress":
        return jsonResponse(
          await insertLearningProgress(
            db,
            caller.email,
            body.rows as Record<string, unknown>[],
          ),
        );

      case "list_learning_progress":
        return jsonResponse(
          await listLearningProgress(
            db,
            caller.email,
            body.documentName as string | undefined,
          ),
        );

      default:
        return jsonResponse({ error: `Unknown action '${action}'.` }, 400);
    }
  } catch (e) {
    return jsonResponse({ error: `${e}` }, 500);
  }
});
