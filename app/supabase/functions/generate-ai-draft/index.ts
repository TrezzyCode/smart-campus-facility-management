import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};

type JsonRecord = Record<string, unknown>;
type KnowledgeArticle = {
  id: string;
  title: string;
  category: string;
  content: string;
  keywords: string[];
};

class GeminiRequestError extends Error {
  constructor(message: string, readonly attempts: number) {
    super(message);
    this.name = "GeminiRequestError";
  }
}

function response(body: JsonRecord, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function secretKey(): string {
  const legacy = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  const named = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}") as
    Record<string, string>;
  return named.default ?? "";
}

function anonymize(value: string): string {
  return value
    .replace(/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi, "[email removed]")
    .replace(/\b(?:\d{1,3}\.){3}\d{1,3}\b/g, "[IP removed]")
    .replace(/\b(?:\+?\d[\d -]{7,}\d)\b/g, "[phone removed]")
    .replace(/\b[A-Z]{2,6}-?\d{4,}\b/gi, "[identifier removed]")
    .slice(0, 2000);
}

function asObject(value: unknown): JsonRecord | null {
  return value != null && typeof value === "object" && !Array.isArray(value)
    ? value as JsonRecord
    : null;
}

function words(value: string): Set<string> {
  return new Set(
    value.toLowerCase().split(/[^a-z0-9-]+/)
      .map((word) => word.trim())
      .filter((word) => word.length >= 3),
  );
}

function relevantKnowledge(
  query: string,
  articles: KnowledgeArticle[],
): KnowledgeArticle[] {
  const queryWords = words(query);
  return articles.map((article) => {
    const keywordWords = words(article.keywords.join(" "));
    const headingWords = words(`${article.title} ${article.category}`);
    let score = 0;
    for (const word of queryWords) {
      if (keywordWords.has(word)) score += 3;
      if (headingWords.has(word)) score += 2;
      if (article.content.toLowerCase().includes(word)) score += 1;
    }
    return { article, score };
  }).filter((item) => item.score > 0)
    .sort((left, right) => right.score - left.score)
    .slice(0, 4)
    .map((item) => item.article);
}

function delay(milliseconds: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, milliseconds));
}

