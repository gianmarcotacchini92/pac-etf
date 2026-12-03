begin;
-- Explicit monthly entry; retain all unknown legacy fields and previous revisions.
create function pac_etf.save_month(p_request_id uuid,p_operation_id uuid,p_month date,p_expected integer,p_values jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); prior jsonb:='{}'; body jsonb; k text; v text; n numeric;
begin
 if p_month is null or extract(day from p_month)<>1 or p_month<date '1900-01-01' or p_month>date '2199-12-01' or p_expected is null or p_expected<0 or p_operation_id is null or p_request_id is null then raise exception 'PAC_INVALID_MONTH';end if;
 if jsonb_typeof(p_values) is distinct from 'object' or (select count(*) from jsonb_object_keys(p_values))<>5 then raise exception 'PAC_INVALID_MONTH_FIELDS';end if;
 foreach k in array array['observed','rInvest','rToLiq','rFromLiq','rDeposit'] loop
   if jsonb_typeof(p_values->k) is distinct from 'string' then raise exception 'PAC_INVALID_MONTH_AMOUNT';end if;
   v:=p_values->>k;
   if v !~ '^-?[0-9]{1,14}(\.[0-9]{1,2})?$' then raise exception 'PAC_INVALID_MONTH_AMOUNT';end if;
   n:=v::numeric;
   if k in ('rInvest','rToLiq','rFromLiq') and n<0 then raise exception 'PAC_INVALID_MONTH_AMOUNT';end if;
 end loop;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 if not exists(select 1 from pac_etf.rule_revisions where owner_id=u and rule_type='settings') or not exists(select 1 from pac_etf.rule_revisions where owner_id=u and rule_type='pac') then raise exception 'PAC_IMPORT_REQUIRED';end if;
 if p_expected>0 then
   select payload into prior from pac_etf.monthly_history where owner_id=u and month=p_month and revision=p_expected and not archived;
   if not found then raise exception 'PAC_STALE_REVISION' using errcode='40001';end if;
 end if;
 body:=prior||jsonb_build_object('label',coalesce(prior->>'label',to_char(p_month,'YYYY-MM')),'real',true,'observed',(p_values->>'observed')::numeric,'rInvest',(p_values->>'rInvest')::numeric,'rToLiq',(p_values->>'rToLiq')::numeric,'rFromLiq',(p_values->>'rFromLiq')::numeric,'rDeposit',(p_values->>'rDeposit')::numeric);
 return pac_etf.write_batch(p_request_id,jsonb_build_array(jsonb_build_object('type','month','month',p_month,'expected_revision',p_expected,'operation_id',p_operation_id,'observed',(p_values->>'observed')::numeric,'payload',body)));
end $$;
revoke all on function pac_etf.save_month(uuid,uuid,date,integer,jsonb) from public,anon,authenticated;
grant execute on function pac_etf.save_month(uuid,uuid,date,integer,jsonb) to authenticated;
create function public.pac_v2_save_month(p_request_id uuid,p_operation_id uuid,p_month date,p_expected integer,p_values jsonb) returns jsonb
language sql security invoker set search_path='' as $$select pac_etf.save_month(p_request_id,p_operation_id,p_month,p_expected,p_values)$$;
revoke all on function public.pac_v2_save_month(uuid,uuid,date,integer,jsonb) from public,anon,authenticated;
grant execute on function public.pac_v2_save_month(uuid,uuid,date,integer,jsonb) to authenticated;
create function public.pac_v2_month_revisions(p_month date) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'PAC_MFA_REQUIRED' using errcode='42501';end if;
 return (select coalesce(jsonb_agg(to_jsonb(x) order by revision desc),'[]'::jsonb) from pac_etf.monthly_history x where owner_id=u and month=p_month);
end $$;
revoke all on function public.pac_v2_month_revisions(date) from public,anon,authenticated;
grant execute on function public.pac_v2_month_revisions(date) to authenticated;
commit;