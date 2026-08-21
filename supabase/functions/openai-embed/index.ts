// Supabase Edge Function: openai-embed
//
// Forwards embedding requests to OpenAI, using an OPENAI_API_KEY
// that lives only as a server-side secret (set with
// `supabase secrets set OPENAI_API_KEY=...`). The Flutter app never
// sees this key, same pattern as groq-proxy.
//
// Used for MindMesh's semantic ("meaning-based") search: instead of
// only matching literal keywords, uploaded document chunks and
// questions are converted into vectors ("embeddings") that can be
// compared for similarity even when the wording is completely
// different.
//
// Deploy with:
//   supabase functions deploy openai-embed
//
// This feature is entirely optional — if OPENAI_API_KEY is never
// set, the app falls back to its existing keyword search
// automatically (see lib/services/rag_service.dart).

const OPENAI_URL = "https://api.openai.com/v1/embeddings";
const DEFAULT_MODEL = "text-embedding-3-small";

// Hard ceilings so a malformed or abusive request can't run up a
// big OpenAI bill through this proxy.
const MAX_INPUTS = 50;
const MAX_INPUT_CHARS = 20000;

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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Only POST is supported." }, 405);
  }

  const apiKey = Deno.env.get("OPENAI_API_KEY");

  if (!apiKey) {
    return jsonResponse(
      {
        error:
          "Server is missing OPENAI_API_KEY. Run: supabase secrets set OPENAI_API_KEY=...",
      },
      500,
    );
  }

  let body: Record<string, unknown>;

  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "Request body must be JSON." }, 400);
  }

  let input = body.input;
  const model =
    typeof body.model === "string" && body.model.trim()
      ? body.model
      : DEFAULT_MODEL;

  if (typeof input === "string") {
    input = [input];
  }

  if (!Array.isArray(input) || input.length === 0) {
    return jsonResponse(
      { error: "'input' must be a non-empty string or array of strings." },
      400,
    );
  }

  if (input.length > MAX_INPUTS) {
    return jsonResponse({ error: "Too many inputs in one request." }, 400);
  }

  for (const item of input) {
    if (typeof item !== "string" || item.length > MAX_INPUT_CHARS) {
      return jsonResponse(
        { error: "An input exceeds the allowed size, or isn't a string." },
        400,
      );
    }
  }

  try {
    const openaiRes = await fetch(OPENAI_URL, {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ input, model }),
    });

    const data = await openaiRes.text();

    return new Response(data, {
      status: openaiRes.status,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (e) {
    return jsonResponse({ error: `Could not reach OpenAI: ${e}` }, 502);
  }
});
