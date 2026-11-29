import { workflow, node, trigger, expr } from '@n8n/workflow-sdk';

const onError = trigger({
  type: 'n8n-nodes-base.errorTrigger',
  version: 1,
  config: { name: 'When a workflow fails', parameters: {} },
  output: [{ execution: { id: '123', url: 'https://x/execution/123', error: { message: 'Boom', stack: '' }, lastNodeExecuted: 'AI Agent', mode: 'trigger' }, workflow: { id: 'abc', name: 'front-desk' } }]
});

const formatAlert = node({
  type: 'n8n-nodes-base.code',
  version: 2,
  config: {
    name: 'Format alert',
    parameters: {
      jsCode: "// Config: the staff chat that receives alerts\nconst STAFF_CHAT_ID = '1823421355';\nconst e = $input.first().json;\nconst esc = (s) => String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');\nconst msg = String(e.execution?.error?.message || e.trigger?.error?.message || 'Unknown error').slice(0, 300);\nconst text = `🚨 <b>خطأ في النظام</b>\\nWorkflow: <b>${esc(e.workflow?.name)}</b>\\nNode: ${esc(e.execution?.lastNodeExecuted || '-')}\\nError: <code>${esc(msg)}</code>\\nExecution: ${esc(e.execution?.id || '-')}${e.execution?.url ? `\\n${esc(e.execution.url)}` : ''}`;\nreturn [{ json: { chat_id: STAFF_CHAT_ID, text } }];"
    }
  },
  output: [{ chat_id: '1823421355', text: 'alert' }]
});

const sendAlert = node({
  type: 'n8n-nodes-base.telegram',
  version: 1.2,
  config: {
    name: 'Alert staff chat',
    parameters: {
      resource: 'message', operation: 'sendMessage',
      chatId: expr('{{ $json.chat_id }}'),
      text: expr('{{ $json.text }}'),
      additionalFields: { appendAttribution: false, parse_mode: 'HTML', disable_web_page_preview: true }
    },
    credentials: { telegramApi: { id: '54nCumo4HrumQjpI', name: 'System Bot' } }
  },
  output: [{ ok: true }]
});

export default workflow('front-desk-error-alerts', 'Front Desk · error-alerts', { settings: { executionOrder: 'v1' } })
  .add(onError)
  .to(formatAlert)
  .to(sendAlert);
