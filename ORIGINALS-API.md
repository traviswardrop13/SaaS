# Original Studio activities

An adult can ask Sona to write a new game or branching picture book. This path has real model costs when enabled. It ships off. A failed request returns an error and leaves the current draft intact. An adult can choose a different Studio mode separately.

## Try one project privately

Use the local staging operator to exercise the same server writer without creating a family, purchase or clinician account. It cannot send an assignment or unlock a subscription. Use Node 24 with development dependencies installed. Keep generated files out of public folders and source control. Use fictional information only.

A brief JSON file looks like this.

```json
{"kind":"game","sound":"R","length":4,"idea":"Let a cloud courier catch a runaway letter by changing wind direction. Give the pilot a hand-drawn scarf."}
```

Check the format offline with `node scripts/studio-author.mjs /tmp/idea.json`. This sends nothing. For a revision, leave the kind, sound and length unchanged, add the previous project's `manuscript` object under `previous`, and describe the change in `idea`.

For a one-scene revision, also set `pageIndex` to a zero-based index into `previous.pages`. A book stores its main path first, followed by the alternate path after page two. For a four-page book, index 5 selects page four of the second path. Ordinary revisions omit the index. The writer receives the original text of each page, the choice labels, the selected program and its word. It returns only `text` and `script`. Linked game turns are expanded before the replacement. All other scenes, the title and both choices stay locked. A changed activity must compile and pass the independent model review as a whole. The full prior manuscript is still validated and transmitted to Sona. Use only fictional details.

To check a Mac, browser or iPhone export locally, use `node scripts/studio-author.mjs --check-project project.json`. This sends no request, reads no account and writes no results. The clinician preview offers **Test all rounds** and **Check both story paths**. Analysis is bounded to 64 states and 160 input transitions per round with a shared time budget. Truncated searches are inconclusive. Similar rule graphs, reused art, overlapping controls, inactive controls and potential traps are clues for the adult reviewer. Structural checks never approve or publish a draft.

For an approved paid test only, point an isolated local environment at staging KV and provider credentials using the configuration below. Set `SONA_STUDIO_OPERATOR=staging`. Check the model rates and the amount you are willing to reserve. The amount in `--live-usd` must exactly match `SONA_STUDIO_ORIGINAL_MAX_USD`. An example for a separately approved 50-cent hold is `node scripts/studio-author.mjs /tmp/idea.json --live-usd 0.50 --out /tmp/first-project.json`. This command can cost money even if it returns no project. It will only write to a new filename. It refuses deployed or production environments. Keep the staging store and key isolated from production.

Open a successful project in the Mac workshop or the offline browser preview. The export includes the sound, length, kind and manuscript. It drops the idea and internal usage data. The terminal prints metered token counts and the estimated USD cost. The cost report shows total usage including failed attempts. Compare it to the provider dashboard before setting any customer limits. A safety rejection ends the request. If the compiler identifies a problem such as invalid drawings or an unreachable finish, the single budgeted rewrite receives a fixed diagnosis and the page number. Failed code is never spliced into instructions.

## Server configuration

Complete the account and sharing setup in [STUDIO.md](STUDIO.md). Keep every secret and price setting on the server. Start with a dedicated staging account, isolated KV and synthetic stories. Verify the writer in staging before enabling production creation.

