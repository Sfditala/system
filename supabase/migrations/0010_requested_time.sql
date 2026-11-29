-- check_availability: the 8 slots shown are spread over the day, so a free time the customer asked for
-- could be hidden. If the customer named a time, report exactly whether THAT time is free.
do $do$ declare d text := pg_get_functiondef('public.run_tool(bigint,text,jsonb,text,text)'::regprocedure);
begin
  if position('requested' in d) = 0 then
    d := replace(d,
      $q$else v_res := public.get_available_slots((v_svc -> 'data' ->> 'id')::uuid, v_date); end if;$q$,
      $q$else
          v_res := public.get_available_slots((v_svc -> 'data' ->> 'id')::uuid, v_date);
          if (v_res ->> 'ok')::boolean and coalesce(a ->> 'time', '') ~ '^\d{1,2}:\d{2}$' then
            v_res := jsonb_set(v_res, '{data,requested}', jsonb_build_object(
              'time', to_char((a ->> 'time')::time, 'HH24:MI'),
              'free', exists (select 1 from public._compute_slots((v_svc -> 'data' ->> 'id')::uuid, v_date) s
                              where s.slot_start = ((v_date + (a ->> 'time')::time) at time zone public._tz()))));
          end if;
        end if;$q$);
    execute d;
  end if;
end $do$;
revoke execute on function public.run_tool(bigint,text,jsonb,text,text) from public, anon, authenticated;

update public.agent_settings set rules = replace(rules,
  '3. check_availability(service_name, date) → offer only the times it returns',
  '3. check_availability(service_name, date, time) — pass time "HH:MM" when the customer named one. If data.requested.free is true, that time IS available: go on with it. Otherwise offer only the times it returns')
where id = 1;

update public.agent_settings set rules = replace(rules, E'# Tool use\n- Call one tool at a time and wait for its result before calling the next.', E'# Tool use\n- Call one tool at a time and wait for its result before calling the next.\n- Availability changes every minute: call check_availability again for every new day/time the customer asks about. Never answer availability from earlier results in the conversation.')
where id = 1 and position('Availability changes every minute' in rules) = 0;
