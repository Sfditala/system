# AI Front Desk

A Telegram front desk for any service business (office services, clinic, salon, training center).
Customers write, send **voice notes** or **photos**; an AI agent answers from the business's own data,
books appointments end to end, and hands the conversation to staff when needed. A staff dashboard shows
the pipeline live.

> **Principle: the model understands, the code decides.** Dates, free slots, double-booking prevention,
> booking codes, permissions and the confirmation gate live in SQL and workflow code, never in the LLM.

Demo data: «مركز أعمال تجريبي» (office services, **sample data**).

## Architecture

```mermaid
flowchart LR
  C[Customer<br/>Telegram] -->|text / voice / photo| T[n8n · front-desk<br/>Telegram Trigger]
  T --> G[Guard code<br/>private chat · size/type limits]
  G --> B[(Supabase RPC<br/>begin_message<br/>rate limit · pause · log)]
  B -->|voice| V[Gemini<br/>transcribe]
  B -->|photo| I[Gemini<br/>describe + OCR]
  B -->|text| P[Prepare input<br/>date · calendar · rules from DB]
  V --> P
  I --> P
  P --> A[AI Agent<br/>Gemini · memory per chat]
  A -->|8 tools| W[n8n · tools sub-workflow<br/>confirmation gate in code]
  W --> R[(Supabase RPC run_tool<br/>slots · bookings · handoffs<br/>+ logs the event)]
  W -->|handoff| S[Staff Telegram chat]
  A --> O[Reply HTML-escaped] --> C
  R -.Realtime.-> D[Dashboard<br/>Next.js]
  D -->|reply / resolve| X[/api/staff-action<br/>verifies staff session/] --> Y[n8n · staff-actions<br/>secret header] --> R
  Z[n8n · reminders<br/>hourly + 18:00 digest] --> R
  E[n8n · error-alerts] --> S
```

| Piece | Where |
|---|---|
| Database (schema, functions, RLS, Realtime) | `supabase/migrations/0001…0010` |
| Business data + sample bookings | `supabase/seed/office-services.sql`, `switch-dataset.sql`, `reset-demo.sql` |
| Main workflow (importable JSON) | `n8n/front-desk.json` |
| Other workflows (n8n Workflow SDK sources) | `n8n/src/front-desk-tools.ts`, `reminders.ts`, `staff-actions.ts`, `error-alerts.ts` |
| Dashboard | `dashboard/` |
| Decisions / security / demo / tests | `DECISIONS.md`, `docs/SECURITY.md`, `docs/DEMO_SCRIPT.md`, `docs/TEST_REPORT.md` |

Live instances of this demo: n8n Cloud `sfdita.app.n8n.cloud` (workflows *Front Desk · …*), Supabase project `tmtwdxlmrkjihyoyywuj`.

## Setup from zero (in order)

1. **Supabase**: create a project. In the SQL editor run, in order, every file in `supabase/migrations/`,
   then `supabase/seed/office-services.sql`, then `select public.load_dataset('office-services');`.
2. **Staff login**: Supabase → Authentication → *Add user* (email + password, auto-confirm). Then:
   ```sql
   insert into public.staff (user_id, display_name, role)
   select id, 'فريق الاستقبال', 'admin' from auth.users where email = 'YOUR_EMAIL';
   ```
3. **Telegram**: create a bot with @BotFather. Find the staff chat ID (message @userinfobot, or add the bot to a
   staff group). Send `/start` to the bot from the staff account.
4. **n8n credentials** (n8n → Credentials → Create):
   - *Supabase API*: host = project URL, Service Role Secret = `service_role` key
   - *Telegram API*: the bot token
   - *Google Gemini(PaLM) Api*: your Gemini key (enable billing for demo traffic, see Known limits)
   - *Header Auth*: name `x-staff-secret`, value = a long random string (keep it for step 6)
5. **n8n workflows**, in this order (the IDs link them):
   1. `error-alerts` (from `n8n/src/error-alerts.ts`), publish.
   2. `tools` (from `n8n/src/front-desk-tools.ts`), publish. It must be **published** for the agent to call it.
   3. `front-desk` (import `n8n/front-desk.json`): set the tools workflow ID in the 8 tool nodes,
      the error workflow in Settings, credentials on every Supabase/Telegram/Gemini node, then edit the
      **Config** node (`supabase_url`, `staff_chat_id`, `dashboard_url`, models). Publish.
   4. `reminders`, `staff-actions` (from `n8n/src/`): edit their Config/Validate node, publish.
   The SDK sources can be created directly with the n8n MCP (`create_workflow_from_code`).
6. **Dashboard**:
   ```bash
   cd dashboard
   cp .env.example .env.local   # fill the 4 values (anon key, webhook URL, same secret as step 4)
   npm install
   npm run dev                  # http://localhost:3000
   ```
   Deploy to Vercel later with the same 4 env vars, then set `dashboard_url` in the n8n Config nodes.

## Changing the business data

All facts (services, prices, durations, hours, breaks, policies, FAQ, handoff message, tone) are rows in
Supabase. Edit them in the Table Editor; the assistant uses them from the next message, with no workflow edit.
To start over with the sample data: `select public.load_dataset('office-services');` (or `reset-demo.sql`
before a recording). For a new business, add a row to `dataset_templates` with the same JSON shape as
`office-services.sql` and load it by name. The agent's fixed rules are in `public.agent_settings.rules`.

## Run the dashboard

```bash
cd dashboard && npm install && npm run dev
```
Log in with a user listed in `public.staff`. The home page is the live pipeline: keep it on screen and
message the bot.
