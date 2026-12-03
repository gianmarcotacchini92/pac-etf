begin;
insert into auth.users(id) values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","role":"authenticated","aal":"aal2"}',true);
select pac_etf.write_batch('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1','[{"type":"holding","holding_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2","expected_revision":0,"operation_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3","isin":"IE00B4ND3602","quantity":2,"average_price":40,"payload":{"name":"Synthetic"}},{"type":"rule","rule_type":"settings","expected_revision":0,"operation_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb4","payload":{}},{"type":"month","month":"2024-01-01","expected_revision":0,"operation_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb5","observed":100,"payload":{}}]');
insert into pac_etf.broker_inbox(owner_id,snapshot_at,payload) values(auth.uid(),'2024-02-01T10:00:00Z','{"asOf":"2024-02-01T10:00:00Z","total":107,"positions":[{"isin":"IE00B4ND3602","qty":2,"name":"Synthetic"}],"prices":[{"isin":"IE00B4ND3602","currency":"EUR","price":50,"timestampUtc":"2024-02-01T10:00:00Z"}]}');
set local role authenticated;
do $$ declare r jsonb;begin
 r:=public.pac_v2_broker_apply('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb6','2024-02-01T10:00:00Z');
 if r->>'accepted'<>'2' or (select total_eur from pac_etf.portfolio_snapshots where source='scalable')<>100 or (select count(*) from pac_etf.monthly_history)<>1 or (select quantity from pac_etf.holdings)<>2 then raise exception 'FAIL sync';end if;
 if public.pac_v2_broker_apply('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb6','2024-02-01T10:00:00Z')<>r then raise exception 'FAIL replay';end if;
end $$;
reset role;
insert into pac_etf.broker_inbox(owner_id,snapshot_at,payload) values(auth.uid(),'2024-02-02T10:00:00Z','{"asOf":"2024-02-02T10:00:00Z","total":150,"positions":[{"isin":"IE00B4ND3602","qty":3,"name":"Synthetic"}],"prices":[{"isin":"IE00B4ND3602","currency":"EUR","price":50,"timestampUtc":"2024-02-02T10:00:00Z"}]}');
set local role authenticated;
do $$ begin begin perform public.pac_v2_broker_apply('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb7','2024-02-02T10:00:00Z');raise exception 'FAIL mismatch';exception when others then if sqlerrm<>'PAC_QUANTITY_RECONCILIATION_REQUIRED' then raise;end if;end;end $$;
reset role;
select 'PASS: broker holdings-only valuation, exact replay, mismatch blocked, history unchanged' as result,has_function_privilege('anon','public.pac_v2_broker_apply(uuid,timestamptz)','EXECUTE') as anon_execute;
rollback;