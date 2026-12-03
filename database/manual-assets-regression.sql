begin;
select set_config('request.jwt.claims','{"sub":"a1b23456-1234-4234-8234-123456789abc","role":"authenticated","aal":"aal1"}',true);
select pac_etf.write_batch('a1b23456-1234-4234-8234-123456789ab1','[{"type":"rule","rule_type":"settings","expected_revision":0,"operation_id":"a1b23456-1234-4234-8234-123456789ab2","payload":{}},{"type":"holding","holding_id":"a1b23456-1234-4234-8234-123456789ab3","expected_revision":0,"operation_id":"a1b23456-1234-4234-8234-123456789ab4","isin":"IE00B4ND3602","quantity":2,"average_price":40,"payload":{"name":"Synthetic broker"}},{"type":"transaction","source":"scalable","external_id":"synthetic-1","occurred_at":"2024-01-01T10:00:00Z","payload":{"type":"BUY","amount":100}}]');
set local role authenticated;
do $$ declare r jsonb;begin
 r:=public.pac_v2_save_manual_asset('a1b23456-1234-4234-8234-123456789ab5','a1b23456-1234-4234-8234-123456789ab6','a1b23456-1234-4234-8234-123456789ab7',0,false,'{"name":"Synthetic","quantity":"2","average_price":"45","price":"50"}');
 if r->>'accepted'<>'1' then raise exception 'FAIL manual add';end if;
 if public.pac_v2_save_manual_asset('a1b23456-1234-4234-8234-123456789ab5','a1b23456-1234-4234-8234-123456789ab6','a1b23456-1234-4234-8234-123456789ab7',0,false,'{"name":"Synthetic","quantity":"2","average_price":"45","price":"50"}')<>r then raise exception 'FAIL replay';end if;
 perform public.pac_v2_save_manual_asset('a1b23456-1234-4234-8234-123456789ab8','a1b23456-1234-4234-8234-123456789ab9','a1b23456-1234-4234-8234-123456789ab7',1,false,'{"name":"Synthetic","quantity":"2","average_price":"45","price":"60"}');
 begin perform public.pac_v2_save_manual_asset('a1b23456-1234-4234-8234-123456789ac0','a1b23456-1234-4234-8234-123456789ac1','a1b23456-1234-4234-8234-123456789ab3',1,true,'{}');raise exception 'FAIL broker edit';exception when others then if sqlerrm<>'PAC_MANUAL_ASSET_REQUIRED' then raise;end if;end;
 perform public.pac_v2_save_manual_asset('a1b23456-1234-4234-8234-123456789ac2','a1b23456-1234-4234-8234-123456789ac3','a1b23456-1234-4234-8234-123456789ab7',2,true,'{}');
 if (select count(*) from pac_etf.holdings where holding_id='a1b23456-1234-4234-8234-123456789ab7')<>3 then raise exception 'FAIL revisions';end if;
 if public.pac_v2_transactions(0,50)->>'total'<>'1' or public.pac_v2_transactions(0,50)->'items'->0->>'external_id'<>'synthetic-1' then raise exception 'FAIL transactions';end if;
end $$;
select set_config('request.jwt.claims','{"sub":"a1b23456-1234-4234-8234-123456789abd","role":"authenticated","aal":"aal1"}',true);
do $$ begin if public.pac_v2_transactions(0,50)->>'total'<>'0' or (select count(*) from pac_etf.holdings)<>0 then raise exception 'FAIL isolation';end if;end $$;
reset role;select 'PASS: asset add/edit/archive, idempotency, broker isolation, movement listing and owner isolation' as result,has_function_privilege('anon','public.pac_v2_transactions(integer,integer)','EXECUTE') as anon_execute;
rollback;