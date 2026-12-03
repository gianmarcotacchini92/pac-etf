begin;
select set_config('request.jwt.claims','{"sub":"aaaa1111-1111-4111-8111-111111111111","role":"authenticated","aal":"aal2"}',true);
select pac_etf.write_batch('aaaa1111-1111-4111-8111-111111111112','[{"type":"rule","rule_type":"settings","expected_revision":0,"operation_id":"aaaa1111-1111-4111-8111-111111111113","payload":{"initValue":100}},{"type":"rule","rule_type":"pac","expected_revision":0,"operation_id":"aaaa1111-1111-4111-8111-111111111114","payload":{"cfg":{}}},{"type":"month","month":"2024-01-01","expected_revision":0,"operation_id":"aaaa1111-1111-4111-8111-111111111115","observed":100,"payload":{"label":"Jan","legacyExtra":"keep"}}]');
set local role authenticated;
do $$ declare v jsonb:='{"observed":"120.50","rInvest":"10","rToLiq":"0","rFromLiq":"0","rDeposit":"10"}';r jsonb;begin
 r:=public.pac_v2_save_month('aaaa1111-1111-4111-8111-111111111116','aaaa1111-1111-4111-8111-111111111117','2024-01-01',1,v);
 if public.pac_v2_save_month('aaaa1111-1111-4111-8111-111111111116','aaaa1111-1111-4111-8111-111111111117','2024-01-01',1,v)<>r then raise exception 'FAIL replay';end if;
 if jsonb_array_length(public.pac_v2_month_revisions('2024-01-01'))<>2 or public.pac_v2_month_revisions('2024-01-01')->0->'payload'->>'legacyExtra'<>'keep' then raise exception 'FAIL preserve';end if;
 begin perform public.pac_v2_save_month('aaaa1111-1111-4111-8111-111111111118','aaaa1111-1111-4111-8111-111111111119','2024-01-01',1,v);raise exception 'FAIL stale';exception when serialization_failure then null;end;
 begin perform public.pac_v2_save_month('aaaa1111-1111-4111-8111-111111111118','aaaa1111-1111-4111-8111-111111111119','2024-02-01',0,jsonb_set(v,'{rInvest}','"-1"'));raise exception 'FAIL negative';exception when others then if sqlerrm<>'PAC_INVALID_MONTH_AMOUNT' then raise;end if;end;
 perform public.pac_v2_save_month('aaaa1111-1111-4111-8111-111111111118','aaaa1111-1111-4111-8111-111111111119','2024-02-01',0,v);
 if jsonb_array_length(public.pac_v2_month_revisions('2024-02-01'))<>1 then raise exception 'FAIL new';end if;
end $$;
select set_config('request.jwt.claims','{"sub":"bbbb1111-1111-4111-8111-111111111111","role":"authenticated","aal":"aal2"}',true);
do $$ begin if jsonb_array_length(public.pac_v2_month_revisions('2024-01-01'))<>0 then raise exception 'FAIL ownership';end if;end $$;
select set_config('request.jwt.claims','{"sub":"aaaa1111-1111-4111-8111-111111111111","role":"authenticated","aal":"aal1"}',true);
do $$ begin begin perform public.pac_v2_month_revisions('2024-01-01');raise exception 'FAIL MFA';exception when insufficient_privilege then null;end;end $$;
reset role;select 'PASS: monthly insert, revision, exact retry, old fields, stale edit, negative value, ownership and MFA' as result,has_function_privilege('anon','public.pac_v2_save_month(uuid,uuid,date,integer,jsonb)','EXECUTE') as anon_execute;
rollback;