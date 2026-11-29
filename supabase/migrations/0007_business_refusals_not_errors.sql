-- A refused write (NOT_FOUND, TOO_LATE, INVALID_PHONE…) is a business rule doing its job, not a system error:
-- log it as guard_blocked so the dashboard keeps "error" for real failures.
do $do$ declare d text := pg_get_functiondef('public.run_tool(bigint,text,jsonb,text,text)'::regprocedure);
begin d := replace(d, $q$in ('SLOT_TAKEN', 'INVALID_SLOT') then 'availability_checked' else 'error' end;$q$, $q$in ('SLOT_TAKEN', 'INVALID_SLOT') then 'availability_checked' else 'guard_blocked' end;$q$); execute d; end $do$;
revoke execute on function public.run_tool(bigint,text,jsonb,text,text) from public, anon, authenticated;
