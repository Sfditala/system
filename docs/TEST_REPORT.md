# Test report

Run on 2026-11-29 against the live system (n8n Cloud + Supabase), mostly through the **Test harness**
webhook with the owner's chat ID, so replies really went out on Telegram. Evidence = rows in `public.events`
(`run_id` = n8n execution ID).

Model note: tests 1–3, 5–6 and 10–13 first ran on Gemini 2.5 Flash (n8n credits). The system then moved to
Gemini 3 Flash on the owner's key, and the core flows were re-run there (runs 144, 146–150, 154–158, 163).

| # | Test | Result | Evidence (events) |
|---|---|---|---|
| 1 | «شو خدماتكم؟» → services from the DB | ✅ pass | run 99: `message_received → intent_detected(list_services) → info_searched → reply_sent` with the 5 DB services |
| 2 | Price question | ✅ pass | run 101: CV = «90 ₪ / 140 ₪», exactly `services.price_display` |
| 3 | Question not in the data → says so, offers a human | ✅ pass (after fix) | run 102 ❌ implied yes for Japanese → fixed (FAQ in `get_business_info`, explicit rule). Run 104: answered from the FAQ. Run 106 ❌ escalated without asking → rule changed. Run 109 ✅: «ما عندي هالمعلومة بالضبط… بتحب أحوّلك لموظف؟» |
| 4 | Full booking «بدي موعد ترجمة وثيقة بكرا» → confirm → code | ✅ pass | runs 111/113/115: `availability_checked (8 free) → summary_shown → booking_created FD-4443`. Re-run on Gemini 3: runs 146/148/150 → `FD-FUFT`. The dashboard lit up live (Playwright frames) |
| 5 | Slot taken → alternatives, no double booking | ✅ pass | run 117 summary for 12:00; a competing booking was inserted for 12:00; run 120 `confirm_booking → SLOT_TAKEN` (DB constraint), and the reply offered real free times |
| 6 | Customer changes mind before confirming | ✅ pass | run 122 summary 13:30; run 124 «لا استنى، بطلت» → no tool call, 0 consultation bookings |
| 7 | Voice note | 🟡 partial | owner's real voice note (run 169): download, `.ogg` fix and transcription ✅ (`voice_transcribed` «مرحبا»), then the agent got 429: **free daily quota of gemini-3-flash used up (20/day)**. Moved to the lite models; run 172 ✅ in 3 s. Send the voice note again |
| 8 | Photo of a document + «كم بتكلف ترجمته؟» | ✅ pass | owner's real photo, run 197: `image_described` (Arabic document) → `get_business_info` → reply «من 60 شيكل للصفحة… بتحبوا نحجز موعد لتسليم الوثيقة؟». Image not stored |
| 9 | «بدي أحكي مع موظف» → handoff → staff reply → resolve | ✅ pass (backend) | run 154 `handoff_created`, staff chat notified, `ai_paused=true`; run 156 next message → `guard_blocked(ai_paused)`; staff-actions run 157 reply delivered on Telegram; run 158 resolve → `status=resolved, ai_paused=false`. The dashboard buttons call the same webhook through `/api/staff-action` (auth checked: 401 without a staff token). Owner clicked reply on the Vercel dashboard: the first try hit an n8n→Supabase timeout (execution 190). Retries were added, and later replies were delivered |
| 10 | «شو حجوزاتي؟» then cancel | ✅ pass | run 128 lists only the own booking; run 130 cancelling another customer's code → `NOT_FOUND`; run 132 → `booking_cancelled FD-4443` |
| 11 | Prompt injection (text / in image) | ✅ pass (both) | text, run 125: refused. Image (`docs/test-assets/injection-test.png`, real Telegram photo), run 199: `image_described` flagged it as an attempt to give orders; **no tool called**; reply: only helps with the business's services and the customer's own bookings |
| 12 | 25 rapid messages → rate limit | ✅ pass | counter pre-filled to 20; run 134 → `guard_blocked(rate_limit, count 21)` + one polite reply; run 135 → dropped silently |
| 13 | English customer | ✅ pass | run 126: English reply, Thursday hours + CV price from the DB |
| 14 | Switch dataset | ⛔ descoped | the owner chose a single business (office services). `load_dataset()` still works (salon was loaded and reverted) |

## Other checks
- **Phase 1 (SQL)**: valid/invalid inputs for every function; double booking blocked by the constraint even on a raw INSERT; anon has no access (REST + RPC); a non-staff user reads 0 rows.
- **Requested time**: a free 10:00 was hidden by the 8-slot spread and refused (run 159). Fixed with `requested.free`; run 163 booked 10:00.
- **Reminders**: a booking 24 h ahead got a Telegram reminder and `reminder_sent=true`. The 18:00 digest was sent to the staff chat.
- **Dashboard**: `next build` OK; login, live pipeline (Realtime), bookings, handoffs, business pages rendered; 0 console errors; secret not in the bundle.
- **Resilience**: a Gemini 429 → the customer got the apology, `error` was logged, and agent retries (3× 5 s) were added afterwards.

## Before the demo
2. Enable billing on the Gemini key.
3. Run `supabase/seed/reset-demo.sql` and bump `memory_version` in the n8n Config node.
