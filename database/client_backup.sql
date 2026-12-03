begin;
-- Invoker wrapper only; privileged export remains in the private PAC schema.
-- Return text, not JSON numbers parsed by JavaScript, preserving PostgreSQL precision.
create function public.pac_v2_export_text() returns text
language sql security invoker set search_path='' as $$
 select pac_etf.export_backup()::text
$$;
revoke all on function public.pac_v2_export_text() from public,anon,authenticated;
grant execute on function public.pac_v2_export_text() to authenticated;
commit;
