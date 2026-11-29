# 2-minute demo script

**Screen layout:** dashboard home (live pipeline) on the left ~65%, Telegram (phone mirror or Telegram Desktop) on the right.
**Before recording:** run `supabase/seed/reset-demo.sql`, bump `memory_version` in the n8n Config node, and log in to the dashboard.
Have ready: a 10-second voice note and a clear photo of a certificate.

| Time | On screen | You say (voice-over) |
|---|---|---|
| 0:00–0:12 | Dashboard home: 3 KPI tiles, empty pipeline, «مباشر» badge | "This is an AI front desk for any service business. Customers use Telegram; the team sees everything live here." |
| 0:12–0:45 | **Test 4.** Type «بدي موعد ترجمة وثيقة بكرا». The steps light up: استلام → فهم → فحص المواعيد. Real times appear. Reply «الساعة 11، اسمي سارة يوسف ورقمي 0599111222». The summary appears (التأكيد lights). Reply «نعم». | "Every step is logged. The times come from the database, not from the AI. It shows a summary and books only after an explicit yes." Point at the result step: **تم الحجز · FD-XXXX** and the code in Telegram. Switch to the الحجوزات tab: the new booking is highlighted. |
| 0:45–1:05 | **Test 7.** Send a voice note: «بدي موعد استشارة أعمال يوم الخميس الساعة عشرة». The 🎤 icon shows in the feed and «تفريغ الرسالة الصوتية» lights. | "Voice notes are transcribed, then go through exactly the same rules." Stop at the summary (no need to confirm). |
| 1:05–1:30 | **Test 8.** Send the certificate photo with the caption «كم بتكلف ترجمته؟». The 🖼️ row reads «وصف الصورة». The bot names the translation service and price (from 60 ₪/page) and asks about the language and deadline. | "Images are understood, never stored, and ID numbers are masked." |
| 1:30–1:55 | **Test 9.** Type «بدي أحكي مع موظف». **حجز / تحويل** lights as «تحويل لموظف». The staff Telegram chat gets the ticket. Open التحويلات: the ticket shows «المساعد متوقف». Type a reply → «رد على العميل». It arrives in Telegram. Click «تم الحل وإعادة المساعد». | "Real problems go to a person. The AI pauses for that customer until staff close the ticket." |
| 1:55–2:00 | Back on the home page: the KPIs updated | "Fully generic: change the data, not the workflows." |

**If something lags:** the free Gemini tier can rate-limit quick messages. Wait ~5 s between messages, or enable billing.
