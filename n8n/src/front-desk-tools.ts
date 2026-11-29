import { workflow, node, trigger, ifElse, expr } from '@n8n/workflow-sdk';

const toolCall = trigger({
  type: 'n8n-nodes-base.executeWorkflowTrigger',
  version: 1.3,
  config: {
    name: 'Tool call from agent',
    parameters: {
      inputSource: 'workflowInputs',
      workflowInputs: {
        values: [
          { name: 'action', type: 'any' }, { name: 'chat_id', type: 'any' }, { name: 'run_id', type: 'any' },
          { name: 'channel', type: 'any' }, { name: 'user_text', type: 'any' }, { name: 'supabase_url', type: 'any' },
          { name: 'staff_chat_id', type: 'any' }, { name: 'dashboard_url', type: 'any' },
          { name: 'service_name', type: 'any' }, { name: 'date', type: 'any' }, { name: 'time', type: 'any' },
          { name: 'full_name', type: 'any' }, { name: 'phone', type: 'any' }, { name: 'notes', type: 'any' },
          { name: 'code', type: 'any' }, { name: 'reason', type: 'any' }, { name: 'summary', type: 'any' },
          { name: 'confirmed', type: 'any' }
        ]
      }
    }
  },
  output: [{ action: 'check_availability', chat_id: 1823421355, run_id: '1', channel: 'text', user_text: 'بدي موعد', supabase_url: 'https://x.supabase.co', staff_chat_id: '1', dashboard_url: 'http://localhost:3000', service_name: 'ترجمة', date: '2026-11-30', time: '', full_name: '', phone: '', notes: '', code: '', reason: '', summary: '', confirmed: false }]
});

const buildCall = node({
  type: 'n8n-nodes-base.code',
  version: 2,
  config: {
    name: 'Build call',
    parameters: {
      jsCode: `// The model only chooses the action and its arguments. chat_id comes from the Telegram trigger (set by the caller), never from the model.
const i = $input.first().json;
const ACTIONS = ['get_business_info', 'list_services', 'check_availability', 'prepare_booking', 'confirm_booking', 'list_my_bookings', 'cancel_booking', 'request_human'];
if (!ACTIONS.includes(i.action)) throw new Error('Unknown tool action');
const chat = Number(i.chat_id);
if (!Number.isSafeInteger(chat) || chat <= 0) throw new Error('Invalid chat_id');
const s = (v, n = 200) => (v === undefined || v === null) ? '' : String(v).trim().slice(0, n);
let args = {};
let gate = null;
switch (i.action) {
  case 'check_availability': args = { service_name: s(i.service_name, 100), date: s(i.date, 10), time: s(i.time, 5) }; break;
  case 'prepare_booking': args = { service_name: s(i.service_name, 100), date: s(i.date, 10), time: s(i.time, 5), full_name: s(i.full_name, 80), phone: s(i.phone, 20), notes: s(i.notes, 300) }; break;
  case 'confirm_booking': {
    // Code-level confirmation gate: the customer's own last message must be a clear yes, with no "no / wait / change".
    const t = ' ' + String(i.user_text || '').toLowerCase().replace(/[^\\p{L}\\p{N}\\s👍✅]/gu, ' ').replace(/\\s+/g, ' ') + ' ';
    const yes = /(نعم|ايوه|أيوه|ايوا|إيوا|اكيد|أكيد|تمام|ماشي|موافق|اكد|أكد|اكدي|أكدي|احجز|إحجز|احجزي|احجزلي|يلا|اوكي|أوكي|زبط|مزبوط|بالزبط|تأكيد|تاكيد| اه | آه | اي | أي | صح |\\bok\\b|okay|\\byes\\b|yep|yeah|sure|confirm|go ahead|book it|👍|✅)/.test(t);
    const no = / (لا|لأ|لاء|بلاش|بطلت|بطّلت|الغي|ألغي|إلغي|استنى|استني|لحظه|لحظة|غير|غيري|بدّل|بدل|عدل|عدّل|no|not|wait|cancel|change|dont|don t) /.test(t);
    const ok = i.confirmed === true || i.confirmed === 'true';
    if (!ok || !yes || no) gate = 'NEEDS_EXPLICIT_CONFIRMATION';
    args = { confirmed: ok && !gate };
    break;
  }
  case 'cancel_booking': args = { code: s(i.code, 12) }; break;
  case 'request_human': args = { reason: s(i.reason, 40), summary: s(i.summary, 1000) }; break;
  default: args = {};
}
return [{ json: {
  action: i.action, chat_id: chat, gate, supabase_url: i.supabase_url, staff_chat_id: String(i.staff_chat_id || ''), dashboard_url: String(i.dashboard_url || ''),
  body: { p_chat_id: chat, p_action: i.action, p_args: args, p_run_id: s(i.run_id, 64) || null, p_channel: ['text', 'voice', 'image'].includes(i.channel) ? i.channel : 'text' }
} }];`
    }
  },
  output: [{ action: 'check_availability', chat_id: 1823421355, gate: null, supabase_url: 'https://x.supabase.co', staff_chat_id: '1', dashboard_url: 'http://localhost:3000', body: { p_chat_id: 1823421355, p_action: 'check_availability', p_args: {}, p_run_id: '1', p_channel: 'text' } }]
});

