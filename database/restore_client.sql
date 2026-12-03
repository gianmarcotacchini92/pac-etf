begin;
-- Dry-run is rolled back inside a subtransaction; all writes use existing owner lock.
create function pac_etf.preview_restore_text(p_text text) returns jsonb
language plpgsql security invoker set search_path='' as $$
declare report jsonb; current_hash text; incoming_hash text;
begin
 if p_text is null or octet_length(p_text)>12000000 then raise exception 'PAC_INVALID_BACKUP';end if;
 current_hash:=encode(sha256(convert_to(pac_etf.export_backup()::text,'UTF8')),'hex');
 incoming_hash:=encode(sha256(convert_to(p_text,'UTF8')),'hex');
 begin
   report:=pac_etf.restore_backup(p_text::jsonb);
   raise exception 'PAC_DRY_RUN_ROLLBACK' using errcode='P0002';
 exception when sqlstate 'P0002' then
   if sqlerrm<>'PAC_DRY_RUN_ROLLBACK' then raise;end if;
 end;
 return report||jsonb_build_object('current_hash',current_hash,'incoming_hash',incoming_hash);
end $$;
revoke all on function pac_etf.preview_restore_text(text) from public,anon,authenticated;
grant execute on function pac_etf.preview_restore_text(text) to authenticated;

create function pac_etf.confirm_restore_text(p_text text,p_current_hash text,p_incoming_hash text) returns jsonb
language plpgsql security invoker set search_path='' as $$
begin
 if p_text is null or octet_length(p_text)>12000000 then raise exception 'PAC_INVALID_BACKUP';end if;
 if encode(sha256(convert_to(pac_etf.export_backup()::text,'UTF8')),'hex') is distinct from p_current_hash then raise exception 'PAC_RESTORE_STALE' using errcode='40001';end if;
 if encode(sha256(convert_to(p_text,'UTF8')),'hex') is distinct from p_incoming_hash then raise exception 'PAC_RESTORE_CHANGED';end if;
 return pac_etf.restore_backup(p_text::jsonb);
end $$;
revoke all on function pac_etf.confirm_restore_text(text,text,text) from public,anon,authenticated;
grant execute on function pac_etf.confirm_restore_text(text,text,text) to authenticated;
create function public.pac_v2_restore_preview(p_text text) returns jsonb language sql security invoker set search_path='' as $$select pac_etf.preview_restore_text(p_text)$$;
create function public.pac_v2_restore_confirm(p_text text,p_current_hash text,p_incoming_hash text) returns jsonb language sql security invoker set search_path='' as $$select pac_etf.confirm_restore_text(p_text,p_current_hash,p_incoming_hash)$$;
revoke all on function public.pac_v2_restore_preview(text),public.pac_v2_restore_confirm(text,text,text) from public,anon,authenticated;
grant execute on function public.pac_v2_restore_preview(text),public.pac_v2_restore_confirm(text,text,text) to authenticated;
commit;