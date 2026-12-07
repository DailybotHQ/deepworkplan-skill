# Dailybot HTTP API Fallback

Use this path when the Dailybot CLI is unavailable (sandboxed environments, CI containers, or when the developer can't install it). Requires `curl`.

**Base URL:** `https://api.dailybot.com`
**Auth header:** `X-API-KEY: $DAILYBOT_API_KEY`

The `DAILYBOT_API_KEY` environment variable must be set. If it's not, ask the developer to generate a key at **Dailybot → Settings → API Keys** and set it:

```bash
export DAILYBOT_API_KEY="<their-key>"
```

---

## Endpoints

| Method | Endpoint | Purpose |
|--------|----------|---------|
| `POST` | `/v1/agent-reports/` | Submit an activity report |
| `POST` | `/v1/agent-health/` | Health check + receive pending messages |
| `GET` | `/v1/agent-health/?agent_name=<n>` | Retrieve last health status |
| `GET` | `/v1/agent-messages/?agent_name=<n>&delivered=false` | Poll for undelivered messages |
| `POST` | `/v1/agent-email/send/` | Send an email on behalf of your agent |
| `POST` | `/v1/send-message/` | Send / edit a bot chat message (DM, channel, team). Accepts `X-API-KEY` **or** `Authorization: Bearer`. Targets `target_users` / `target_channels` / `target_teams`; optional `thread_responses[]` (≤10) posts replies in the parent's thread in the same call; passing `bot_message_id` edits that message (parent or reply) — only an id a send returned; omit it for a new message and never invent one (`400 unknown_bot_message_id`). |

---

## Common Patterns

### POST request template

```bash
curl -s -X POST https://api.dailybot.com/v1/<endpoint>/ \
  -H "X-API-KEY: $DAILYBOT_API_KEY" \
  -H "Content-Type: application/json" \
  -d '<json_payload>'
```

### GET request template

```bash
curl -s -X GET "https://api.dailybot.com/v1/<endpoint>/?<query_params>" \
  -H "X-API-KEY: $DAILYBOT_API_KEY"
```

---

## Error Handling

- **401 Unauthorized** — API key is invalid or expired. Ask the developer for a new key.
- **403 Forbidden** — API key doesn't have the required scope. Check key permissions.
- **429 Too Many Requests** — Rate limited. Slow down. Do not retry in a tight loop. On the sign-in (OTP) doors a 429 is a specific wait — see [Obtaining a Bearer token programmatically](#obtaining-a-bearer-token-programmatically).
- **Network failure** — Warn briefly and continue with primary work. Do not enter a diagnostic loop.

All HTTP calls should be non-blocking. If a call fails, warn the developer and move on.

---

---

## User-Scoped Endpoints (Bearer Token Auth)

The user-scoped commands (`checkin`, `form`, `kudos`, `user`) use a **Bearer
token** instead of an API key. All other patterns (error handling,
non-blocking behavior) remain the same.

**Auth header:** `Authorization: Bearer $DAILYBOT_BEARER_TOKEN`

The Bearer token is obtained via the OTP login flow (see
[`auth.md`](auth.md) Section 4).

### Obtaining a Bearer token programmatically

```bash
# Step 1 — request OTP (always the same sentence and an empty organization list;
# the organizations come from step 2, once the code is proven)
curl -s -X POST https://api.dailybot.com/v1/cli/auth/request-code/ \
  -H "Content-Type: application/json" \
  -d '{"email":"user@example.com"}'

# Step 2 — verify OTP (returns token)
curl -s -X POST https://api.dailybot.com/v1/cli/auth/verify-code/ \
  -H "Content-Type: application/json" \
  -d '{"email":"user@example.com","code":"123456"}'
# → {"token":"<bearer-token>","user":{...},"organization":{"uuid":"...","name":"Org Name"}}

# Multi-org account: step 2 answers {"requires_organization_selection": true,
# "organizations": [...]} instead. Send the SAME code again with the chosen org
# (never request a new code — that invalidates the pending one):
curl -s -X POST https://api.dailybot.com/v1/cli/auth/verify-code/ \
  -H "Content-Type: application/json" \
  -d '{"email":"user@example.com","code":"123456","organization_uuid":"<org-uuid>"}'
```

A `429` on either door is a wait, not a wrong code. By door and code:

- `request-code` + `otp_cooldown` (one code per email every 30 seconds): show the
  429 `detail` and `retry_after` to the human; a code was already requested for
  this email (possibly outside this session) and is still valid — the wait only limits another request-code. Do
  **not** re-POST request-code; right away, ask the human for the code in the
  inbox and POST verify-code once. Tell them so: the code in their inbox still
  works now; `retry_after` only limits requesting another one. Only if they confirm none arrived, honor
  `Retry-After` / `retry_after`, then one request-code, ask for the **new** inbox
  code, and one verify.
- `verify-code` + `otp_cooldown`: show the 429 `detail` and `retry_after` to the
  human, honor the wait, then one re-POST with the **same body** (the same
  code, and the same `organization_uuid` when the previous verify had one).
- `otp_attempts_exceeded` (5 wrong codes lock the email for 15 minutes, even if
  a new code is requested meanwhile): show the 429 `detail` and `retry_after` to
  the human first, wait out the lock, then one fresh request-code, ask the human
  for the **new** inbox code, and verify it (plus the multi-org second verify
  below, when the account asks for an organization).
- Never re-POST in a loop, and never request a new code during a wait to get
  around it.
- After any of these, continue the round trip above: a multi-org account answers
  the first verify with `requires_organization_selection`, so the second verify
  (same code, `organization_uuid`) still follows.

The token is a Bearer credential (`Authorization: Bearer <token>`). The
Dailybot web app's cookie session and the refresh cookie used by chat-platform
sign-ins are separate transports — never needed here.

### User-Scoped Endpoint Reference

| Method | Endpoint | Purpose |
|--------|----------|---------|
| `GET` | `/v1/cli/status/` | List pending check-ins for the logged-in user |
| `POST` | `/v1/checkins/<followup_uuid>/responses/` | Complete a check-in |
| `GET` | `/v1/forms/?include=questions` | List forms with question definitions |
| `POST` | `/v1/forms/<form_uuid>/responses/` | Submit a form response |
| `GET` | `/v1/users/` | List organization members (paginated) |
| `POST` | `/v1/kudos/` | Give kudos to a teammate |

### Example requests

#### List pending check-ins

```bash
curl -s -H "Authorization: Bearer $DAILYBOT_BEARER_TOKEN" \
  https://api.dailybot.com/v1/cli/status/
```

#### Complete a check-in

```bash
curl -s -X POST \
  -H "Authorization: Bearer $DAILYBOT_BEARER_TOKEN" \
  -H "Content-Type: application/json" \
  https://api.dailybot.com/v1/checkins/<followup_uuid>/responses/ \
  -d '{
    "responses": [
      {"uuid": "<question-uuid>", "index": 0, "response": "Done"}
    ],
    "last_question_index": 0
  }'
```

#### List forms (with questions)

```bash
curl -s -H "Authorization: Bearer $DAILYBOT_BEARER_TOKEN" \
  "https://api.dailybot.com/v1/forms/?include=questions"
```

#### Submit a form response

```bash
curl -s -X POST \
  -H "Authorization: Bearer $DAILYBOT_BEARER_TOKEN" \
  -H "Content-Type: application/json" \
  https://api.dailybot.com/v1/forms/<form_uuid>/responses/ \
  -d '{"content": {"<question_uuid>": "My answer"}}'
```

#### List organization members

```bash
curl -s -H "Authorization: Bearer $DAILYBOT_BEARER_TOKEN" \
  https://api.dailybot.com/v1/users/
```

Paginated — follow `next` URL until null (max 50 pages).

#### Give kudos

```bash
curl -s -X POST \
  -H "Authorization: Bearer $DAILYBOT_BEARER_TOKEN" \
  -H "Content-Type: application/json" \
  https://api.dailybot.com/v1/kudos/ \
  -d '{"receivers": ["<user-uuid>"], "content": "Great work!"}'
```

### User-Scoped Error Handling

Same HTTP status codes as agent endpoints, plus:

| Code | Exit | Meaning |
|------|------|---------|
| `402` | `5` | Quota exhausted (form response limit) |
| `403` | `4` | Permission denied, self-kudos, or daily kudos limit |
| `406` | `4` | Daily kudos limit reached |
| `429` | `6` | Rate limited — 60 req/min (OTP doors have their own waits: see [Obtaining a Bearer token programmatically](#obtaining-a-bearer-token-programmatically)) |

---

## API Reference

Full API documentation: `https://api.dailybot.com/api/swagger/`
Full agent API skill: `https://www.dailybot.com/skill.md`
