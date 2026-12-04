import { chatPrompt, lessonAsidePrompt, lessonFeedbackPrompt, lessonPlanPrompt, storyPrompt } from "./prompts"

const MAX_BODY = 100_000
const BANNED = ["vosotros", "vosotras", " vale ", " guay ", " ordenador ", " coger "]

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    const started = Date.now()
    const url = new URL(request.url)
    try {
      if (request.method === "GET" && url.pathname === "/health") {
        const allowed = await authorized(request, env)
        if (!allowed) return json({ ok: false }, 401)
        return json({
          ok: true,
          llm: Boolean(env.LLM_API_KEY),
          tts: Boolean(env.ELEVENLABS_API_KEY && env.ELEVENLABS_VOICE_ID),
        })
      }
      if (request.method !== "POST") return json({ error: "not_found" }, 404)
      const allowed = await authorized(request, env)
      if (!allowed) return json({ error: "unauthorized" }, 401)
      const raw = await readBody(request)
      if (raw === null) return json({ error: "body_too_large" }, 413)
      let payload: Record<string, unknown>
      try {
        payload = JSON.parse(raw) as Record<string, unknown>
      } catch {
        return json({ error: "invalid_json" }, 400)
      }
      if (url.pathname === "/v1/story") return await story(payload, env)
      if (url.pathname === "/v1/chat") return await chat(payload, env)
      if (url.pathname === "/v1/tts") return await speech(payload, env)
      if (url.pathname === "/v1/lesson/plan") return await lessonPlan(payload, env)
      if (url.pathname === "/v1/lesson/feedback") return await lessonFeedback(payload, env)
      if (url.pathname === "/v1/lesson/aside") return await lessonAside(payload, env)
      return json({ error: "not_found" }, 404)
    } catch (error) {
      console.log(JSON.stringify({
        event: "error",
        path: url.pathname,
        message: error instanceof Error ? error.name : "unknown",
      }))
      return json({ error: "proxy_failed" }, 502)
    } finally {
      console.log(JSON.stringify({
        event: "request",
        path: url.pathname,
        ms: Date.now() - started,
      }))
    }
  },
} satisfies ExportedHandler<Env>

async function story(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const content = await complete(env, storyPrompt(), JSON.stringify({ context: payload.context ?? {} }), 0.7, 1400)
  const parsed = parseJson(content)
  if (!parsed || !validStory(parsed)) return json({ error: "story_rejected" }, 502)
  return json(parsed)
}

async function chat(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const content = await complete(env, chatPrompt(), JSON.stringify({
    context: payload.context ?? {},
    messages: payload.messages ?? [],
    userText: payload.userText ?? "",
  }), 0.4, 500)
  const parsed = parseJson(content)
  if (!parsed || typeof parsed.say !== "string" || banned(parsed.say)) {
    return json({ error: "chat_rejected" }, 502)
  }
  return json({
    say: parsed.say,
    correction: typeof parsed.correction === "string" ? parsed.correction : null,
    practicedPatternIDs: Array.isArray(parsed.practicedPatternIDs) ? parsed.practicedPatternIDs : [],
  })
}

async function lessonPlan(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const content = await complete(env, lessonPlanPrompt(), JSON.stringify({ context: payload.context ?? {} }), 0.4, 1600)
  const parsed = parseJson(content)
  if (!parsed || !validLesson(parsed)) return json({ error: "lesson_rejected" }, 502)
  return json(normalizePlan(parsed))
}

async function lessonFeedback(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const content = await complete(env, lessonFeedbackPrompt(), JSON.stringify({
    context: payload.context ?? {},
    step: payload.step ?? {},
    transcript: payload.transcript ?? "",
    attempt: payload.attempt ?? 0,
  }), 0.3, 500)
  const parsed = parseJson(content)
  if (!parsed || typeof parsed.say !== "string" || banned(parsed.say)) {
    return json({ error: "feedback_rejected" }, 502)
  }
  return json(normalizeTurn(parsed, true))
}

async function lessonAside(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const content = await complete(env, lessonAsidePrompt(), JSON.stringify({
    context: payload.context ?? {},
    step: payload.step ?? {},
    transcript: payload.transcript ?? "",
    kind: payload.kind ?? "free",
  }), 0.3, 400)
  const parsed = parseJson(content)
  if (!parsed || typeof parsed.say !== "string" || banned(parsed.say)) {
    return json({ error: "aside_rejected" }, 502)
  }
  const turn = normalizeTurn(parsed, false)
  turn.advance = false
  turn.quality = 0
  return json(turn)
}

function normalizePlan(value: Record<string, unknown>): Record<string, unknown> {
  const patternID = typeof value.patternID === "string" ? value.patternID : ""
  const steps = (value.steps as Array<Record<string, unknown>>).map((step, index) => ({
    id: typeof step.id === "string" && step.id ? step.id : String(index + 1),
    kind: step.kind,
    say: step.say,
    expect: typeof step.expect === "string" ? step.expect : "",
    patternID: typeof step.patternID === "string" && step.patternID ? step.patternID : patternID,
    meaning: typeof step.meaning === "string" ? step.meaning : "",
    speech: cleanSpeech(step.speech),
  }))
  return {
    id: typeof value.id === "string" ? value.id : "lesson-1",
    title: value.title,
    patternID,
    focusTopic: typeof value.focusTopic === "string" ? value.focusTopic : "",
    steps,
  }
}

