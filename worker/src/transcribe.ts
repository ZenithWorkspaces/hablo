export const PRIMARY_TRANSCRIBE_MODEL = "gpt-4o-transcribe"
export const FALLBACK_TRANSCRIBE_MODEL = "whisper-1"

export function parseTranscript(body: unknown): string {
  if (typeof body === "string") return body.trim()
  if (!body || typeof body !== "object") return ""
  const text = (body as { text?: unknown }).text
  return typeof text === "string" ? text.trim() : ""
}

export function transcriptionPrompt(raw: unknown): string {
  const fallback = "español latinoamericano"
  if (typeof raw !== "string") return fallback
  const trimmed = raw.trim().slice(0, 400)
  return trimmed || fallback
}
