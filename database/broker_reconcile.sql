begin;
-- Explicit reconciliation; server derives new quantities from the trusted snapshot.
-- Each changed or missing instrument must have an explicit expected revision.
create function pac_etf.reconcile_broker(p_request_id uuid,p_snapshot_at timestamptz,p_choices jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); s jsonb; p jsonb; ch jsonb; h pac_etf.holdings%rowtype;
 v_isin text; qty numeric; avg numeric; ops jsonb:='[]'; body jsonb; seen text[]:=array[]::text[]; r jsonb;
 receipt pac_etf.write_receipts%rowtype; quote_request uuid;
begin
 if p_request_id is null or p_snapshot_at is null or jsonb_typeof(p_choices) is distinct from 'array' or jsonb_array_length(p_choices) not between 1 and 500 then raise exception 'PAC_INVALID_RECONCILIATION';end if;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 -- quote application has its own deterministic request UUID; both commits are atomic.
 quote_request:=md5(p_request_id::text||':quotes')::uuid;
 select * into receipt from pac_etf.write_receipts where owner_id=u and request_id=p_request_id;
 if found then
   if receipt.result->>'reconciliation_hash' is distinct from encode(sha256(convert_to(jsonb_build_object('snapshot',p_snapshot_at,'choices',p_choices)::text,'UTF8')),'hex') then raise exception 'PAC_REPLAY_MISMATCH';end if;
   return receipt.result;
 end if;
 select payload into s from pac_etf.broker_inbox where owner_id=u and snapshot_at=p_snapshot_at;
 if not found or exists(select 1 from pac_etf.broker_inbox where owner_id=u and snapshot_at>p_snapshot_at) then raise exception 'PAC_STALE_SNAPSHOT';end if;
 if not exists(select 1 from pac_etf.rule_revisions where owner_id=u and rule_type='settings') then raise exception 'PAC_IMPORT_REQUIRED';end if;
 for ch in select value from jsonb_array_elements(p_choices) loop
   v_isin:=ch->>'isin';
   if v_isin is null or v_isin !~ '^[A-Z]{2}[A-Z0-9]{9}[0-9]$' or v_isin=any(seen) then raise exception 'PAC_INVALID_CHOICE';end if;
   seen:=array_append(seen,v_isin);
   if (select count(*) from (select distinct on(holding_id) * from pac_etf.holdings where owner_id=u order by holding_id,revision desc) x where not x.archived and x.isin=v_isin and x.payload->>'manual' is distinct from 'true')>1 then raise exception 'PAC_DUPLICATE_LOCAL_POSITION';end if;
   select * into h from (select distinct on(holding_id) * from pac_etf.holdings where owner_id=u order by holding_id,revision desc) x where not x.archived and x.isin=v_isin and x.payload->>'manual' is distinct from 'true';
   select value into p from jsonb_array_elements(s->'positions') where value->>'isin'=v_isin;
   if p is null then
     if h.holding_id is null or ch->>'action' is distinct from 'archive' or ch->>'holding_id' is distinct from h.holding_id::text or ch->>'expected_revision' is distinct from h.revision::text then raise exception 'PAC_RECONCILIATION_STALE';end if;
     ops:=ops||jsonb_build_array(jsonb_build_object('type','holding','holding_id',h.holding_id,'expected_revision',h.revision,'operation_id',ch->>'operation_id','archived',true,'isin',v_isin,'quantity',0,'average_price',h.average_price,'payload',h.payload||jsonb_build_object('qty',0,'broker_snapshot_at',p_snapshot_at)));
   else
     qty:=(p->>'qty')::numeric;
     if qty is null or qty<=0 or qty>=1e18 or ch->>'action' is distinct from 'update' then raise exception 'PAC_INVALID_CHOICE';end if;
     if h.holding_id is not null then
       if ch->>'holding_id' is distinct from h.holding_id::text or ch->>'expected_revision' is distinct from h.revision::text or qty=h.quantity then raise exception 'PAC_RECONCILIATION_STALE';end if;
       body:=h.payload;
     else
       if ch->>'expected_revision' is distinct from '0' then raise exception 'PAC_RECONCILIATION_STALE';end if;
       body:=jsonb_build_object('name',p->>'name','manual',false);
     end if;
     -- Changed quantities require explicit reviewed PMC; never infer from FIFO or a quote.
     if jsonb_typeof(ch->'average_price') is distinct from 'number' then raise exception 'PAC_PMC_REQUIRED';end if;
     avg:=(ch->>'average_price')::numeric;
     if avg<0 or avg>=1e15 then raise exception 'PAC_INVALID_PMC';end if;
     ops:=ops||jsonb_build_array(jsonb_build_object('type','holding','holding_id',ch->>'holding_id','expected_revision',coalesce(h.revision,0),'operation_id',ch->>'operation_id','isin',v_isin,'quantity',qty,'average_price',avg,'payload',body||jsonb_build_object('qty',qty,'buyPrice',avg,'broker_snapshot_at',p_snapshot_at)));
   end if;
 end loop;
 r:=pac_etf.write_batch(p_request_id,ops);
 perform pac_etf.apply_broker_quotes(quote_request,p_snapshot_at);
 r:=r||jsonb_build_object('reconciliation_hash',encode(sha256(convert_to(jsonb_build_object('snapshot',p_snapshot_at,'choices',p_choices)::text,'UTF8')),'hex'));
 update pac_etf.write_receipts set result=r where owner_id=u and request_id=p_request_id;
 return r;
end $$;
revoke all on function pac_etf.reconcile_broker(uuid,timestamptz,jsonb) from public,anon,authenticated;
grant execute on function pac_etf.reconcile_broker(uuid,timestamptz,jsonb) to authenticated;
create function public.pac_v2_broker_reconcile(p_request_id uuid,p_snapshot_at timestamptz,p_choices jsonb) returns jsonb language sql security invoker set search_path='' as $$select pac_etf.reconcile_broker(p_request_id,p_snapshot_at,p_choices)$$;
revoke all on function public.pac_v2_broker_reconcile(uuid,timestamptz,jsonb) from public,anon,authenticated;
grant execute on function public.pac_v2_broker_reconcile(uuid,timestamptz,jsonb) to authenticated;
commit;