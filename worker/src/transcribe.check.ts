import assert from "node:assert/strict"
import { FALLBACK_TRANSCRIBE_MODEL, PRIMARY_TRANSCRIBE_MODEL, parseTranscript, transcriptionPrompt } from "./transcribe.ts"

assert.equal(PRIMARY_TRANSCRIBE_MODEL, "gpt-4o-transcribe")
assert.equal(FALLBACK_TRANSCRIBE_MODEL, "whisper-1")
assert.equal(parseTranscript({ text: " tuve " }), "tuve")
assert.equal(parseTranscript("está"), "está")
assert.equal(parseTranscript({}), "")
assert.equal(transcriptionPrompt("tuve, tengo"), "tuve, tengo")
assert.equal(transcriptionPrompt(""), "español latinoamericano")
assert.equal(transcriptionPrompt(null), "español latinoamericano")
console.log("transcribe checks ok")
