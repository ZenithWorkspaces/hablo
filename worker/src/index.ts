import { LEVEL_ORDER, canonicalLevel, chatPrompt, lessonAsidePrompt, lessonFeedbackPrompt, lessonPlanPrompt, placementPrompt, storyPrompt } from "./prompts"
import { detectHelp, inferHelpStep, lastTutorLine, parseHelp, stepForKind } from "./help"
import { FALLBACK_TRANSCRIBE_MODEL, PRIMARY_TRANSCRIBE_MODEL, parseTranscript, transcriptionPrompt } from "./transcribe"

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
      const raw = await readBody(request, url.pathname === "/v1/transcribe" ? 2_000_000 : MAX_BODY)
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
      if (url.pathname === "/v1/placement") return await placement(payload, env)
      if (url.pathname === "/v1/transcribe") return await transcribe(payload, env)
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
  const level = levelOf(payload)
  const content = await complete(env, storyPrompt(level), JSON.stringify({ context: payload.context ?? {} }), 0.7, 1400)
  const parsed = parseJson(content)
  if (!parsed || !validStory(parsed) || !storyFitsLevel(parsed, level)) return json({ error: "story_rejected" }, 502)
  return json(parsed)
}

async function chat(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const userText = typeof payload.userText === "string" ? payload.userText : ""
  const messages = payload.messages ?? []
  const explicit = parseHelp(payload.help)
  const detected = detectHelp(userText)
  const help = explicit ?? (detected
    ? {
      kind: detected,
      step: stepForKind(detected, inferHelpStep(messages, detected)),
      lastSay: lastTutorLine(messages),
      chunk: 0,
    }
    : null)
  const content = await complete(env, chatPrompt(levelOf(payload)), JSON.stringify({
    context: payload.context ?? {},
    messages,
    userText,
    help,
  }), 0.4, 500)
  const parsed = parseJson(content)
  if (!parsed || typeof parsed.say !== "string" || banned(parsed.say)) {
    return json({ error: "chat_rejected" }, 502)
  }
  const pace = parsed.pace === "slow" || help?.step === 1 ? "slow" : null
  return json({
    say: parsed.say,
    correction: typeof parsed.correction === "string" ? parsed.correction : null,
    practicedPatternIDs: Array.isArray(parsed.practicedPatternIDs) ? parsed.practicedPatternIDs : [],
    pace,
  })
}

async function placement(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const content = await complete(env, placementPrompt(), JSON.stringify({ context: payload.context ?? {} }), 0.4, 2200)
  const parsed = parseJson(content)
  if (!parsed) return json({ error: "placement_rejected" }, 502)
  const body = normalizePlacement(parsed)
  if (!validPlacement(body)) return json({ error: "placement_rejected" }, 502)
  return json(body)
}

async function lessonPlan(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const content = await complete(env, lessonPlanPrompt(levelOf(payload)), JSON.stringify({ context: payload.context ?? {} }), 0.55, 3200)
  const parsed = parseJson(content)
  if (!parsed) return json({ error: "lesson_rejected" }, 502)
  const plan = dedupeLesson(normalizePlan(parsed))
  if (!validLesson(plan)) return json({ error: "lesson_rejected" }, 502)
  return json(plan)
}

async function transcribe(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const audio = typeof payload.audio === "string" ? payload.audio : ""
  if (!audio || audio.length < 100) return json({ error: "invalid_audio" }, 400)
  let bytes: Uint8Array
  try {
    const binary = atob(audio)
    bytes = new Uint8Array(binary.length)
    for (let index = 0; index < binary.length; index++) bytes[index] = binary.charCodeAt(index)
  } catch {
    return json({ error: "invalid_audio" }, 400)
  }
  const prompt = transcriptionPrompt(payload.prompt)
  const primary = await transcribeFile(env, bytes, PRIMARY_TRANSCRIBE_MODEL, prompt)
  const text = primary || await transcribeFile(env, bytes, FALLBACK_TRANSCRIBE_MODEL, prompt)
  if (!text) return json({ error: "transcript_failed" }, 502)
  return json({ text })
}

async function transcribeFile(env: Env, bytes: Uint8Array, model: string, prompt: string): Promise<string> {
  if (!env.LLM_API_KEY) return ""
  const base = (env.LLM_BASE_URL || "https://api.openai.com/v1").replace(/\/$/, "")
  const form = new FormData()
  form.set("file", new Blob([bytes], { type: "audio/wav" }), "answer.wav")
  form.set("model", model)
  form.set("language", "es")
  form.set("prompt", prompt)
  form.set("response_format", "json")
  const response = await fetch(`${base}/audio/transcriptions`, {
    method: "POST",
    headers: { Authorization: `Bearer ${env.LLM_API_KEY}` },
    body: form,
    signal: AbortSignal.timeout(20_000),
  })
  if (!response.ok) return ""
  const raw = await response.text()
  try {
    return parseTranscript(JSON.parse(raw))
  } catch {
    return parseTranscript(raw)
  }
}