function normalizeTurn(value: Record<string, unknown>, keepAdvance: boolean): Record<string, unknown> {
  const quality = typeof value.quality === "number" ? value.quality : 3
  return {
    say: value.say,
    advance: keepAdvance ? Boolean(value.advance) : false,
    quality,
    note: typeof value.note === "string" ? value.note : null,
    meaning: typeof value.meaning === "string" ? value.meaning : "",
    speech: cleanSpeech(value.speech),
  }
}

function cleanSpeech(value: unknown): Array<{ text: string, language: string }> {
  if (!Array.isArray(value)) return []
  const pieces: Array<{ text: string, language: string }> = []
  for (const item of value) {
    if (!item || typeof item !== "object") continue
    const row = item as Record<string, unknown>
    if (typeof row.text !== "string" || !row.text.trim()) continue
    pieces.push({ text: row.text, language: row.language === "es" ? "es" : "en" })
  }
  return pieces
}

function validLesson(value: Record<string, unknown>): boolean {
  if (typeof value.title !== "string" || typeof value.patternID !== "string") return false
  if (!Array.isArray(value.steps) || value.steps.length < 3) return false
  const steps = value.steps as Array<Record<string, unknown>>
  const role = steps.some((step) => step.kind === "roleplay" && typeof step.expect === "string" && step.expect.length > 0)
  const teach = steps.some((step) => step.kind === "teach")
  if (!role || !teach) return false
  if (steps.some((step) => typeof step.say !== "string" || step.say.length === 0)) return false
  return !banned(JSON.stringify(value))
}

async function speech(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const text = typeof payload.text === "string" ? payload.text.trim() : ""
  if (!text || text.length > 2500) return json({ error: "invalid_text" }, 400)
  if (!env.ELEVENLABS_API_KEY || !env.ELEVENLABS_VOICE_ID) return json({ error: "voice_not_configured" }, 503)
  const response = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${env.ELEVENLABS_VOICE_ID}`, {
    method: "POST",
    headers: {
      "xi-api-key": env.ELEVENLABS_API_KEY,
      "Content-Type": "application/json",
      Accept: "audio/mpeg",
    },
    body: JSON.stringify({
      text,
      model_id: env.ELEVENLABS_MODEL_ID || "eleven_multilingual_v2",
      voice_settings: { stability: 0.45, similarity_boost: 0.75 },
    }),
    signal: AbortSignal.timeout(25_000),
  })
  if (!response.ok) return json({ error: "tts_failed" }, 502)
  return new Response(response.body, {
    headers: { "Content-Type": "audio/mpeg", "Cache-Control": "no-store" },
  })
}

async function complete(env: Env, system: string, user: string, temperature: number, maxTokens: number): Promise<string> {
  if (!env.LLM_API_KEY) throw new Error("llm_not_configured")
  const base = (env.LLM_BASE_URL || "https://api.openai.com/v1").replace(/\/$/, "")
  const response = await fetch(`${base}/chat/completions`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${env.LLM_API_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model: env.LLM_MODEL || "gpt-4o-mini",
      temperature,
      max_tokens: maxTokens,
      response_format: { type: "json_object" },
      messages: [
        { role: "system", content: system },
        { role: "user", content: user },
      ],
    }),
    signal: AbortSignal.timeout(25_000),
  })
  if (!response.ok) throw new Error("llm_failed")
  const body = await response.json() as { choices?: Array<{ message?: { content?: string } }> }
  return body.choices?.[0]?.message?.content ?? ""
}

function parseJson(text: string): Record<string, unknown> | null {
  const trimmed = text.trim().replace(/^```json\s*/i, "").replace(/^```\s*/i, "").replace(/```$/, "")
  try {
    const value = JSON.parse(trimmed) as unknown
    return value && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : null
  } catch {
    return null
  }
}

function validStory(value: Record<string, unknown>): boolean {
  if (typeof value.title !== "string" || typeof value.summary !== "string") return false
  if (!Array.isArray(value.segments) || value.segments.length < 3) return false
  const segments = value.segments as Array<Record<string, unknown>>
  const questions = segments.map((segment) => segment.question).filter(Boolean)
  if (questions.length < 2) return false
  const last = segments[segments.length - 1]
  if (!last?.question) return false
  const mid = segments.slice(0, -1).some((segment) => segment.question)
  if (!mid) return false
  for (const question of questions) {
    const item = question as Record<string, unknown>
    if (!Array.isArray(item.choices) || item.choices.length !== 3) return false
    if (typeof item.answerIndex !== "number" || item.answerIndex < 0 || item.answerIndex > 2) return false
  }
  const blob = JSON.stringify(value)
  return !banned(blob)
}

function banned(text: string): boolean {
  const folded = ` ${text.toLowerCase()} `
  return BANNED.some((word) => folded.includes(word))
}

async function authorized(request: Request, env: Env): Promise<boolean> {
  const expected = env.HABLO_ACCESS_TOKEN
  if (!expected) return false
  const header = request.headers.get("Authorization") ?? ""
  const provided = header.startsWith("Bearer ") ? header.slice(7).trim() : ""
  if (!provided) return false
  const encoder = new TextEncoder()
  const [left, right] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(provided)),
    crypto.subtle.digest("SHA-256", encoder.encode(expected)),
  ])
  return crypto.subtle.timingSafeEqual(new Uint8Array(left), new Uint8Array(right))
}

async function readBody(request: Request): Promise<string | null> {
  const length = Number(request.headers.get("Content-Length") ?? "0")
  if (length > MAX_BODY) return null
  const text = await request.text()
  return text.length > MAX_BODY ? null : text
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  })
}
