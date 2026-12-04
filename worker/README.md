# Hablo proxy

A small Cloudflare Worker. The iPhone app never sees the ElevenLabs key or the model key. It sends the learner's focus, level, and recent text to this worker.

Offline mode in the app does not need this worker. Deploy it when you want generated stories, the live tutor, and an ElevenLabs voice.

## What it calls

| Route | Purpose |
| --- | --- |
| `GET /health` | Checks the access token. Reports whether the model key and ElevenLabs voice are set. |
| `POST /v1/story` | Asks the model for a short story with tap questions. |
| `POST /v1/chat` | One tutor reply, with an optional gentle correction. |
| `POST /v1/tts` | ElevenLabs speech for a Spanish line. Returns `audio/mpeg`. |

Every route requires `Authorization: Bearer <HABLO_ACCESS_TOKEN>`.

The tutor is instructed to use neutral Latin American Spanish, ustedes, and no regional slang. Drive mode on the phone is a turn loop: on-device recognition, this chat route, then this speech route. That works over car Bluetooth. A full-duplex ElevenLabs agent socket is not part of this pilot.

## Secrets

Set these with Wrangler. Do not put them in `wrangler.jsonc` or in the app.

| Secret | What it is |
| --- | --- |
| `LLM_API_KEY` | Key for an OpenAI-compatible chat API. |
| `ELEVENLABS_API_KEY` | ElevenLabs API key. |
| `HABLO_ACCESS_TOKEN` | A long random string the phone sends. This is not an upstream API key. |

Generate a token:

```bash
openssl rand -base64 32
```

## Non-secret settings

`wrangler.jsonc` holds:

- `LLM_BASE_URL` — default `https://api.openai.com/v1`. Change it if you use another OpenAI-compatible host.
- `LLM_MODEL` — default `gpt-4o-mini`.
- `ELEVENLABS_MODEL_ID` — default `eleven_multilingual_v2`.
- `ELEVENLABS_VOICE_ID` — empty until you choose a Spanish voice.

List voices, then put an id in `ELEVENLABS_VOICE_ID` and deploy again:

```bash
curl -s https://api.elevenlabs.io/v1/voices -H "xi-api-key: $ELEVENLABS_API_KEY"
```

Pick a voice that sounds natural in Spanish. The multilingual model speaks Spanish even when the voice was not recorded only in Spanish. If the voice id is empty, `/v1/tts` returns 503 and the app uses the Spanish voice already on the iPhone.

## Deploy

From this directory, with a Cloudflare account that can deploy Workers:

```bash
npm install
npx wrangler login
npx wrangler secret put LLM_API_KEY
npx wrangler secret put ELEVENLABS_API_KEY
npx wrangler secret put HABLO_ACCESS_TOKEN
npx wrangler deploy
```

Wrangler prints the worker URL. In the app, open Settings, paste that URL and the access token, and tap Save and check. You should see Connected.

Local dry run, without deploying:

```bash
npm install
npx wrangler types
npm run check
```

`npx wrangler types` rewrites `worker-configuration.d.ts` from `wrangler.jsonc`, including the secret names. Commit that file when the config changes. Do not hand-write the `Env` interface.

Redeploy after any voice or model change.