async function requestGemini(
  modelKey: string,
  apiKey: string,
  payload: JsonRecord,
): Promise<{ body: JsonRecord; attempts: number }> {
  const endpoint =
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(modelKey)}:generateContent`;
  let lastMessage = "Gemini request failed";

  for (let attempt = 1; attempt <= 3; attempt += 1) {
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 30000);
    try {
      const result = await fetch(endpoint, {
        method: "POST",
        signal: controller.signal,
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": apiKey,
        },
        body: JSON.stringify(payload),
      });
      if (result.ok) {
        return {
          body: await result.json() as JsonRecord,
          attempts: attempt,
        };
      }
      lastMessage = `Gemini HTTP ${result.status}`;
      const retryable = result.status === 429 || result.status >= 500;
      if (!retryable) throw new GeminiRequestError(lastMessage, attempt);
    } catch (error) {
      if (error instanceof GeminiRequestError) throw error;
      const timedOut = error instanceof DOMException && error.name === "AbortError";
      lastMessage = timedOut
        ? "Gemini request timed out"
        : error instanceof Error
        ? error.message
        : "Gemini network request failed";
    } finally {
      clearTimeout(timeout);
    }

    if (attempt < 3) {
      const backoff = 800 * 2 ** (attempt - 1) + Math.floor(Math.random() * 250);
      await delay(backoff);
    }
  }
  throw new GeminiRequestError(`${lastMessage} after 3 attempts`, 3);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return response({ error: "Method not allowed" }, 405);

  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.startsWith("Bearer ")
    ? authorization.slice(7)
    : "";
  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceKey = secretKey();
  const geminiKey = Deno.env.get("GEMINI_API_KEY") ?? "";
  if (!url || !serviceKey) {
    console.error("server_configuration_incomplete", {
      hasUrl: Boolean(url),
      hasServiceKey: Boolean(serviceKey),
    });
    return response({ error: "Server configuration is incomplete" }, 500);
  }
  if (!token) return response({ error: "Authentication required" }, 401);

  // New sb_secret keys must be sent as `apikey`, never as a Bearer JWT.
  // Preserve a real user Bearer token only for explicit Auth requests.
  const adminFetch: typeof fetch = (input, init = {}) => {
    const headers = new Headers(init.headers);
    if (headers.get("Authorization") === `Bearer ${serviceKey}`) {
      headers.delete("Authorization");
    }
    headers.set("apikey", serviceKey);
    return fetch(input, { ...init, headers });
  };
  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { fetch: adminFetch },
  });
  const { data: authData, error: authError } = await admin.auth.getUser(token);
  if (authError || !authData.user) {
    console.error("user_authentication_failed", {
      code: authError?.code ?? null,
      message: authError?.message ?? "user_not_found",
    });
    return response({ error: "Invalid session" }, 401);
  }
  const userId = authData.user.id;

  let payload: JsonRecord;
  try {
    payload = asObject(await req.json()) ?? {};
  } catch {
    return response({ error: "Invalid JSON body" }, 400);
  }
  const sourceMessageId = typeof payload.source_message_id === "string"
    ? payload.source_message_id
    : "";
  if (!sourceMessageId) return response({ error: "source_message_id is required" }, 400);

  const { data: message, error: messageError } = await admin
    .from("direct_messages")
    .select("id, conversation_id, sender_id, sender_name, body, created_at, attachment_path")
    .eq("id", sourceMessageId)
    .maybeSingle();
  if (messageError || !message) {
    console.error("direct_message_lookup_failed", {
      sourceMessageId,
      code: messageError?.code ?? null,
      message: messageError?.message ?? "row_not_found",
    });
    return response({ error: "Message not found" }, 404);
  }
  if (message.sender_id !== userId) return response({ error: "Not authorized" }, 403);
  if (message.attachment_path) return response({ skipped: true, reason: "attachment" });

  const [{ data: profile }, { data: conversation }] = await Promise.all([
    admin.from("profiles").select("id, role, is_active").eq("id", userId).maybeSingle(),
    admin.from("direct_conversations")
      .select("id, student_id, staff_id, subject, status")
      .eq("id", message.conversation_id)
      .maybeSingle(),
  ]);
  if (!profile?.is_active || profile.role !== "student") {
    return response({ error: "Student access required" }, 403);
  }
  if (!conversation || conversation.student_id !== userId || conversation.status !== "open") {
    return response({ error: "Open conversation not found" }, 409);
  }

  const { data: draft } = await admin.from("ai_reply_drafts")
    .select("id, job_id, status, provider")
    .eq("source_message_id", sourceMessageId)
    .maybeSingle();
  if (!draft) return response({ error: "Fallback draft was not created" }, 409);
  if (draft.status !== "pending_review") {
    return response({ skipped: true, reason: "already_reviewed" });
  }
  if (draft.provider === "google") return response({ ok: true, idempotent: true });

  const { data: workflow } = await admin.from("ai_workflow_config")
    .select("model_id, prompt_version, temperature, max_output_tokens, is_enabled")
    .eq("workflow_key", "student_reply_draft")
    .maybeSingle();
  if (!workflow?.is_enabled) return response({ fallback: true, reason: "workflow_disabled" }, 202);

  const [
    { data: model },
    { data: prompt },
    { data: summary },
    { data: recent },
    { data: knowledgeArticles },
  ] =
    await Promise.all([
      admin.from("ai_model_registry")
        .select("provider, model_key, is_enabled")
        .eq("id", workflow.model_id)
        .maybeSingle(),
      admin.from("ai_prompt_templates")
        .select("system_prompt, output_schema")
        .eq("workflow_key", "student_reply_draft")
        .eq("version", workflow.prompt_version)
        .eq("is_active", true)
        .maybeSingle(),
      admin.from("conversation_summaries")
        .select("summary")
        .eq("conversation_id", conversation.id)
        .maybeSingle(),
      admin.from("direct_messages")
        .select("sender_id, body, created_at")
        .eq("conversation_id", conversation.id)
        .lte("created_at", message.created_at)
        .order("created_at", { ascending: false })
        .limit(12),
      admin.from("ai_knowledge_articles")
        .select("id, title, category, content, keywords")
        .eq("status", "published"),
    ]);

  if (!geminiKey || !model?.is_enabled || model.provider !== "google" || !prompt) {
    return response({ fallback: true, reason: "model_not_configured" }, 202);
  }

  const transcript = [...(recent ?? [])].reverse().map((item) => {
    const role = item.sender_id === conversation.student_id ? "Student" : "Staff";
    return `${role}: ${anonymize(item.body)}`;
  }).join("\n");
  const approvedKnowledge = relevantKnowledge(
    `${conversation.subject} ${message.body}`,
    (knowledgeArticles ?? []) as KnowledgeArticle[],
  );
  const knowledgeContext = approvedKnowledge.length == 0
    ? "No relevant approved campus knowledge was found. Flag the draft for Staff verification."
    : approvedKnowledge.map((article, index) =>
      `[K${index + 1}] ${article.title} (${article.category})\n${anonymize(article.content)}`
    ).join("\n\n");
  const userContext = [
    `Current topic: ${anonymize(conversation.subject)}`,
    summary?.summary ? `Previous approved summary: ${anonymize(summary.summary)}` : "",
    "APPROVED CAMPUS KNOWLEDGE:",
    knowledgeContext,
    "Recent messages:",
    transcript,
    "Create one Staff-reviewable reply to the latest Student message.",
  ].filter(Boolean).join("\n\n");

  await admin.from("ai_jobs").update({
    status: "generating",
    started_at: new Date().toISOString(),
    attempts: 0,
    error_code: null,
    error_message: null,
  }).eq("id", draft.job_id);

  try {
    const generation = await requestGemini(
      model.model_key,
      geminiKey,
      {
        systemInstruction: { parts: [{ text: prompt.system_prompt }] },
        contents: [{ role: "user", parts: [{ text: userContext }] }],
        generationConfig: {
          temperature: Number(workflow.temperature),
          maxOutputTokens: workflow.max_output_tokens,
          responseFormat: {
            text: {
              mimeType: "APPLICATION_JSON",
              schema: prompt.output_schema,
            },
          },
        },
      },
    );
    const geminiBody = generation.body;
    const candidates = Array.isArray(geminiBody.candidates) ? geminiBody.candidates : [];
    const candidate = asObject(candidates[0]);
    const content = asObject(candidate?.content);
    const parts = Array.isArray(content?.parts) ? content.parts : [];
    const firstPart = asObject(parts[0]);
    const rawText = typeof firstPart?.text === "string" ? firstPart.text : "";
    const generated = asObject(JSON.parse(rawText));
    const draftText = typeof generated?.draft_reply === "string"
      ? generated.draft_reply.trim()
      : "";
    if (!draftText || draftText.length > 2000) throw new Error("Invalid generated draft");
    const confidenceValue = Number(generated?.confidence);
    const confidence = Number.isFinite(confidenceValue)
      ? Math.min(1, Math.max(0, confidenceValue))
      : null;
    const riskFlags = Array.isArray(generated?.risk_flags)
      ? generated.risk_flags.filter((value): value is string => typeof value === "string").slice(0, 8)
      : [];
    if (approvedKnowledge.length === 0 && !riskFlags.includes("no_grounded_source")) {
      riskFlags.push("no_grounded_source");
    }
    if (generated?.requires_escalation === true && !riskFlags.includes("human_escalation")) {
      riskFlags.push("human_escalation");
    }

    const { error: updateError } = await admin.from("ai_reply_drafts").update({
      draft_text: draftText,
      provider: model.provider,
      model_key: model.model_key,
      prompt_version: workflow.prompt_version,
      confidence,
      risk_flags: riskFlags,
      source_document_ids: approvedKnowledge.map((article) => article.id),
      updated_at: new Date().toISOString(),
    }).eq("id", draft.id).eq("status", "pending_review");
    if (updateError) throw updateError;
    await admin.from("ai_jobs").update({
      status: "pending_review",
      attempts: generation.attempts,
      completed_at: new Date().toISOString(),
    }).eq("id", draft.job_id);
    await admin.from("ai_audit_logs").insert({
      actor_id: userId,
      conversation_id: conversation.id,
      draft_id: draft.id,
      event_type: "real_draft_generated",
      event_data: {
        provider: model.provider,
        model: model.model_key,
        prompt_version: workflow.prompt_version,
        attempts: generation.attempts,
      },
    });
    return response({ ok: true, draft_id: draft.id });
  } catch (error) {
    const safeError = error instanceof Error ? error.message.slice(0, 300) : "Generation failed";
    const attempts = error instanceof GeminiRequestError ? error.attempts : 1;
    console.error("ai_generation_failed", { sourceMessageId, attempts, message: safeError });
    await admin.from("ai_jobs").update({
      status: "pending_review",
      attempts,
      error_code: "MODEL_FALLBACK",
      error_message: safeError,
      completed_at: new Date().toISOString(),
    }).eq("id", draft.job_id);
    return response({ fallback: true, reason: "generation_failed" }, 202);
  }
});

