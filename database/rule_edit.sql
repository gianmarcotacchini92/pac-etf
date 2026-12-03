begin;
-- Revisioned rule editing. Preserve original payload and do not rewrite historic estimates.
create function pac_etf.save_rule(p_request_id uuid,p_operation_id uuid,p_rule text,p_expected integer,p_patch jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); previous jsonb; next_payload jsonb; v jsonb; lv jsonb; s numeric:=0; dd numeric; pct numeric; seen numeric[]:='{}'; budget numeric; target numeric; minimum numeric; ops jsonb; receipt pac_etf.write_receipts%rowtype;
begin
 if p_request_id is null or p_operation_id is null or p_expected is null or p_expected<1 or p_rule not in ('pac','crash','settings') or p_rule is null or jsonb_typeof(p_patch) is distinct from 'object' or octet_length(p_patch::text)>16000 then raise exception 'PAC_INVALID_RULE';end if;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 select payload into previous from pac_etf.rule_revisions where owner_id=u and rule_type=p_rule and revision=p_expected;
 if not found then raise exception 'PAC_RULE_NOT_FOUND';end if;
 if p_rule='pac' then
  if (select count(*) from jsonb_object_keys(p_patch))<>3 or exists(select 1 from jsonb_object_keys(p_patch) k where k not in ('budget','target','minInvest')) then raise exception 'PAC_INVALID_RULE';end if;
  foreach v in array array[p_patch->'budget',p_patch->'target',p_patch->'minInvest'] loop
   if jsonb_typeof(v) is distinct from 'number' or (v::text)::numeric<0 or (v::text)::numeric>=1e12 then raise exception 'PAC_INVALID_RULE';end if;
  end loop;
  budget:=(p_patch->>'budget')::numeric;target:=(p_patch->>'target')::numeric;minimum:=(p_patch->>'minInvest')::numeric;
  if minimum>budget then raise exception 'PAC_INVALID_RULE';end if;
  next_payload:=previous||jsonb_build_object('cfg',coalesce(previous->'cfg','{}'::jsonb)||p_patch);
 elsif p_rule='crash' then
  if (select count(*) from jsonb_object_keys(p_patch))<>1 or jsonb_typeof(p_patch->'crash') is distinct from 'array' then raise exception 'PAC_INVALID_RULE';end if;
  if jsonb_array_length(p_patch->'crash') not between 1 and 20 then raise exception 'PAC_INVALID_RULE';end if;
  for lv in select value from jsonb_array_elements(p_patch->'crash') loop
   if jsonb_typeof(lv) is distinct from 'object' or jsonb_typeof(lv->'dd') is distinct from 'number' or jsonb_typeof(lv->'pct') is distinct from 'number' then raise exception 'PAC_INVALID_RULE';end if;
   dd:=(lv->>'dd')::numeric;pct:=(lv->>'pct')::numeric;
   if dd>=0 or dd< -100 or pct<0 or pct>100 or dd=any(seen) then raise exception 'PAC_INVALID_RULE';end if;
   seen:=array_append(seen,dd);s:=s+pct;
  end loop;
  if abs(s-100)>=.01 then raise exception 'PAC_RESERVE_PERCENT_SUM';end if;
  next_payload:=previous||p_patch;
 else
  if (select count(*) from jsonb_object_keys(p_patch))<>3 or exists(select 1 from jsonb_object_keys(p_patch) k where k not in ('goal','projMonthly','projRate')) then raise exception 'PAC_INVALID_RULE';end if;
  foreach v in array array[p_patch->'goal',p_patch->'projMonthly',p_patch->'projRate'] loop
   if v is null or (jsonb_typeof(v)<>'null' and jsonb_typeof(v)<>'number') then raise exception 'PAC_INVALID_RULE';end if;
  end loop;
  if coalesce((p_patch->>'goal')::numeric,1)<=0 or coalesce((p_patch->>'goal')::numeric,0)>=1e15 or coalesce((p_patch->>'projMonthly')::numeric,0)<0 or coalesce((p_patch->>'projMonthly')::numeric,0)>=1e12 or coalesce((p_patch->>'projRate')::numeric,5)<= -100 or coalesce((p_patch->>'projRate')::numeric,5)>1000 then raise exception 'PAC_INVALID_RULE';end if;
  next_payload:=previous||p_patch;
 end if;
 ops:=jsonb_build_array(jsonb_build_object('type','rule','rule_type',p_rule,'expected_revision',p_expected,'operation_id',p_operation_id,'payload',next_payload));
 select * into receipt from pac_etf.write_receipts where owner_id=u and request_id=p_request_id;
 if found then
  if receipt.operations is distinct from ops then raise exception 'PAC_REPLAY_MISMATCH';end if;
  return receipt.result;
 end if;
 if p_rule='pac' and next_payload is distinct from previous and exists(select 1 from (select distinct on(month) archived,payload from pac_etf.monthly_history where owner_id=u order by month,revision desc) x where not x.archived and x.payload->'real' is distinct from 'true'::jsonb) then raise exception 'PAC_HISTORIC_ESTIMATES_REQUIRE_RECONCILIATION';end if;
 return pac_etf.write_batch(p_request_id,ops);
end $$;
revoke all on function pac_etf.save_rule(uuid,uuid,text,integer,jsonb) from public,anon,authenticated;
grant execute on function pac_etf.save_rule(uuid,uuid,text,integer,jsonb) to authenticated;
create function public.pac_v2_save_rule(p_request_id uuid,p_operation_id uuid,p_rule text,p_expected integer,p_patch jsonb) returns jsonb language sql security invoker set search_path='' as $$select pac_etf.save_rule(p_request_id,p_operation_id,p_rule,p_expected,p_patch)$$;
revoke all on function public.pac_v2_save_rule(uuid,uuid,text,integer,jsonb) from public,anon,authenticated;
grant execute on function public.pac_v2_save_rule(uuid,uuid,text,integer,jsonb) to authenticated;
commit;