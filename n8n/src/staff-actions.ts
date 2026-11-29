import { workflow, node, trigger, ifElse, expr, newCredential } from '@n8n/workflow-sdk';

// Front Desk · staff-actions — dashboard → (x-staff-secret header) → reply to customer / resolve handoff.
// The customer is resolved from the ticket in SQL (staff_action), never from the request.
const hook = trigger({ type: 'n8n-nodes-base.webhook', version: 2.2, config: { name: 'Staff action from dashboard',
  parameters: { httpMethod: 'POST', path: 'front-desk-staff-actions', authentication: 'headerAuth', responseMode: 'responseNode', options: {} },
  credentials: { httpHeaderAuth: newCredential('Staff webhook secret (header x-staff-secret)') } }, output: [{ body: {} }] });

const validate = node({ type: 'n8n-nodes-base.code', version: 2, config: { name: 'Validate request', parameters: { jsCode:
  "// CONFIG\nconst SUPABASE_URL = 'https://tmtwdxlmrkjihyoyywuj.supabase.co';\nconst b = ($input.first().json.body) || {};\nconst action = String(b.action || '');\nconst id = String(b.handoff_id || '');\nconst text = String(b.text || '').trim().slice(0, 1000);\nconst staff = String(b.staff_name || 'staff').trim().slice(0, 60);\nlet error = null;\nif (['reply', 'resolve'].indexOf(action) < 0) error = 'action must be reply or resolve';\nelse if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)) error = 'invalid handoff_id';\nelse if (action === 'reply' && !text) error = 'text is required';\nreturn [{ json: { valid: !error, error: error, supabase_url: SUPABASE_URL, body: { p_action: action, p_handoff_id: id, p_text: text, p_staff: staff } } }];" } }, output: [{}] });

const isValid = ifElse({ version: 2.2, config: { name: 'Valid?', parameters: { conditions: { options: { caseSensitive: true, leftValue: '', typeValidation: 'loose' },
  conditions: [{ leftValue: expr('{{ $json.valid }}'), operator: { type: 'boolean', operation: 'true', singleValue: true } }], combinator: 'and' } } } });

const badRequest = node({ type: 'n8n-nodes-base.respondToWebhook', version: 1.5, config: { name: 'Respond 400',
  parameters: { respondWith: 'json', responseBody: expr('{{ JSON.stringify({ ok: false, error: $json.error }) }}'), options: { responseCode: 400 } } } });

const runAction = node({ type: 'n8n-nodes-base.httpRequest', version: 4.2, config: { name: 'Run staff action in database', parameters: {
  method: 'POST', url: expr('{{ $json.supabase_url }}/rest/v1/rpc/staff_action'), authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',
  sendBody: true, specifyBody: 'json', jsonBody: expr('{{ JSON.stringify($json.body) }}'), options: { timeout: 15000 } },
  credentials: { supabaseApi: newCredential('Supabase (service_role)') } }, output: [{}] });

const shouldSend = ifElse({ version: 2.2, config: { name: 'Send to customer?', parameters: { conditions: { options: { caseSensitive: true, leftValue: '', typeValidation: 'loose' },
  conditions: [{ leftValue: expr('{{ $json.ok === true && $json.data.send === true }}'), operator: { type: 'boolean', operation: 'true', singleValue: true } }], combinator: 'and' } } } });

const sendCustomer = node({ type: 'n8n-nodes-base.telegram', version: 1.2, config: { name: 'Send staff message to customer', parameters: {
  resource: 'message', operation: 'sendMessage', chatId: expr('{{ $json.data.chat_id }}'), text: expr("{{ '👤 ' + $json.data.message }}"), additionalFields: { appendAttribution: false } },
  credentials: { telegramApi: newCredential('Telegram bot') } }, output: [{}] });

const respondResult = node({ type: 'n8n-nodes-base.respondToWebhook', version: 1.5, config: { name: 'Respond with result', parameters: { respondWith: 'json',
  responseBody: expr("{{ JSON.stringify((function (r) { return r.ok ? { ok: true, handoff_status: r.data.handoff_status, ai_paused: r.data.ai_paused, delivered: r.data.send } : { ok: false, error: r.error_code }; })($('Run staff action in database').first().json)) }}"),
  options: { responseCode: 200 } } } });

export default workflow('front-desk-staff-actions', 'Front Desk · staff-actions', { settings: { executionOrder: 'v1' } })
  .add(hook).to(validate)
  .to(isValid.onTrue(runAction.to(shouldSend.onTrue(sendCustomer.to(respondResult)).onFalse(respondResult))).onFalse(badRequest));
