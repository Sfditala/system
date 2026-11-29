<div align="center">

# AI Front Desk

**An AI receptionist on Telegram for service businesses.**
It answers questions from the business's own data, books appointments end to end,
understands voice notes and photos, and hands real problems to a human, all visible live on a staff dashboard.

`n8n` · `Google Gemini` · `Supabase (Postgres + Auth + Realtime)` · `Next.js` · `Telegram`

**Live demo dashboard:** https://system-kappa-two.vercel.app · **Demo business:** «مركز أعمال تجريبي» (office services, sample data)

</div>

---

## The problem it solves

Small service businesses lose customers on messaging apps: questions arrive at night, the same answers are typed
again and again, bookings get double-entered, and voice notes and photos pile up unanswered.
AI Front Desk replies in seconds, in the customer's dialect, **without ever inventing a price, a time slot or a booking**.

> **Design principle: the model understands, the code decides.**
> The AI reads the message and picks an action. Dates, free slots, double-booking prevention, booking codes,
> permissions and the confirmation step are enforced by the database and workflow code, never by the model.

## What it does

| | Capability | How it's guaranteed |
|---|---|---|
| 💬 | **Answers inquiries** (services, prices, hours, policies, FAQ) | Facts come only from the database. If something isn't there, it says so and offers a person. |
| 📅 | **Full booking lifecycle**: real slots → name & phone → summary → «نأكد؟» → booking code | Slots computed in SQL (hours, breaks, 2 h notice). The booking is the stored summary, made only after an explicit yes, which is checked in code. |
| 🔒 | **No double booking** | A Postgres `EXCLUDE` constraint. Even a direct insert can't overlap. |
| 🔁 | **My bookings / cancel** | Customers see and cancel only their own bookings (identity comes from Telegram, not from the AI). |
| 🎤 | **Voice notes** | Transcribed by Gemini, then handled like text. |
| 🖼️ | **Photos** (documents, references, screenshots) | Described by Gemini, ID numbers masked, image never stored. |
| 🙋 | **Human handoff** (complaint, request for a person, sensitive topics) | Ticket + staff Telegram alert. The AI pauses for that customer until staff resolve it from the dashboard. |
| ⏰ | **Reminders** | Customer reminder the day before, plus a staff digest of tomorrow's bookings at 18:00. |
| 📊 | **Live dashboard** | Every step is an event. The pipeline lights up in real time. |

## Screenshots

**Live pipeline**: each message lights up the steps as they happen (received → understood → information → availability → confirmation → booked / handed off).

![Live pipeline dashboard](docs/images/dashboard-live.png)

**Handoffs**: staff reply to the customer and hand the conversation back to the AI.

![Handoffs](docs/images/dashboard-handoffs.png)

**n8n workflow**: Telegram in → guard → voice / image / text → AI agent with 8 database tools → reply.

![n8n workflow](docs/images/n8n-workflow.png)

## Architecture

```mermaid
flowchart LR
  C[Customer<br/>Telegram] -->|text · voice · photo| T[n8n · front-desk]
  T --> G[Guard<br/>size / type limits]
  G --> B[(Supabase<br/>rate limit · pause · log)]
  B -->|voice| V[Gemini transcribe]
  B -->|photo| I[Gemini describe]
  B -->|text| P[Context: date, calendar,<br/>rules from DB]
  V --> P
  I --> P
  P --> A[AI Agent · Gemini]
  A -->|8 tools| W[n8n · tools<br/>confirmation gate]
  W --> R[(Supabase run_tool<br/>slots · bookings · handoffs<br/>+ event log)]
  W -->|handoff| S[Staff Telegram]
  A --> C
  R -. Realtime .-> D[Dashboard · Next.js]
  D -->|reply / resolve| Y[n8n · staff-actions<br/>secret header] --> R
  Z[n8n · reminders] --> R
  E[n8n · error-alerts] --> S
```

## Security at a glance

- Row Level Security on every table. The public (anon) key can read **nothing**; the dashboard is staff-only.
- The `service_role` key lives only in an n8n credential. No secrets in the repo, workflows or browser bundle.
- Customer identity always comes from the Telegram update, never from AI output.
- Input limits, rate limiting (20 msgs / 10 min), prompt-injection resistance (tested in text **and inside an image**), minimal PII, no images stored.
- The staff webhook is protected by a secret header and called only from a server route after verifying the staff session.

Full checklist: [`docs/SECURITY.md`](docs/SECURITY.md) · Test evidence: [`docs/TEST_REPORT.md`](docs/TEST_REPORT.md)

## Repository

| Path | Contents |
|---|---|
| `supabase/migrations/` | Schema, functions (slots, bookings, handoffs, `run_tool`), RLS, Realtime |
| `supabase/seed/` | Office-services sample data, `switch-dataset.sql`, `reset-demo.sql` |
| `n8n/front-desk.json` | Main workflow (importable) |
| `n8n/src/` | Tools, reminders, staff-actions, error-alerts (n8n Workflow SDK) |
| `dashboard/` | Next.js staff dashboard |
| `docs/` | Security review, test report, demo script, test assets |
| `DECISIONS.md` | Every design decision and why |

## Setup from zero

1. **Supabase**: run every file in `supabase/migrations/` in order, then `supabase/seed/office-services.sql`, then `select public.load_dataset('office-services');`.
2. **Staff login**: Supabase → Authentication → *Add user*, then:
   ```sql
   insert into public.staff (user_id, display_name, role)
   select id, 'فريق الاستقبال', 'admin' from auth.users where email = 'YOUR_EMAIL';
   ```
3. **Telegram**: create a bot with @BotFather. Get the staff chat ID, and send `/start` to the bot from the staff account.
4. **n8n credentials**: *Supabase API* (URL + service_role), *Telegram API*, *Google Gemini(PaLM) Api*, *Header Auth* (`x-staff-secret` = a long random string).
5. **n8n workflows**, in order: `error-alerts` → `tools` (must be **published**) → `front-desk` (import JSON; set the tools workflow ID, credentials and the **Config** node) → `reminders`, `staff-actions`. Publish each.
6. **Dashboard**:
   ```bash
   cd dashboard
   cp .env.example .env.local   # Supabase URL + anon key, staff webhook URL + the same secret
   npm install
   npm run dev
   ```
   Deploy to Vercel with **Root Directory = `dashboard`** and the same 4 env vars, then set `dashboard_url` in the n8n Config node.

## Adapting it to another business

All facts (services, prices, durations, hours, breaks, policies, FAQ, tone, handoff message) are **rows in Supabase**.
Edit them and the assistant uses them from the next message, with no workflow change.
The agent's behaviour rules live in `public.agent_settings`. New business: add a row to `dataset_templates` and `select public.load_dataset('<name>');`.

## Known limits (demo)

Telegram only · no payments · one bookable resource (no per-staff calendars) · the free Gemini tier has small daily quotas (enable billing for production) · see [`docs/SECURITY.md`](docs/SECURITY.md).
