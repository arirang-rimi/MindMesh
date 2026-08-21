// Supabase Edge Function: groq-proxy
//
// Forwards chat-completion requests to Groq, using a GROQ_API_KEY
// that lives only as a server-side secret (set with
// `supabase secrets set GROQ_API_KEY=...`). The Flutter app never
// sees this key — it calls this function instead of api.groq.com
// directly.
//
// Deploy with:
//   supabase functions deploy groq-proxy
//
// By default Supabase verifies the caller has a valid Supabase JWT
// (the anon key counts) before this code even runs, which keeps the
// function from being invoked by completely anonymous requests that
// don't have your Supabase project's keys.
//
// Rate limiting: every MindMesh user calls this with the same public
// anon key (there's no per-user Supabase session — login is handled
// by Firebase), so this function can't tell "user A" from "user B"
// by key alone. What it *can* see is the caller's IP address, so
// requests are throttled per IP using a small log table
// (rate_limit_log — see supabase/sql/rate_limit_setup.sql). This
// won't stop someone on a VPN that rotates IPs, but it stops the
// much more common case: one person (or one script) hammering the
// chat endpoint and running up your Groq bill.

const GROQ_URL = "https://api.groq.com/openai/v1/chat/completions";

// Hard ceilings so a malformed or abusive request can't run up a
// huge Groq bill through this proxy.
const MAX_TOKENS_CEILING = 4096;
const MAX_MESSAGES = 40;
const MAX_MESSAGE_CHARS = 20000;

// Rate limit: at most this many requests from the same IP within
// the window below. Generous enough for genuine back-and-forth
// studying, tight enough to blunt a spam loop.
const RATE_LIMIT_MAX_REQUESTS = 30;
const RATE_LIMIT_WINDOW_MINUTES = 60;

function getClientIp(req: Request): string {
  const xff = req.headers.get("x-forwarded-for");
  if (xff) return xff.split(",")[0].trim();
  return req.headers.get("cf-connecting-ip") ?? "unknown";
}

// Returns true if this IP is currently OVER the limit (and should be
// rejected). Fails OPEN (allows the request through) if the rate
// limit table can't be reached, so a Supabase hiccup never takes
// down chat entirely — the size ceilings above are still in effect
// either way.
async function isRateLimited(
  supabaseUrl: string,
  serviceRoleKey: string,
  clientIp: string,
): Promise<boolean> {
  try {
    const windowStart = new Date(
      Date.now() - RATE_LIMIT_WINDOW_MINUTES * 60 * 1000,
    ).toISOString();

    const countRes = await fetch(
      `${supabaseUrl}/rest/v1/rate_limit_log?select=id&client_ip=eq.${encodeURIComponent(clientIp)}&created_at=gte.${encodeURIComponent(windowStart)}&limit=${RATE_LIMIT_MAX_REQUESTS}`,
      {
        headers: {
          "apikey": serviceRoleKey,
          "Authorization": `Bearer ${serviceRoleKey}`,
        },
      },
    );

    if (!countRes.ok) return false;

    const rows = await countRes.json();
    if (Array.isArray(rows) && rows.length >= RATE_LIMIT_MAX_REQUESTS) {
      return true;
    }

    // Log this request (fire-and-forget-ish, but awaited so a slow
    // insert can't race the next check under heavy load).
    await fetch(`${supabaseUrl}/rest/v1/rate_limit_log`, {
      method: "POST",
      headers: {
        "apikey": serviceRoleKey,
        "Authorization": `Bearer ${serviceRoleKey}`,
        "Content-Type": "application/json",
        "Prefer": "return=minimal",
      },
      body: JSON.stringify({ client_ip: clientIp }),
    });

    return false;
  } catch {
    return false;
  }
}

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

  const apiKey = Deno.env.get("GROQ_API_KEY");

  if (!apiKey) {
    return jsonResponse(
      { error: "Server is missing GROQ_API_KEY. Run: supabase secrets set GROQ_API_KEY=..." },
      500,
    );
  }

  // Supabase auto-injects these into every Edge Function — no
  // `supabase secrets set` needed for them specifically.
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (supabaseUrl && serviceRoleKey) {
    const clientIp = getClientIp(req);
    const limited = await isRateLimited(supabaseUrl, serviceRoleKey, clientIp);
    if (limited) {
      return jsonResponse(
        {
          error:
            `You've hit the chat limit (${RATE_LIMIT_MAX_REQUESTS} messages per hour). Please try again a bit later.`,
        },
        429,
      );
    }
  }

  let body: Record<string, unknown>;

  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "Request body must be JSON." }, 400);
  }

  const { model, messages, temperature, max_tokens, response_format } = body;

  if (typeof model !== "string" || !model.trim()) {
    return jsonResponse({ error: "'model' is required." }, 400);
  }

  if (!Array.isArray(messages) || messages.length === 0) {
    return jsonResponse({ error: "'messages' must be a non-empty array." }, 400);
  }

  if (messages.length > MAX_MESSAGES) {
    return jsonResponse({ error: "Too many messages." }, 400);
  }

  for (const m of messages) {
    const content = (m as Record<string, unknown>)?.content;
    if (typeof content === "string" && content.length > MAX_MESSAGE_CHARS) {
      return jsonResponse({ error: "A message exceeds the allowed size." }, 400);
    }
  }

  const safeMaxTokens = Math.min(
    typeof max_tokens === "number" && max_tokens > 0 ? max_tokens : 1024,
    MAX_TOKENS_CEILING,
  );

  try {
    const groqRes = await fetch(GROQ_URL, {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model,
        messages,
        temperature: typeof temperature === "number" ? temperature : 0.2,
        max_tokens: safeMaxTokens,
        ...(response_format ? { response_format } : {}),
      }),
    });

    const data = await groqRes.text();

    return new Response(data, {
      status: groqRes.status,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (e) {
    return jsonResponse({ error: `Could not reach Groq: ${e}` }, 502);
  }
});