const gatePassed = ifElse({
  version: 2.2,
  config: {
    name: 'Confirmation gate passed?',
    parameters: {
      conditions: {
        options: { caseSensitive: true, leftValue: '', typeValidation: 'loose' },
        conditions: [{ leftValue: expr('{{ !$json.gate }}'), operator: { type: 'boolean', operation: 'true', singleValue: true } }],
        combinator: 'and'
      }
    }
  }
});

const runTool = node({
  type: 'n8n-nodes-base.httpRequest',
  version: 4.2,
  config: {
    name: 'Run tool in database',
    parameters: {
      method: 'POST',
      url: expr('{{ $json.supabase_url }}/rest/v1/rpc/run_tool'),
      authentication: 'predefinedCredentialType',
      nodeCredentialType: 'supabaseApi',
      sendBody: true,
      specifyBody: 'json',
      jsonBody: expr('{{ JSON.stringify($json.body) }}'),
      options: { timeout: 20000 }
    },
    credentials: { supabaseApi: { id: '9fglBdOq4QL3Am0k', name: 'Supabase system' } },
    retryOnFail: true,
    maxTries: 2,
    waitBetweenTries: 1000
  },
  output: [{ ok: true, data: {} }]
});

const toolResult = node({
  type: 'n8n-nodes-base.code',
  version: 2,
  config: {
    name: 'Tool result',
    parameters: {
      jsCode: `const call = $('Build call').first().json;
const r = call.gate
  ? { ok: false, error_code: call.gate, message: 'The customer has not clearly confirmed. Show the summary again and ask them to confirm with «نعم». Do not book.' }
  : $('Run tool in database').first().json;
const HINTS = {
  SLOT_TAKEN: 'That time is taken. Apologise briefly and offer the alternatives below. Never book a time that is not listed.',
  INVALID_SLOT: 'Not an available time. Offer the alternatives below.',
  SERVICE_NOT_FOUND: 'No such service. Tell the customer which services exist (from data.services) or offer a human.',
  AMBIGUOUS_SERVICE: 'Ask which of data.options they mean.',
  NOT_BOOKABLE: 'This service is not booked online. Offer to connect them with staff (request_human).',
  INVALID_NAME: 'Ask for the full name again.',
  INVALID_PHONE: 'Ask for a valid phone number (7-15 digits).',
  NO_PENDING_SUMMARY: 'There is no summary to confirm. Call prepare_booking first and show the summary.',
  TOO_LATE: 'Explain the cancellation policy and offer a human.',
  NOT_FOUND: 'No booking with that code for this customer. Offer to list their bookings.',
  DATE_IN_PAST: 'That date has passed. Ask for another day.',
  DATE_TOO_FAR: 'Too far ahead. Ask for a closer day.',
  TOO_MANY_BOOKINGS: 'The customer already has 3 upcoming bookings. Offer to cancel one or contact staff.'
};
// Drop machine fields the model does not need (ids, ISO timestamps).
const clean = JSON.parse(JSON.stringify(r, (k, v) => ['starts_at', 'ends_at', 'id', 'handoff_id'].includes(k) ? undefined : v));
if (!r.ok && HINTS[r.error_code]) clean.hint = HINTS[r.error_code];
const d = r.data || {};
const notify = call.action === 'request_human' && r.ok === true && !d.already_open;
const esc = (x) => String(x ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const REASON = { customer_request: 'العميل طلب موظف', complaint: 'شكوى', sensitive: 'موضوع حساس', payment_dispute: 'دفع / استرجاع', repeated_failure: 'تعثّر المساعد', unknown_answer: 'سؤال غير موجود بالبيانات', other: 'أخرى' };
const cust = d.customer || {};
const staffText = notify ? [
  '🙋 <b>تحويل لموظف</b>',
  'العميل: ' + esc(cust.full_name || cust.first_name || 'غير معروف'),
  'الهاتف: ' + esc(cust.phone || 'غير متوفر'),
  'السبب: ' + esc(REASON[d.reason] || d.reason),
  '',
  esc(String(d.summary || '').split('\\n').slice(0, 3).join('\\n')),
  '',
  'لوحة التحكم: ' + esc(call.dashboard_url + '/handoffs'),
  'المساعد متوقف لهالعميل لحد ما تحلّوا التذكرة.'
].join('\\n') : '';
return [{ json: { response: JSON.stringify(clean), notify, staff_chat_id: call.staff_chat_id, staff_text: staffText } }];`
    }
  },
  output: [{ response: '{"ok":true}', notify: false, staff_chat_id: '1', staff_text: '' }]
});

