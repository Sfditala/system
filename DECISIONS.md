# Decisions

Decisions taken while building, with the reason. ⚠️ = please review.

## Hosting and accounts
- **n8n Cloud** (existing instance `sfdita.app.n8n.cloud`), built and tested through the n8n MCP. Telegram bot = existing credential *System Bot* (`@clinicsystemtalabot`).
- **Supabase**: reused the paused project *desk-buddy* (wiped on request). To restore it on the free plan, the project *company pipline* was **paused** (on request). ⚠️ Rename *desk-buddy* → *ai-front-desk* in Supabase settings (no API for it).
- Credentials created by the owner in n8n: *Supabase system* (service_role), *Desk staff webhook* (Header Auth), *Gemini* (API key).

## Model
- **Models (all on the owner's Gemini key, names only in the main workflow's Config node):** agent = `models/gemini-3.5-flash-lite`, voice + images = `models/gemini-3.1-flash-lite`. History: `gemini-2.5-flash` is closed to new keys; `gemini-3.5-flash` timed out; `gemini-3.8-flash` was overloaded (503); n8n AI credits can't publish Google Gemini media nodes; `gemini-3-flash-preview` worked well but its **free tier is only 20 requests/day** and ran out during testing (a voice note then failed with 429). Splitting the two lite models also splits the free quotas.
- ⚠️ **Enable billing on the Gemini key before the demo.** On the free tier, every model has a small daily quota, and one customer message uses 2–4 requests. With billing you can switch `gemini_chat_model` back to `models/gemini-3-flash-preview` (better quality) in Config.
- Gemini 3 + LangChain fails on stale/parallel tool calls ("thought signature"), so: one tool call at a time (rule), the memory key has a `memory_version`, and the agent retries 3× (5 s), which also absorbs free-tier 429s.

## Booking logic (code decides)
- All tools go through **one RPC, `run_tool`**, which runs the action and writes the pipeline event in the same transaction. The model only picks the action and its arguments; `chat_id` is injected from the Telegram trigger.
- The spec's `create_booking` is kept as the core function, but the agent books in **two steps**:
  `prepare_booking` validates everything and stores the exact summary in `booking_drafts` (30 min), then
  `confirm_booking` books **that stored summary**. The model can't change a detail between the summary and the booking.
- **Confirmation gate in code** (tools sub-workflow): `confirm_booking` only runs if `confirmed=true` **and** the customer's own last message is a clear yes with no "no / wait / change".
- Double booking: `EXCLUDE USING gist` on `tstzrange(starts_at, ends_at)` for confirmed rows. ⚠️ This models **one resource** (one person/room): two services can't overlap. For several staff, add a `resource_id` to the constraint.
- Slots: 30-min step, 2 h minimum notice, 30-day horizon, breaks respected, max 8 shown (spread over the day). If the customer names a time, `check_availability` reports exactly whether **that** time is free (`requested.free`), so a free time hidden by the spread is never refused.
- Max 3 upcoming bookings per customer. Cancellation cut-off per business (`cancellation_min_hours`, 3 h for the demo).
- Codes: `FD-XXXX` from an alphabet without 0/O/1/I/L.

## Conversation
- Memory: n8n Simple Memory, 6 interactions (≈12 messages), key = `memory_version + chat_id + business name`. Booking state lives in the DB (`booking_drafts`), so losing memory can't book the wrong thing.
- **The agent's fixed rules are in `public.agent_settings`** (edit with SQL, no workflow change). The date, a 14-day calendar, the customer and any pending summary are injected from code on every message.
- Gender-neutral Arabic (plural or «حضرتك»): the agent must not guess gender from a name. At most one emoji, **enforced in code** (Format reply).
- Unknown answer → say «ما عندي هالمعلومة» and offer a human; escalate only if the customer accepts.
- Paused customers get «تم تحويل محادثتك لفريقنا…» at most once an hour; creating a handoff counts as that notice.
- Rate limit: 20 messages / 10 min (fixed window). The 21st gets one polite reply; later messages are dropped silently.
- A refused business action (code not found, too late to cancel, bad phone) is logged as `guard_blocked`, not `error`. `error` is kept for real failures.

## Data and schema additions (beyond the spec)
- Tables: `booking_drafts`, `dataset_templates`, `agent_settings`.
- Columns: `business_info.dataset/cancellation_min_hours/min_notice_minutes/slot_step_min/booking_horizon_days`, `services.aliases/sort`, `customers.tg_first_name/paused_notice_at/is_sample`, `bookings.cancelled_at`, `events.run_id/channel`.
- Functions beyond the spec: `begin_message`, `run_tool`, `prepare_booking`, `confirm_booking`, `create_handoff`, `resolve_handoff`, `staff_action`, `finish_message`, `due_reminders`, `mark_reminder_sent`, `bookings_digest`, `load_dataset`.
- **Only the office-services dataset is kept** (owner's request). Clinic and salon were built, then removed. `load_dataset` still supports more.
- Sample customers use fake chat IDs 900000001–3 (`is_sample = true`): no reminders or Telegram messages are sent to them.

## Testing aids
- ⚠️ **Test harness webhook** in the main workflow (`/webhook/front-desk-test`): protected by the same secret header, and it only accepts chat IDs in `test_chat_allowlist` (the owner's chat). It lets messages be replayed without a phone. Disable that trigger after the demo if you prefer.
- The demo staff user was created with SQL (bcrypt hash) because the service_role key is not available to the builder. Change its password in Supabase Auth.
- The error workflow only fires on **production** executions (n8n behaviour), not on manual test runs.
