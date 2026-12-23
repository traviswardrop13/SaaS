# Background creation for Studio

An adult submits one original game, book, coloring project or revision. The server verifies creation rights and places the approved request in a short-lived encrypted queue. A separate Node process writes the project, runs the existing compiler and review, and records the result for the same adult. The app can poll without holding a model request open. Opening a saved activity, playing, checking status or receiving an assignment cannot start a build.

This feature ships disabled. The synchronous Studio routes keep working independently. A build with the optional iOS flag uses the job endpoint for original creation only. It never switches back to synchronous creation after a network error. Current iOS polling keeps the job ID in memory and stops on cancellation or app termination. A worker can still finish an accepted build after the phone disconnects. The server retains the result for 30 minutes. Recovery across a cold app restart is outside this client.

## Private staging setup

Use a separate staging store, deployment and provider account. Read [ORIGINALS-API.md](ORIGINALS-API.md) for model pricing, spending limits, Apple verification and clinician plan setup. Both processes need the same code, KV connection, Studio flags, auth and pricing configuration. The worker needs the clinician plan and roster settings for SLP requests. Keep all credentials server-side.

| Setting | Web server | Dedicated Node 24 worker |
| --- | --- | --- |
| `SONA_STUDIO_ENABLED`, `SONA_STUDIO_ORIGINALS` | `1` | `1` |
| `SONA_STUDIO_JOBS` | `1` | `1` |
| `SONA_STUDIO_JOBS_KEY` | New 32-byte secret represented as 64 hex digits | Same value |
| `SONA_STUDIO_JOBS_WORKER` | Unset | `1` |

Generate the dedicated encryption key in a secret store. Keep it separate from signing keys, tokens and provider credentials. Run the consumer from the web checkout on an always-on Node 24 host with development dependencies installed. It uses the same TypeScript loader as the staging operator. No worker HTTP route or cron token is needed. Running the worker can incur charges for valid queued requests.

```sh
node lib/studioJobsWorker.ts --check
node lib/studioJobsWorker.ts --serve
```

The first command only checks local configuration. The second keeps running, checks for work every 2.5 seconds when idle and handles one job at a time. Allow at least 150 seconds for graceful shutdown so a claimed job can settle. More workers may share the same KV queue. Each worker also uses KV operations while idle. The web tier refuses a new enqueue without a recent worker check using the same encryption key, model and pricing configuration. A heartbeat expires after 165 seconds. A request can expire before a busy worker picks it up.

Enable `SONA_STUDIO_JOBS` in the Swift compilation conditions only for an appropriately configured Studio build. This is separate from the server setting and grants no entitlement. The SLP dashboard uses this route only when a verified shelf response advertises `queueOriginals`. Closing Studio stops polling and discards the in-memory job ID. Existing publication and removal actions still use the original routes. The regular app still requires the signed purchase proof. Keep sales and production creation off during review.

## Request contract

POST JSON to `/api/studio/jobs` for a parent. Mint a random version 4 UUID once per approved action. Preserve it while checking the request. The only transmitted fields on subsequent polls are action, jobId and proof. Never put these in a URL.

```json
{
  "action": "create",
  "jobId": "8fab1d3a-34f0-4a9e-a877-e8bcb6d4d489",
  "transaction": "<signed transaction>",
  "original": {"kind":"game","sound":"R","length":4,"idea":"Guide a bubble robot between two drifting clouds."}
}
```

```json
{
  "action": "status",
  "jobId": "8fab1d3a-34f0-4a9e-a877-e8bcb6d4d489",
  "transaction": "<current signed transaction>"
}
```

For a signed-in clinician, POST to `/api/studio/jobs/slp`. Replace transaction with the selected login's current `recipient` and exactly one of `cid` or `inv` in both requests. The clinician plan, add-on, login and available shelf space are rechecked. The result includes a draft signed for the current login. The existing explicit preview and publish step stays in place.

| HTTP | Meaning |
| --- | --- |
| 202 | `ok: true`, matching `jobId`, `state` of `queued` or `running` and `retryAfter` in seconds |
| 200 | `ok: true`, matching `jobId`, `state` of `ready`, `activity`, `source` and `usage`. SLP responses also include `draft`. |
| 400, 413, 415 | Invalid fields, size, or encoding |
| 401, 402, 403 | Sign-in, entitlement or origin failed |
| 404 | Disabled, unknown to this adult, or unavailable login |
| 409 | Job ID reused with changed input, stale login or no sharing space |
| 410 | Request or result expired |
| 422 | Content failed generation or safety checks |
| 429 | Queue, rate or spending limit reached |
| 503 | Configuration, store, worker or generation unavailable. The status of a paid request may be uncertain. |

Both clients use status-only recovery for a lost reply, HTTP 500, 502, 504 or an unmarked 503. An explicit job failure with the matching ID and `state: failed` ends polling. On each channel, status reads have their own IP limit of 120 per minute. Parent creation keeps its existing 20 per minute bucket and SLP creation shares the current 240 per hour dashboard bucket.

If the create response disappears, poll the same ID. Avoid creating a new job automatically. The iOS client waits at least five seconds between polls, stops after repeated lost responses and bounds total polling to about six minutes. Returned activities still pass the original Swift compiler, sound, length, revision scope and owner checks.

## Storage, revocation and costs

- Only synthetic adult ideas belong in staging. No audio, images, child profile, SLP cookie or Apple receipt enters the queue. The parent's current transaction is verified at submission and again for each status read. The worker uses the approved actor for the existing generation rate limit. SLP work rechecks membership, clinician access and the active family login before model use.
- The pending payload includes the approved idea, any prior manuscript, the actor and account binding needed for processing. AES-256-GCM protects it with a random nonce and job-specific context. The encrypted payload expires after 180 seconds and is deleted as the worker claims it. An encrypted success or error lasts 30 minutes. Keys use opaque digests. A deduplication marker with hashes and timing lasts 24 hours. Do not log bodies or enable request tracing on these routes.
- An atomic claim removes the pending entry before model use. Losing the claim reply, crashing during generation or losing the final write never requeues a paid request. A running marker older than 150 seconds returns an uncertain status. The same UUID cannot rerun within the retention window. After 24 hours, the marker can be gone. Never resubmit old IDs. Use durable, non-evicting KV and avoid restoring an old queue snapshot, flushing the store or rotating signing secrets with requests outstanding.
- A model correction and independent review are subject to the existing shared ledger and maximum per-build reservation. A rejected request can still cost money. For an uncertain result check the private ledger before approving another build. Disable new submissions and drain existing work before changing rates or secrets.

## Verification

`node tests/studioJobstest.mjs` runs the actual HTTP routes, writer, compiler, SDK and signing flow using simulated KV, entitlements and provider transport. Node 24 also starts a separate worker process and exercises IPC-isolated delivery. The Swift source includes `bash tests/run-studio-jobs.sh` for opt-in client behavior and `bash tests/check-studio-original-parent.sh` for the default path. These checks make no external requests. Before a rollout, verify Lua execution and retention on staging Redis, actual authentication, live model cost, worker shutdown and recovery on a device.
