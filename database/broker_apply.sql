begin;
-- Apply only matching, complete holdings-only snapshots; never change quantities or history.
create function pac_etf.apply_broker_quotes(p_request_id uuid,p_snapshot_at timestamptz) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); s jsonb; q jsonb; p jsonb; h record; total numeric:=0;
 pos jsonb; prices jsonb; ops jsonb:='[]'; latest timestamptz; price numeric; qty numeric; v_isin text; quote_at timestamptz;
begin
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 select payload into s from pac_etf.broker_inbox where owner_id=u and snapshot_at=p_snapshot_at;
 if not found or p_snapshot_at is null then raise exception 'PAC_SNAPSHOT_NOT_FOUND';end if;
 if exists(select 1 from pac_etf.broker_inbox where owner_id=u and snapshot_at>p_snapshot_at) or exists(select 1 from pac_etf.portfolio_snapshots where owner_id=u and source='scalable' and snapshot_at>p_snapshot_at) then raise exception 'PAC_STALE_SNAPSHOT';end if;
 if p_snapshot_at>now()+interval '5 minutes' then raise exception 'PAC_FUTURE_SNAPSHOT';end if;
 if not exists(select 1 from pac_etf.rule_revisions where owner_id=u and rule_type='settings') then raise exception 'PAC_IMPORT_REQUIRED';end if;
 pos:=s->'positions';prices:=s->'prices';
 if jsonb_typeof(pos) is distinct from 'array' or jsonb_typeof(prices) is distinct from 'array' then raise exception 'PAC_INVALID_SNAPSHOT';end if;
 if jsonb_array_length(pos) not between 1 and 500 or jsonb_array_length(prices)<>jsonb_array_length(pos) then raise exception 'PAC_INCOMPLETE_SNAPSHOT';end if;
 if (select count(distinct x->>'isin') from jsonb_array_elements(pos) x)<>jsonb_array_length(pos) or (select count(distinct x->>'isin') from jsonb_array_elements(prices) x)<>jsonb_array_length(prices) then raise exception 'PAC_DUPLICATE_ISIN';end if;
 for p in select value from jsonb_array_elements(pos) loop
   v_isin:=p->>'isin';qty:=(p->>'qty')::numeric;
   if v_isin is null or v_isin !~ '^[A-Z]{2}[A-Z0-9]{9}[0-9]$' or qty is null or qty<=0 or qty>=1e18 then raise exception 'PAC_INVALID_POSITION';end if;
   select count(*) as n,min(x.quantity) as quantity into h from (select distinct on(holding_id) * from pac_etf.holdings where owner_id=u order by holding_id,revision desc) x where not x.archived and x.isin=v_isin and x.payload->>'manual' is distinct from 'true' and x.quantity>0;
   if h.n<>1 or h.quantity is distinct from qty then raise exception 'PAC_QUANTITY_RECONCILIATION_REQUIRED';end if;
   select value into q from jsonb_array_elements(prices) where value->>'isin'=v_isin;
   if not found or q->>'currency' is distinct from 'EUR' then raise exception 'PAC_INCOMPLETE_SNAPSHOT';end if;
   price:=(q->>'price')::numeric;quote_at:=(q->>'timestampUtc')::timestamptz;
   if price is null or price<=0 or price>=1e15 or quote_at is null or quote_at>p_snapshot_at then raise exception 'PAC_INVALID_QUOTE';end if;
   select max(quoted_at) into latest from pac_etf.quotes x where x.owner_id=u and x.isin=p->>'isin' and x.currency='EUR';
   if latest>quote_at then raise exception 'PAC_STALE_QUOTE';end if;
   total:=total+qty*price;
   ops:=ops||jsonb_build_array(jsonb_build_object('type','quote','isin',v_isin,'currency','EUR','quoted_at',quote_at,'price',price));
 end loop;
 if (select count(*) from (select distinct on(holding_id) * from pac_etf.holdings where owner_id=u order by holding_id,revision desc) x where not x.archived and x.payload->>'manual' is distinct from 'true' and x.quantity>0)<>jsonb_array_length(pos) then raise exception 'PAC_QUANTITY_RECONCILIATION_REQUIRED';end if;
 ops:=ops||jsonb_build_array(jsonb_build_object('type','snapshot','source','scalable','snapshot_at',p_snapshot_at,'total_eur',round(total,2),'payload',jsonb_build_object('scope','holdings_only','positions',pos,'reported_total',s->'total')));
 return pac_etf.write_batch(p_request_id,ops);
end $$;
revoke all on function pac_etf.apply_broker_quotes(uuid,timestamptz) from public,anon,authenticated;
grant execute on function pac_etf.apply_broker_quotes(uuid,timestamptz) to authenticated;
create function public.pac_v2_broker_apply(p_request_id uuid,p_snapshot_at timestamptz) returns jsonb
language sql security invoker set search_path='' as $$select pac_etf.apply_broker_quotes(p_request_id,p_snapshot_at)$$;
revoke all on function public.pac_v2_broker_apply(uuid,timestamptz) from public,anon,authenticated;
grant execute on function public.pac_v2_broker_apply(uuid,timestamptz) to authenticated;
commit;