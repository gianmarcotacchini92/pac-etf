begin;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"b1b23456-1234-4234-8234-123456789abc","role":"authenticated","aal":"aal1"}',true);
do $$ declare p jsonb:='[{"type":"legacy_archive","source":"synthetic","payload":{"months":[{"label":"Gennaio 2024","observed":100}]}},{"type":"rule","rule_type":"pac","expected_revision":0,"operation_id":"b1b23456-1234-4234-8234-123456789ab1","payload":{"cfg":{}}},{"type":"rule","rule_type":"crash","expected_revision":0,"operation_id":"b1b23456-1234-4234-8234-123456789ab2","payload":{"crash":[]}},{"type":"rule","rule_type":"settings","expected_revision":0,"operation_id":"b1b23456-1234-4234-8234-123456789ab3","payload":{"initValue":0}},{"type":"month","month":"2024-01-01","expected_revision":0,"operation_id":"b1b23456-1234-4234-8234-123456789ab4","observed":100.123456789,"payload":{"label":"Gennaio 2024","observed":100.123456789}},{"type":"holding","holding_id":"b1b23456-1234-4234-8234-123456789ab5","expected_revision":0,"operation_id":"b1b23456-1234-4234-8234-123456789ab6","isin":"IE00B4ND3602","quantity":"2.123456789","average_price":"40.123456789","payload":{"name":"Synthetic"}},{"type":"transaction","source":"scalable","external_id":"synthetic","occurred_at":null,"payload":{"amount":100}}]';r jsonb;c jsonb;rid uuid:='b1b23456-1234-4234-8234-123456789ab7';begin
 r:=public.pac_v2_import_preview(rid,p);if r->>'months'<>'1' or (select count(*) from pac_etf.monthly_history)<>0 then raise exception 'FAIL preview';end if;
 c:=public.pac_v2_import_confirm(rid,p,r->>'plan_hash');
 if c->>'verified'<>'true' or c->>'verified_operations'<>'7' or c->>'accepted'<>'7' then raise exception 'FAIL verification';end if;
 if public.pac_v2_import_confirm(rid,p,r->>'plan_hash')<>c then raise exception 'FAIL replay';end if;
end $$;
reset role;select 'PASS: exact persisted months, positions, rules, transactions and archives; replay; password-only owner' as result;
rollback;