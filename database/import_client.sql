begin;
-- Only authenticated MFA users, private entry points and owner-scoped empty-only gate.
-- Exact batch is kept in an independently encrypted migration package by the client.
create function pac_etf.preview_first_import(p_request_id uuid,p_ops jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); r jsonb; counts jsonb;
begin
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 begin
   r:=pac_etf.import_first(p_request_id,p_ops);
   select jsonb_build_object('months',count(*) filter(where x->>'type'='month'),'holdings',count(*) filter(where x->>'type'='holding'),'transactions',count(*) filter(where x->>'type'='transaction'),'archives',count(*) filter(where x->>'type'='legacy_archive')) into counts from jsonb_array_elements(p_ops) x;
   raise exception 'PAC_IMPORT_DRY_RUN' using errcode='P0002';
 exception when sqlstate 'P0002' then if sqlerrm<>'PAC_IMPORT_DRY_RUN' then raise;end if;
 end;
 return r||counts||jsonb_build_object('plan_hash',encode(sha256(convert_to(jsonb_build_object('request_id',p_request_id,'operations',p_ops)::text,'UTF8')),'hex'));
end $$;
revoke all on function pac_etf.preview_first_import(uuid,jsonb) from public,anon,authenticated;
grant execute on function pac_etf.preview_first_import(uuid,jsonb) to authenticated;
create function pac_etf.confirm_first_import(p_request_id uuid,p_ops jsonb,p_plan_hash text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner();
begin
 if p_plan_hash is distinct from encode(sha256(convert_to(jsonb_build_object('request_id',p_request_id,'operations',p_ops)::text,'UTF8')),'hex') then raise exception 'PAC_IMPORT_PLAN_CHANGED';end if;
 return pac_etf.import_first(p_request_id,p_ops);
end $$;
revoke all on function pac_etf.confirm_first_import(uuid,jsonb,text) from public,anon,authenticated;
grant execute on function pac_etf.confirm_first_import(uuid,jsonb,text) to authenticated;
create function public.pac_v2_import_preview(p_request_id uuid,p_ops jsonb) returns jsonb language sql security invoker set search_path='' as $$select pac_etf.preview_first_import(p_request_id,p_ops)$$;
create function public.pac_v2_import_confirm(p_request_id uuid,p_ops jsonb,p_plan_hash text) returns jsonb language sql security invoker set search_path='' as $$select pac_etf.confirm_first_import(p_request_id,p_ops,p_plan_hash)$$;
revoke all on function public.pac_v2_import_preview(uuid,jsonb),public.pac_v2_import_confirm(uuid,jsonb,text) from public,anon,authenticated;
grant execute on function public.pac_v2_import_preview(uuid,jsonb),public.pac_v2_import_confirm(uuid,jsonb,text) to authenticated;
commit;