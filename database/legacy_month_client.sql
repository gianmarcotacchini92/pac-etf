begin;
create function pac_etf.save_legacy_month(p_request_id uuid,p_operation_id uuid,p_month date,p_expected integer,p_values jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); prior jsonb:='{}'; body jsonb; k text; v text; n numeric; obs numeric; action text; label text; oldobs numeric;
begin
 if p_month is null or extract(day from p_month)<>1 or p_month<date '1900-01-01' or p_month>date '2199-12-01' or p_expected is null or p_expected<0 or p_operation_id is null or p_request_id is null then raise exception 'PAC_INVALID_MONTH';end if;
 if jsonb_typeof(p_values) is distinct from 'object' then raise exception 'PAC_INVALID_MONTH_FIELDS';end if;
 action:=p_values->>'action';
 if action is null or action not in ('automatic','real','archive') then raise exception 'PAC_INVALID_MONTH_ACTION';end if;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 if not exists(select 1 from pac_etf.rule_revisions where owner_id=u and rule_type='settings') or not exists(select 1 from pac_etf.rule_revisions where owner_id=u and rule_type='pac') then raise exception 'PAC_IMPORT_REQUIRED';end if;
 if p_expected>0 then
   select payload,observed into prior,oldobs from pac_etf.monthly_history where owner_id=u and month=p_month and revision=p_expected and not archived;
   if not found then raise exception 'PAC_STALE_REVISION' using errcode='40001';end if;
 end if;
 if action='archive' then
   if p_expected=0 or p_values<>jsonb_build_object('action','archive') then raise exception 'PAC_INVALID_MONTH_ACTION';end if;
   body:=prior;obs:=oldobs;
 else
   if p_values-'action'-'label'-'observed'-'rInvest'-'rToLiq'-'rFromLiq'-'rDeposit'<>'{}'::jsonb then raise exception 'PAC_INVALID_MONTH_FIELDS';end if;
   label:=p_values->>'label';
   if jsonb_typeof(p_values->'label') is distinct from 'string' or length(btrim(label)) not between 1 and 120 then raise exception 'PAC_INVALID_MONTH_LABEL';end if;
   if jsonb_typeof(p_values->'observed') is distinct from 'string' or (p_values->>'observed') !~ '^-?[0-9]{1,14}([.][0-9]{1,2})?$' then raise exception 'PAC_INVALID_MONTH_AMOUNT';end if;
   obs:=(p_values->>'observed')::numeric;
   body:=(prior-'real'-'rInvest'-'rToLiq'-'rFromLiq'-'rDeposit')||jsonb_build_object('label',label,'observed',obs);
   if action='real' then
     foreach k in array array['rInvest','rToLiq','rFromLiq','rDeposit'] loop
       v:=p_values->>k;
       if k='rDeposit' and (v is null or v='') then continue;end if;
       if jsonb_typeof(p_values->k) is distinct from 'string' or v !~ '^-?[0-9]{1,14}([.][0-9]{1,2})?$' then raise exception 'PAC_INVALID_MONTH_AMOUNT';end if;
       n:=v::numeric;
       if k in ('rInvest','rToLiq','rFromLiq') and n<0 then raise exception 'PAC_INVALID_MONTH_AMOUNT';end if;
       body:=body||jsonb_build_object(k,n);
     end loop;
     body:=body||jsonb_build_object('real',true);
   elsif p_values ?| array['rInvest','rToLiq','rFromLiq','rDeposit'] then raise exception 'PAC_INVALID_MONTH_FIELDS';end if;
 end if;
 return pac_etf.write_batch(p_request_id,jsonb_build_array(jsonb_build_object('type','month','month',p_month,'expected_revision',p_expected,'operation_id',p_operation_id,'observed',obs,'archived',action='archive','payload',body)));
end $$;
revoke all on function pac_etf.save_legacy_month(uuid,uuid,date,integer,jsonb) from public,anon,authenticated;
grant execute on function pac_etf.save_legacy_month(uuid,uuid,date,integer,jsonb) to authenticated;
create function public.pac_v2_save_legacy_month(p_request_id uuid,p_operation_id uuid,p_month date,p_expected integer,p_values jsonb) returns jsonb
language sql security invoker set search_path='' as $$select pac_etf.save_legacy_month(p_request_id,p_operation_id,p_month,p_expected,p_values)$$;
revoke all on function public.pac_v2_save_legacy_month(uuid,uuid,date,integer,jsonb) from public,anon,authenticated;
grant execute on function public.pac_v2_save_legacy_month(uuid,uuid,date,integer,jsonb) to authenticated;
commit;