| Setting | Required value |
| --- | --- |
| `SONA_STUDIO_ENABLED` | `1` for the existing Studio routes |
| `SONA_STUDIO_ORIGINALS` | `1` to enable metered creation and revision |
| `SONA_STUDIO_APPLE_ROOTS`, `SONA_STUDIO_APPLE_ISSUER_ID`, `SONA_STUDIO_APPLE_KEY_ID`, `SONA_STUDIO_APPLE_PRIVATE_KEY` | Apple root certificates and App Store Server API In-App Purchase credentials for parent cloud requests. See [STUDIO.md](STUDIO.md#configuration-for-a-separate-test-environment). |
| `SLP_AUTH_SECRET` | Existing private deployment secret for signing and pseudonymous throttling |
| `KV_REST_API_URL`, `KV_REST_API_TOKEN` | Existing KV or equivalent Upstash configuration with atomic Redis EVAL and hashes |
| `ANTHROPIC_API_KEY` | Server credential with a provider-side budget |
| `SONA_STUDIO_MODEL` | Pinned model ID supporting [structured outputs](https://platform.claude.com/docs/en/build-with-claude/structured-outputs) and standard service |
| `SONA_STUDIO_INPUT_USD_PER_MTOK` | USD per million uncached input tokens for this model |
| `SONA_STUDIO_OUTPUT_USD_PER_MTOK` | USD per million output tokens for this model |
| `SONA_STUDIO_ORIGINAL_LONG_OUTPUT` | Optional. Omit or set to 0 for standard limits. Set to 1 only in an environment approved for longer complete drafts. |
| `SONA_STUDIO_ORIGINAL_MAX_USD` | Maximum estimated model cost reserved per create or revision, including review and any repair |
| `SONA_STUDIO_ORIGINAL_DAILY_USD` | Total Originals allocation across both creator roles per UTC start date, at least the per-build maximum |
| `SONA_STUDIO_HOURLY`, `SONA_STUDIO_DAILY` | Optional positive integer attempt limits shared with existing Studio creation, default 12 per actor per hour and 250 total per 24 hours |

Use positive decimal USD numbers with at most six fractional digits. Maximums are 1,000 for either model rate, 100 per build and 100,000 per day. Blank, zero or malformed prices disable creation. Pin the rates and model together, verify the [current provider prices](https://platform.claude.com/docs/en/about-claude/pricing) for your account and set an independent provider-side limit. The server uses your configured rates for estimates. A rate change, tax or unrelated API usage can change the actual invoice. Production Guided sessions use catalog content and incur no provider charge.

### Cloud writer availability

The iPhone checks `GET /api/studio` for hosted creation. Success returns `{"ok":true,"entitlement":"full"}`. This public readiness check authorizes no spending and never advertises a separate product. The server requires Apple configuration, paid mode and a configured Originals writer. It prices two fictional six-turn requests, a game and a branching book, using the current prompt, schema, token limits and full review allowance. Both estimates must fit the per-build cap. The UTC ledger must have room for the entire reservation and the shared attempt counter must have capacity. With jobs enabled, a matching worker must have checked in recently and the queue must have space.

These checks spend no model tokens and make no balance reservation. A concurrent request can consume capacity after the check. A large revision or repair may require more headroom. The readiness check cannot confirm the provider's live availability, invoice rate or account balance. Check the model and estimates in isolated staging and set an independent provider budget before enabling hosted creation.

To pause new Originals, unset `SONA_STUDIO_ORIGINALS`. Keep base Studio and sharing enabled so families can open their shelves. The family Premium paywall, restore and local creation are independent of writer availability. The former parent sales switch is ignored.

## Budget accounting

Before any paid request the service validates the brief, checks its estimated worst case for one attempt and review, charges the shared attempt counters, then atomically holds the full per-build allowance in Redis. Requests running concurrently all see that hold. A later refusal or unavailable daily balance may still consume an attempt. A 99-second model deadline sits inside each route's 120-second execution limit.

- Each request budgets one input token per UTF-8 byte of task and schema plus 4,096 tokens of headroom. Preflight reserves capacity to review a 32 KiB manuscript. An extra check runs on the actual review request.
- Four-turn and six-turn authoring calls allow 4,608 and 6,144 output tokens respectively by default. Long output raises these to 9,216 and 12,288, and allows up to 78 seconds for writing within the same deadline. The worst-case estimate uses those larger limits before reserving a request. A one-scene rewrite always allows 3,072 tokens. A single fresh attempt may follow a compiler failure or unchanged revision if time and funds remain. Refusals and failed safety checks stop immediately. The SDK has no automatic retries.
- A separate review call allows 1,536 output tokens. A planning estimate with generous headroom for two standard six-turn attempts and review is `(160000 × input_rate + 13824 × output_rate) / 1000000` USD. With long output, substitute 26,112 for 13,824 in that estimate. Recalculate from your own prices and staging measurements. Reducing the per-build ceiling can make longer revisions or repairs unavailable.
- Successful responses include integer `inputTokens`, `outputTokens` and `estimatedMicros` for all calls in that build. One million micros is one USD. Rejected drafts can still incur costs. A timeout, unknown usage or failed reconciliation keeps the allocation reserved. Never replay an ambiguous request automatically.
- Inspect the Redis hash `studio:original:YYYY-MM-DD` using a read-only operator connection. It expires after seven days. `estimatedMicros` covers known model usage and `allocatedMicros` also counts outstanding and uncertain reservations. Other counters are `inputTokens`, `outputTokens`, `calls`, `builds`, `completed` and `uncertain`. Each pending field uses a random UUID. Keep the store durable and shared across workers and avoid evicting ledger keys.

## Owner expense report

Run this command from the web repository on a trusted operator machine with Node 20 or later. The synthetic example uses a fixed week of invented values. It reads no environment settings and makes no network requests.

```sh
node scripts/studio-costs.mjs --demo --monthly 500
```

For the real report, provide `KV_REST_API_URL` and `KV_REST_API_READ_ONLY_TOKEN` in the operator environment. Alternatively use `UPSTASH_REDIS_REST_URL` and `UPSTASH_REDIS_REST_READ_ONLY_TOKEN`. Each URL accepts its existing matching `_TOKEN` when the read-only variable is absent. Prefer a dedicated read-only token and leave server credentials out of shell arguments, source control and client bundles. Use the deployment's current `SONA_STUDIO_ORIGINAL_DAILY_USD` and `SONA_STUDIO_ORIGINAL_MAX_USD` to calculate headroom. No model key, payment credentials or customer identifiers are required.

```sh
node scripts/studio-costs.mjs
node scripts/studio-costs.mjs --monthly 500
```

The CLI issues a single HTTPS [KV pipeline](https://upstash.com/docs/redis/features/restapi#pipelining) with seven read-only `HMGET` commands. It selects only eight aggregate fields for today and the preceding six dates in UTC. It skips individual reservation IDs and customer records. Access depends on the operator's environment. There is no public report route.

- **Builds** counts reservations, including revisions. **Approved** counts drafts that passed review. **Calls** counts recorded model attempts from settled builds. Live calls can take time to appear.
- **Known USD** includes all recorded charges at the configured model rates, including unsuccessful drafts. **Held USD** is allocated minus known cost. It combines outstanding holds, failed settlements and unused portions of uncertain reservations. **Uncertain** counts settled builds with incomplete usage. Compare unresolved spending with the provider invoice.
- **Daily headroom** deducts the entire current allocation, including holds, from the configured daily limit. Full holds indicate how many simultaneous reservations fit in that amount. Count limits and entitlements still apply.
- **Monthly scenario** accepts an optional count of 1 to 1,000,000,000 approved builds. It multiplies that count by seven days of known estimates divided by total approvals. This includes failed attempts in the cost and excludes outstanding holds. Costs are rounded once to the nearest microdollar. With zero approvals the report shows the average and scenario as unavailable.
- **No ledger** indicates no recorded fields for that date. The report counts those dates as zero and assumes the configured store is the correct, intact deployment. Unknown, partial or inconsistent counters cause a nonzero exit with no partial report. The first hold before a settlement is counted as reserved with zero known cost.

### Offline calculator

Use `--html` to write one self-contained HTML report to standard output. The demo is safe to try without credentials.

```sh
node scripts/studio-costs.mjs --demo --html > Sona-Creator-Costs.html
```

Open the resulting file in a browser. It embeds the Sona typefaces, logo, calculator and ledger. All edits stay in the window. Reset restores the example assumptions. The file makes no network requests and saves no settings.

- The **monthly projection** starts at 100 parents with eight new builds and two revisions each. The editable $20 monthly figure is a historical example. Use estimated monthly revenue per Premium family for a current projection. Gross sales exclude Apple fees, taxes, refunds and other expenses.
- Default usage assumes 12,000 input tokens and 4,500 output tokens per generation, including writing, review and retries. The editable example uses $2 and $10 per million tokens respectively. These are planning assumptions. Check the rates on your account before making a budget.
- At those assumptions, one generation costs $0.069 and 1,000 generations cost $69. A saved activity adds no model cost when played again.
- The **seven-day ledger** remains separate. The comparison applies the weighted cost per approved build, including failed attempts, to the planned volume. Changing token rates or the parent price leaves recorded amounts unchanged. With `--demo` every ledger amount is synthetic.

To export your private snapshot, supply the operator environment above and omit `--demo`. Export outside the repository to a private directory. The output contains financial aggregates, so keep it out of public assets and version control. Regenerate the file for a fresh seven-day view. An optional `--monthly` argument adds a fixed comparison using the ledger rate.

```sh
(umask 077 && node scripts/studio-costs.mjs --html --monthly 500 > "$HOME/Sona-Creator-Costs-private.html")
```

Run `node tests/studioCoststest.mjs` with the repository’s Playwright Chromium setup. It exercises the CLI, a simulated KV transport, secret redaction, malformed input, offline controls and narrow through wide browser layouts. Tests never contact a live KV store or model.

## API

Send JSON in a POST body, never in a URL. For each parent request to `/api/studio`, the server verifies the signed StoreKit transaction and asks Apple for current signed evidence. Subscriptions require an active matching transaction in the Sona Premium group. Lifetime purchases require a matching non-consumable from Get Transaction Info. Both checks reject refunds, revocations, upgrades and mismatched transaction or product identifiers. Only an Apple transaction can authorize this route. A local grant or a successful readiness check alone cannot authorize a provider request.

```json
{
  "transaction": "<signed StoreKit transaction>",
  "original": {
    "kind": "game",
    "sound": "R",
    "length": 4,
    "idea": "Design a bee garden. Tap a flower to collect pollen and drag the bee back to the hive."
  }
}
```

The clinician route `/api/slp/studio` requires the signed-in dashboard, an active family login on that account, and existing clinician Studio access. Check `canCreateOriginal` on the list response. It reports configuration and account capability, with available budget checked on create. Send exactly one of `cid` or `inv` along with the current `recipient` token.

```json
{
  "action": "create",
  "cid": "<roster reference>",
  "recipient": "<login binding>",
  "original": {
    "kind": "book",
    "sound": "R",
    "length": 6,
    "idea": "A tiny baker is missing a star. Let us choose between climbing a tree and following a firefly."
  }
}
```

Use a supported sound, length 4 or 6, and a trimmed 4–600 character creative idea. For a revision include `original.previous` with exactly `title`, `pages`, `left` and `right`. Each page has `text` and `script`. A game has one page per turn and empty choice labels. A book has two distinct choices, a main path, then all alternate pages after the shared first two. The server validates the prior manuscript against the current format, sound words and length. Send the requested change in `idea`. The request limit is 64 KiB.

Success returns `{ok:true,source:"ai",activity,usage}`. A clinician also receives `draft`, a signed 30-minute preview bound to that login. Publish by sending the same login references, `action:"publish"` and the unchanged signed `draft`. A published shelf holds up to eight activities. Existing family login proof grants playback without a creator subscription. Publishing, listing, playing and removing activities make zero model calls.

| HTTP | Meaning |
| --- | --- |
| 400, 413, 415 | Invalid or private brief, oversized request or wrong content type |
| 401, 402, 403 | Sign-in, entitlement or origin check failed |
| 404, 409 | Studio disabled, missing or changed login, stale shelf or conflicting publish |
| 422 | Model refusal, failed compilation, unchanged revision or rejected review |
| 429 | Rate, attempt or cost allowance reached |
| 503 | Required configuration, verification, storage or provider unavailable |

## Privacy and staging checks

The author receives fixed instructions, the adult idea, form, assigned words, length and any prior manuscript. An independent request to the same model reviews the idea and proposed work including both endings. Only `SAFE` passes. The server sends no account, roster or receipt fields, speech samples or child records to the model. The server screens introductions, contact details and invisible characters before queuing or sending an idea. Free text can still contain sensitive details. Use fictional content only. Keep request bodies out of logs and traces, review the provider's retention settings and have an adult preview every activity before sharing.

A generated activity is limited to 32 KiB, 24 KiB of scripts and the compiler's 16,000 total script characters. The bundled interpreter validates every page, event, cue and branch. The service never runs model-generated JavaScript or Swift, fetches external assets or allows tools.

Run `node tests/studioAccesstest.mjs`, `node tests/studioOriginalApitest.mjs`, `node tests/studioJobstest.mjs` and `./node_modules/.bin/tsc --noEmit --incremental false`. The tests use the production SDK with a fake HTTP transport, simulated KV and isolated authorization fixtures. Verify live provider latency, invoice estimates, Redis concurrency, Apple and clinician entitlements, expiry, revocation and device playback separately in authorized staging before launch.

## Run the 50-request trial

The manifest in `scripts/studio-benchmark.json` contains fictional adult requests across 18 sounds. It covers 30 games, 10 branching books and 10 coloring activities. Coloring uses the game interpreter. Run `node scripts/studio-benchmark.mjs` to validate the list offline. Run `node tests/studioBenchmarktest.mjs` with Node 24 to simulate the SDK and KV responses. Neither command needs an account.

Run `node scripts/studio-benchmark.mjs --check` before choosing a live run. It reads the local configuration, names missing or invalid settings and exits with code 2 if blocked. It sends no requests, reserves no funds and prints no secrets. A ready result still requires working provider and ledger credentials.

- `maxRequiredMicros` is the largest first-attempt reservation across all 50 requests, including review. A rewrite can require additional headroom. `blockedIds` lists requests above the per-build cap.
- `minimumHourlyWindows` and `minimumDailyWindows` are lower bounds from request quotas alone. With the default hourly limit of 12, the batch spans at least five quota windows.
- A checkpoint stays `running` between successful requests. Only a finished batch of 50 can report `complete`. Check each row for approval or rejection.

The server now reminds the writer to avoid reserved words in dialogue and game feedback, including responses after a wrong move. It distinguishes malformed JSON from the wrong page count. The system adds no extra model attempts. Changing the writer changes the run fingerprint. Keep historical receipts and start a separate run after an update.

Run `node tests/studioRetryGuidancetest.mjs` to verify malformed responses, hint diagnostics, the single-retry limit, and preflight agreement with the actual request size.

A live run incurs provider charges. Use the isolated local staging setup described above, verify the model and rates, and set `SONA_STUDIO_OPERATOR=staging`. Choose a separate total in USD for this run, no higher than the configured daily allowance. The per-build argument must exactly match the configured string. Supply a new, private directory outside the checkout.

```sh
node scripts/studio-benchmark.mjs --live-usd "$TRIAL_TOTAL_USD" \
  --per-build-usd "$SONA_STUDIO_ORIGINAL_MAX_USD" --out "$TRIAL_PATH"
```

The runner reserves room for one complete build before each request. It stops when the remaining allowance is too small, the rate gate closes, service becomes unavailable or a receipt is uncertain. A rejected project can still incur cost. For a quota interruption, wait until the allowance reopens and replace `--out` with `--resume` using the same folder and caps. Keep the model, rates, writer and manifest unchanged. A pending request, stale run lock or uncertain charge requires checking the private ledger before taking any further action. Starting a new folder creates a separate run with its own allowance.

Inspect `checkpoint.json` in that directory. Each row records the model calls, rewrite count, tokens, estimated cost in millionths of a dollar, completion status, elapsed time in milliseconds and any incomplete game searches. The median and 95th percentile include rejected attempts with receipts. Time includes generation, any correction, review and settlement. Estimated cost per approved project includes costs from rejected attempts. Compare to the provider invoice. A run with an unresolved charge has incomplete measurements.

Numbered project files contain only the portable work. Open them in the workshop and compare them with the corresponding requests. For each game, try an unintended move, repeat an input and finish a round. For a book, read both paths. For coloring, check that separate choices remain visible. Review suitability and speech targets with a clinician before any family assignment.

For new game drafts, the writer also traces up to 4,096 nonterminal states and 16,384 actions per round. A proven trap can use the single rewrite. An incomplete search stays marked as partial. Neither this analysis nor a successful generation grants family access.
