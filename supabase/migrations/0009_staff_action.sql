-- Staff actions from the dashboard (via the n8n staff-actions webhook, protected by a secret header).
-- The dashboard sends a handoff_id, never a chat_id: the customer is resolved here from the ticket.
create or replace function public.staff_action(p_action text, p_handoff_id uuid, p_text text, p_staff text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_h public.handoffs; v_c public.customers; v_text text := btrim(coalesce(p_text, ''));
  v_staff text := left(coalesce(nullif(btrim(p_staff), ''), 'staff'), 60); v_msg text; v_res jsonb;
begin
  if p_action not in ('reply', 'resolve') then return public._err('INVALID_ACTION', 'action must be reply or resolve'); end if;
  if p_handoff_id is null then return public._err('INVALID_INPUT', 'handoff_id required'); end if;
  select * into v_h from handoffs where id = p_handoff_id;
  if not found then return public._err('NOT_FOUND', 'Unknown handoff'); end if;
  select * into v_c from customers where id = v_h.customer_id;

  if p_action = 'reply' then
    if char_length(v_text) < 1 or char_length(v_text) > 1000 then return public._err('INVALID_TEXT', 'text must be 1-1000 characters'); end if;
    if v_h.status <> 'open' then return public._err('NOT_OPEN', 'This ticket is already resolved'); end if;
    v_msg := v_text;
    perform public.log_event(v_c.telegram_chat_id, 'reply_sent', jsonb_build_object('by', 'staff', 'staff', v_staff, 'preview', left(v_text, 200)), null, 'staff');
  else
    v_res := public.resolve_handoff(p_handoff_id, v_staff);
    v_msg := case when v_text <> '' then v_text || E'\n\n' else '' end
             || 'تم إغلاق طلبكم عند الفريق ✅ المساعد الآلي رجع جاهز يساعدكم بأي وقت.';
    perform public.log_event(v_c.telegram_chat_id, 'reply_sent', jsonb_build_object('by', 'staff', 'staff', v_staff, 'resolved', true, 'preview', left(v_msg, 200)), null, 'staff');
  end if;

  return public._ok(jsonb_build_object('chat_id', v_c.telegram_chat_id, 'send', not v_c.is_sample, 'message', v_msg,
    'handoff_status', (select status from handoffs where id = p_handoff_id), 'ai_paused', (select ai_paused from customers where id = v_c.id)));
end $$;
revoke execute on function public.staff_action(text, uuid, text, text) from public, anon, authenticated;
grant execute on function public.staff_action(text, uuid, text, text) to service_role;
