-- Applied live during Phase 2 testing.
-- 1) reply_sent keeps 400 characters of the reply (dashboard feed + test evidence)
do $do$ declare d text := pg_get_functiondef('public.finish_message(bigint,text,text,text)'::regprocedure);
begin d := replace(d, 'left(coalesce(p_reply_preview, ''''), 140)', 'left(coalesce(p_reply_preview, ''''), 400)'); execute d; end $do$;
revoke execute on function public.finish_message(bigint,text,text,text) from public, anon, authenticated;

-- 2) Unknown answers: say so and OFFER a human; escalate only if the customer accepts or insists.
update public.agent_settings set rules = replace(rules,
'- the customer insists on an answer the data does not have → unknown_answer',
'- the data does not have the answer AND the customer accepted your offer to talk to staff (or insists) → unknown_answer. Never escalate an unknown question without first saying «ما عندي هالمعلومة» and asking «بتحب أحوّلك لموظف؟».')
where id = 1;

-- 3) Never infer gender from a name; neutral Arabic forms.
update public.agent_settings set rules = rules || E'\n\n# Addressing the customer\n- Never guess the customer''s gender from their name or photo. In Arabic use neutral polite forms: «حضرتك», or the plural («بتحبوا»، «تفضلوا»), unless the customer has told you how to address them.'
where id = 1 and position('# Addressing the customer' in rules) = 0;