const needsStaff = ifElse({
  version: 2.2,
  config: {
    name: 'Notify staff?',
    parameters: {
      conditions: {
        options: { caseSensitive: true, leftValue: '', typeValidation: 'loose' },
        conditions: [{ leftValue: expr('{{ $json.notify }}'), operator: { type: 'boolean', operation: 'true', singleValue: true } }],
        combinator: 'and'
      }
    }
  }
});

const notifyStaff = node({
  type: 'n8n-nodes-base.telegram',
  version: 1.2,
  config: {
    name: 'Notify staff chat',
    parameters: {
      resource: 'message', operation: 'sendMessage',
      chatId: expr('{{ $json.staff_chat_id }}'),
      text: expr('{{ $json.staff_text }}'),
      additionalFields: { appendAttribution: false, parse_mode: 'HTML', disable_web_page_preview: true }
    },
    credentials: { telegramApi: { id: '54nCumo4HrumQjpI', name: 'System Bot' } },
    onError: 'continueRegularOutput'
  },
  output: [{ ok: true }]
});

const returnResult = node({
  type: 'n8n-nodes-base.code',
  version: 2,
  config: {
    name: 'Return to agent',
    parameters: { jsCode: "return [{ json: { response: $('Tool result').first().json.response } }];" }
  },
  output: [{ response: '{"ok":true}' }]
});

export default workflow('front-desk-tools', 'Front Desk · tools', { settings: { executionOrder: 'v1', errorWorkflow: 'mLcUW5goKEAjQs4c', callerPolicy: 'workflowsFromSameOwner' } })
  .add(toolCall)
  .to(buildCall)
  .to(gatePassed
    .onTrue(runTool.to(toolResult))
    .onFalse(toolResult))
  .add(toolResult)
  .to(needsStaff
    .onTrue(notifyStaff.to(returnResult))
    .onFalse(returnResult));