async function lessonFeedback(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const content = await complete(env, lessonFeedbackPrompt(levelOf(payload)), JSON.stringify({
    context: payload.context ?? {},
    step: payload.step ?? {},
    transcript: payload.transcript ?? "",
    alternatives: Array.isArray(payload.alternatives) ? payload.alternatives : [],
    attempt: payload.attempt ?? 0,
  }), 0.3, 500)
  const parsed = parseJson(content)
  if (!parsed || typeof parsed.say !== "string" || banned(parsed.say)) {
    return json({ error: "feedback_rejected" }, 502)
  }
  return json(normalizeTurn(parsed, true))
}

async function lessonAside(payload: Record<string, unknown>, env: Env): Promise<Response> {
  const content = await complete(env, lessonAsidePrompt(levelOf(payload)), JSON.stringify({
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

function normalizePlacement(value: Record<string, unknown>): Record<string, unknown> {
  const rawItems = Array.isArray(value.items) ? value.items : []
  const items = rawItems.map((item, index) => {
    const row = item && typeof item === "object" && !Array.isArray(item) ? item as Record<string, unknown> : {}
    return {
      id: typeof row.id === "string" && row.id.trim() ? row.id.trim() : String(index + 1),
      level: canonicalLevel(row.level),
      kind: typeof row.kind === "string" ? row.kind.trim() : "",
      prompt: typeof row.prompt === "string" ? row.prompt.trim() : "",
      stimulus: typeof row.stimulus === "string" ? row.stimulus.trim() : "",
      choices: Array.isArray(row.choices) ? row.choices.filter((choice): choice is string => typeof choice === "string").map((choice) => choice.trim()) : [],
      answerIndex: typeof row.answerIndex === "number" ? row.answerIndex : -1,
      known: Array.isArray(row.known)
        ? row.known.filter((word): word is string => typeof word === "string" && word.trim().length > 0).map((word) => word.trim())
        : [],
    }
  })
  return { items }
}

function validPlacement(value: Record<string, unknown>): boolean {
  const items = Array.isArray(value.items) ? value.items as Array<Record<string, unknown>> : []
  if (items.length < 10 || items.length > 15) return false
  let last = -1
  const ranks = new Set<number>()
  for (const item of items) {
    const level = typeof item.level === "string" ? item.level : ""
    const rank = LEVEL_ORDER.indexOf(level as typeof LEVEL_ORDER[number])
    if (rank < 0 || rank < last) return false
    last = rank
    ranks.add(rank)
    const kind = item.kind
    if (kind !== "comprehension" && kind !== "translate" && kind !== "fill" && kind !== "listen") return false
    if (typeof item.prompt !== "string" || !item.prompt.trim()) return false
    if (typeof item.stimulus !== "string" || !item.stimulus.trim()) return false
    if (!Array.isArray(item.choices) || item.choices.length !== 3) return false
    const choiceKeys = new Set<string>()
    for (const choice of item.choices) {
      if (typeof choice !== "string" || !choice.trim()) return false
      const key = fold(choice)
      if (!key || choiceKeys.has(key)) return false
      choiceKeys.add(key)
    }
    if (typeof item.answerIndex !== "number" || item.answerIndex < 0 || item.answerIndex > 2) return false
  }
  if (items[0]?.level !== "absolute-beginner") return false
  if (ranks.size < 4) return false
  return !banned(JSON.stringify(value))
}

function normalizePlan(value: Record<string, unknown>): Record<string, unknown> {
  const patternID = typeof value.patternID === "string" ? value.patternID : ""
  const steps = (value.steps as Array<Record<string, unknown>>).map((step, index) => ({
    id: typeof step.id === "string" && step.id ? step.id : String(index + 1),
    kind: step.kind,
    say: step.say,
    expect: typeof step.expect === "string" ? step.expect : "",
    patternID: typeof step.patternID === "string" && step.patternID ? step.patternID : patternID,
    phrase: typeof step.phrase === "string" ? step.phrase : "",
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

const DRILL_KINDS = new Set(["repeat", "drill", "translate", "check", "question"])
const FUNCTION_WORDS = new Set([
  "el", "la", "los", "las", "un", "una", "unos", "unas", "de", "del", "al", "y", "o", "u", "que",
  "en", "con", "por", "para", "es", "son", "esta", "estan", "estoy", "estas", "estamos",
  "yo", "tu", "ella", "usted", "nosotros", "nosotras", "ustedes", "me", "te", "se", "lo", "le",
  "les", "nos", "mi", "mis", "su", "sus", "no", "si", "muy", "mas", "pero", "como", "cuando",
  "donde", "hay", "hoy", "bien", "aqui", "tambien", "porque", "este", "eso", "esa", "ese",
])

function levelOf(payload: Record<string, unknown>): string {
  const context = payload.context
  if (!context || typeof context !== "object" || Array.isArray(context)) return canonicalLevel("")
  return canonicalLevel((context as Record<string, unknown>).level)
}

function drillKey(step: Record<string, unknown>): string {
  const phrase = typeof step.phrase === "string" ? step.phrase.trim() : ""
  const expect = typeof step.expect === "string" ? step.expect.trim() : ""
  return fold(phrase || expect)
}

function contentWords(key: string): string[] {
  return key.split(" ").filter((word) => word.length >= 6 && !FUNCTION_WORDS.has(word))
}

function dedupeLesson(plan: Record<string, unknown>): Record<string, unknown> {
  const steps = Array.isArray(plan.steps) ? plan.steps as Array<Record<string, unknown>> : []
  const seen = new Set<string>()
  const reviewed = new Set<string>()
  const wordCounts = new Map<string, number>()
  const kept: Array<Record<string, unknown>> = []
  for (const step of steps) {
    const kind = typeof step.kind === "string" ? step.kind : ""
    const key = drillKey(step)
    if (kind === "review") {
      if (key && reviewed.has(key)) continue
      if (key) reviewed.add(key)
      kept.push(step)
      continue
    }
    if (kind === "roleplay" || !DRILL_KINDS.has(kind)) {
      kept.push(step)
      continue
    }
    if (key && seen.has(key)) continue
    const words = contentWords(key)
    if (words.some((word) => (wordCounts.get(word) ?? 0) >= 1)) continue
    if (key) seen.add(key)
    for (const word of words) wordCounts.set(word, (wordCounts.get(word) ?? 0) + 1)
    kept.push(step)
  }
  return { ...plan, steps: kept }
}

function validLesson(value: Record<string, unknown>): boolean {
  if (typeof value.title !== "string" || typeof value.patternID !== "string") return false
  if (!Array.isArray(value.steps) || value.steps.length < 8) return false
  const steps = value.steps as Array<Record<string, unknown>>
  if (steps[0]?.kind !== "teach") return false
  const role = steps.some((step) => step.kind === "roleplay" && typeof step.expect === "string" && step.expect.length > 0)
  const practice = steps.some((step) => step.kind === "repeat" || step.kind === "drill")
  const check = steps.some((step) => step.kind === "check" || step.kind === "question")
  if (!role || !practice || !check) return false
  if (steps.some((step) => typeof step.say !== "string" || step.say.length === 0)) return false
  const drilled = steps.filter((step) => DRILL_KINDS.has(String(step.kind)))
  const keys = new Set<string>()
  for (const step of drilled) {
    const key = drillKey(step)
    if (!key) continue
    if (keys.has(key)) return false
    keys.add(key)
  }
  if (keys.size < 4) return false
  return !banned(JSON.stringify(value))
}

function fold(text: string): string {
  return text
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9ñ\s]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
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
      voice_settings: { stability: 0.45, similarity_boost: 0.75, speed: clampSpeed(payload.speed) },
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

function clampSpeed(value: unknown): number {
  const speed = typeof value === "number" ? value : 1
  if (!Number.isFinite(speed)) return 1
  return Math.min(1.2, Math.max(0.7, speed))
}

function wordCount(text: string): number {
  return text.trim().split(/\s+/).filter(Boolean).length
}

function sentenceTooLong(text: string, maxWords: number): boolean {
  return text.split(/[.!?]+/).some((part) => wordCount(part) > maxWords)
}

function storyFitsLevel(value: Record<string, unknown>, level: string): boolean {
  const segments = value.segments as Array<Record<string, unknown>>
  const texts = segments.map((segment) => typeof segment.text === "string" ? segment.text : "")
  const words = texts.reduce((sum, text) => sum + wordCount(text), 0)
  const band = canonicalLevel(level)
  if (band === "absolute-beginner") {
    if (words > 110) return false
    return !texts.some((text) => sentenceTooLong(text, 9))
  }
  if (band === "beginner") {
    if (words > 160) return false
    return !texts.some((text) => sentenceTooLong(text, 14))
  }
  if (band === "upper-beginner") return words <= 210
  if (band === "intermediate") return words <= 240
  if (band === "upper-intermediate") return words <= 280
  return words <= 320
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

async function readBody(request: Request, max = MAX_BODY): Promise<string | null> {
  const length = Number(request.headers.get("Content-Length") ?? "0")
  if (length > max) return null
  const text = await request.text()
  return text.length > max ? null : text
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  })
}
