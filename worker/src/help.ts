const PHRASES: Array<{ kind: string, phrases: string[] }> = [
  { kind: "english", phrases: ["english", "en ingles", "in english"] },
  { kind: "slower", phrases: ["mas despacio", "slower", "slow down", "more slowly"] },
  { kind: "again", phrases: ["repite", "repitelo", "otra vez", "say again", "repeat that", "repeat"] },
  { kind: "meaning", phrases: ["no entiendo", "no comprendo", "que significa", "what does", "what do you mean", "help", "what", "huh"] },
]

export function foldHelp(text: string): string {
  return text
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9ñ\s]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
}

export function detectHelp(raw: unknown): string | null {
  const text = foldHelp(typeof raw === "string" ? raw : "")
  if (!text) return null
  const tokens = text.split(" ")
  for (const group of PHRASES) {
    for (const phrase of group.phrases) {
      if (text === phrase || text.includes(phrase)) return group.kind
      const words = phrase.split(" ")
      if (words.length === 1) {
        const word = words[0]
        if (word.length <= 4) {
          if (tokens.includes(word)) return group.kind
        } else if (tokens.some((token) => editDistance(token, word) <= 1)) {
          return group.kind
        }
      } else if (fuzzyPhrase(tokens, words)) {
        return group.kind
      }
    }
  }
  return null
}

function fuzzyPhrase(heard: string[], target: string[]): boolean {
  let start = 0
  for (const word of target) {
    const limit = word.length >= 6 ? 1 : 0
    const index = heard.slice(start).findIndex((token) => token === word || editDistance(token, word) <= limit)
    if (index < 0) return false
    start += index + 1
  }
  return true
}

export interface HelpRequest {
  kind: string
  step: number
  lastSay: string
  chunk: number
}

export function parseHelp(value: unknown): HelpRequest | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null
  const row = value as Record<string, unknown>
  const kind = typeof row.kind === "string" ? row.kind : ""
  if (!kind) return null
  const step = typeof row.step === "number" && Number.isFinite(row.step) ? Math.min(4, Math.max(1, Math.round(row.step))) : 1
  const lastSay = typeof row.lastSay === "string" ? row.lastSay : ""
  const chunk = typeof row.chunk === "number" && Number.isFinite(row.chunk) ? Math.max(0, Math.round(row.chunk)) : 0
  return { kind, step, lastSay, chunk }
}

export function stepForKind(kind: string, inferred: number): number {
  if (kind === "english") return Math.max(inferred, 3)
  if (kind === "slower" || kind === "again") return 1
  return Math.min(4, Math.max(1, inferred))
}

export function inferHelpStep(messages: unknown, detected: string): number {
  const rows = Array.isArray(messages) ? messages as Array<Record<string, unknown>> : []
  let streak = 1
  for (let index = rows.length - 1; index >= 0; index--) {
    const row = rows[index]
    if (!row || row.role !== "user") continue
    const text = typeof row.text === "string" ? row.text : ""
    if (detectHelp(text) || text.trim() === "…") streak += 1
    else break
  }
  return Math.min(4, streak)
}

export function lastTutorLine(messages: unknown): string {
  const rows = Array.isArray(messages) ? messages as Array<Record<string, unknown>> : []
  for (let index = rows.length - 1; index >= 0; index--) {
    const row = rows[index]
    if (row && row.role === "tutor" && typeof row.text === "string") return row.text
  }
  return ""
}

function editDistance(left: string, right: string): number {
  const a = [...left]
  const b = [...right]
  const previous = Array.from({ length: b.length + 1 }, (_, index) => index)
  for (let i = 1; i <= a.length; i++) {
    let last = i - 1
    previous[0] = i
    for (let j = 1; j <= b.length; j++) {
      const saved = previous[j]
      const cost = a[i - 1] === b[j - 1] ? 0 : 1
      previous[j] = Math.min(previous[j] + 1, previous[j - 1] + 1, last + cost)
      last = saved
    }
  }
  return previous[b.length]
}
