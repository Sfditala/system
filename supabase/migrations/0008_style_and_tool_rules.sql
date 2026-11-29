-- Applied live during Phase 2 testing (Gemini 3 Flash).
-- Style rules first and strict (gender-neutral Arabic, max one emoji — the emoji cap is ALSO enforced in the workflow code).
update public.agent_settings set rules =
E'# Style (strict, every reply)\n- Gender-neutral Arabic ALWAYS. You do not know the customer\'s gender: never use feminine or masculine singular forms like «تكرمي، بتحبي، تفضلي، تكرم، تفضل». Use «حضرتك» or plural forms: «تكرموا، بتحبوا، تفضلوا، أهلاً وسهلاً».\n- At most ONE emoji per reply (zero is fine). Short: 1–4 lines.\n\n'
|| regexp_replace(rules, E'\\n\\n# Addressing the customer\\n.*$', '')
where id = 1 and position('# Style (strict' in rules) = 0;

-- One tool call at a time (Gemini 3 thought signatures + LangChain are fragile with parallel calls).
update public.agent_settings set rules = replace(rules, '# Facts come only from tools', E'# Tool use\n- Call one tool at a time and wait for its result before calling the next.\n\n# Facts come only from tools')
where id = 1 and position('# Tool use' in rules) = 0;

-- Staff summaries are gender-neutral too.
update public.agent_settings set rules = replace(rules, 'summary = 3 short Arabic lines for staff: who, what they want, what was tried.', 'summary = 3 short Arabic lines for staff: who, what they want, what was tried. Gender-neutral here too: write «العميل» + the name, never «الزبونة/الزبون».')
where id = 1 and position('never «الزبونة' in rules) = 0;
