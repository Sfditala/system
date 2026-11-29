import { workflow, node, trigger, expr, newCredential } from '@n8n/workflow-sdk';

// Front Desk · reminders — hourly customer reminders (20–28 h ahead) + 18:00 staff digest (workflow tz Asia/Hebron)
const hourly = trigger({ type: 'n8n-nodes-base.scheduleTrigger', version: 1.4, config: { name: 'Every hour', parameters: { rule: { interval: [{ field: 'hours', hoursInterval: 1, triggerAtMinute: 5 }] } } }, output: [{}] });
const evening = trigger({ type: 'n8n-nodes-base.scheduleTrigger', version: 1.4, config: { name: 'Every day 18:00', parameters: { rule: { interval: [{ field: 'days', daysInterval: 1, triggerAtHour: 18, triggerAtMinute: 0 }] } } }, output: [{}] });
const CONFIG = "// CONFIG (no secrets here)\nreturn [{ json: { supabase_url: 'https://tmtwdxlmrkjihyoyywuj.supabase.co', staff_chat_id: '1823421355' } }];";
const config = node({ type: 'n8n-nodes-base.code', version: 2, config: { name: 'Config', parameters: { jsCode: CONFIG } }, output: [{}] });
const configDigest = node({ type: 'n8n-nodes-base.code', version: 2, config: { name: 'Config (digest)', parameters: { jsCode: CONFIG } }, output: [{}] });
const SB = { supabaseApi: newCredential('Supabase (service_role)') };

const due = node({ type: 'n8n-nodes-base.httpRequest', version: 4.2, config: { name: 'Bookings due for a reminder (20–28 h)', parameters: {
  method: 'POST', url: expr('{{ $json.supabase_url }}/rest/v1/rpc/due_reminders'), authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',
  sendBody: true, specifyBody: 'json', jsonBody: '{}', options: { timeout: 15000 } }, credentials: SB, retryOnFail: true, maxTries: 2 }, output: [{}] });

const buildReminders = node({ type: 'n8n-nodes-base.code', version: 2, config: { name: 'One message per booking', parameters: { jsCode:
  "const r = $input.first().json;\nif (!r || r.ok !== true) throw new Error('due_reminders failed');\nconst esc = function (s) { return String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); };\nreturn (r.data.reminders || []).map(function (b) {\n  const text = ['⏰ <b>تذكير بموعدكم بكرا</b>', esc(b.business), '', 'الخدمة: ' + esc(b.service), 'اليوم: ' + esc(b.weekday_ar) + ' ' + esc(b.date), 'الساعة: ' + esc(b.time), 'رمز الحجز: <b>' + esc(b.code) + '</b>', '', 'للإلغاء ابعتولنا: إلغاء ' + esc(b.code)].join('\\n');\n  return { json: { booking_id: b.booking_id, chat_id: b.chat_id, code: b.code, text: text } };\n});" } }, output: [{}] });

const sendReminder = node({ type: 'n8n-nodes-base.telegram', version: 1.2, config: { name: 'Send reminder to customer', parameters: {
  resource: 'message', operation: 'sendMessage', chatId: expr('{{ $json.chat_id }}'), text: expr('{{ $json.text }}'), additionalFields: { appendAttribution: false, parse_mode: 'HTML' } },
  credentials: { telegramApi: newCredential('Telegram bot') }, onError: 'continueRegularOutput' }, output: [{}] });

const markSent = node({ type: 'n8n-nodes-base.httpRequest', version: 4.2, config: { name: 'Mark reminder sent', parameters: {
  method: 'POST', url: expr("{{ $('Config').first().json.supabase_url }}/rest/v1/rpc/mark_reminder_sent"), authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',
  sendBody: true, specifyBody: 'json', jsonBody: expr("{{ JSON.stringify({ p_booking_id: $('One message per booking').item.json.booking_id }) }}"), options: { timeout: 10000 } }, credentials: SB }, output: [{}] });

const digest = node({ type: 'n8n-nodes-base.httpRequest', version: 4.2, config: { name: "Tomorrow's bookings", parameters: {
  method: 'POST', url: expr('{{ $json.supabase_url }}/rest/v1/rpc/bookings_digest'), authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',
  sendBody: true, specifyBody: 'json', jsonBody: '{}', options: { timeout: 15000 } }, credentials: SB, retryOnFail: true, maxTries: 2 }, output: [{}] });

const formatDigest = node({ type: 'n8n-nodes-base.code', version: 2, config: { name: 'Format staff digest', parameters: { jsCode:
  "const r = $input.first().json;\nif (!r || r.ok !== true) throw new Error('bookings_digest failed');\nconst d = r.data;\nconst esc = function (s) { return String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); };\nconst rows = (d.bookings || []).map(function (b) { return '• ' + esc(b.time) + ' — ' + esc(b.service) + ' — ' + esc(b.full_name) + ' (' + esc(b.phone) + ') · ' + esc(b.code); });\nconst text = ['📋 <b>حجوزات بكرا</b> — ' + esc(d.weekday_ar) + ' ' + esc(d.date), rows.length ? rows.join('\\n') : 'ما في حجوزات.', '', 'المجموع: ' + rows.length].join('\\n');\nreturn [{ json: { chat_id: $('Config (digest)').first().json.staff_chat_id, text: text } }];" } }, output: [{}] });

const sendDigest = node({ type: 'n8n-nodes-base.telegram', version: 1.2, config: { name: 'Send digest to staff', parameters: {
  resource: 'message', operation: 'sendMessage', chatId: expr('{{ $json.chat_id }}'), text: expr('{{ $json.text }}'), additionalFields: { appendAttribution: false, parse_mode: 'HTML' } },
  credentials: { telegramApi: newCredential('Telegram bot') } }, output: [{}] });

export default workflow('front-desk-reminders', 'Front Desk · reminders', { settings: { executionOrder: 'v1', timezone: 'Asia/Hebron' } })
  .add(hourly).to(config).to(due).to(buildReminders).to(sendReminder).to(markSent)
  .add(evening).to(configDigest).to(digest).to(formatDigest).to(sendDigest);
