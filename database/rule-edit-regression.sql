begin;
select set_config('request.jwt.claims','{"sub":"12345678-1234-4234-8234-123456789abc","role":"authenticated","aal":"aal2"}',true);
select pac_etf.write_batch('12345678-1234-4234-8234-123456789ab1','[{"type":"rule","rule_type":"pac","expected_revision":0,"operation_id":"12345678-1234-4234-8234-123456789ab2","payload":{"cfg":{"budget":150,"target":150,"minInvest":100}}},{"type":"rule","rule_type":"settings","expected_revision":0,"operation_id":"12345678-1234-4234-8234-123456789ab3","payload":{"initValue":1000,"initLiq":100}},{"type":"rule","rule_type":"crash","expected_revision":0,"operation_id":"12345678-1234-4234-8234-123456789ab4","payload":{"crash":[{"dd":-10,"pct":100}]}}]');
set local role authenticated;
do $$ declare r jsonb;begin
 r:=public.pac_v2_save_rule('12345678-1234-4234-8234-123456789ab5','12345678-1234-4234-8234-123456789ab6','settings',1,'{"goal":25000,"projMonthly":200,"projRate":5}');
 if r->>'accepted'<>'1' or (select payload->>'initValue' from pac_etf.rule_revisions where rule_type='settings' and revision=2)<>'1000' then raise exception 'FAIL preservation';end if;
 if public.pac_v2_save_rule('12345678-1234-4234-8234-123456789ab5','12345678-1234-4234-8234-123456789ab6','settings',1,'{"goal":25000,"projMonthly":200,"projRate":5}')<>r then raise exception 'FAIL replay';end if;
 begin perform public.pac_v2_save_rule('12345678-1234-4234-8234-123456789ab7','12345678-1234-4234-8234-123456789ab8','settings',1,'{"goal":30000,"projMonthly":200,"projRate":5}');raise exception 'FAIL stale';exception when serialization_failure then null;end;
 begin perform public.pac_v2_save_rule('12345678-1234-4234-8234-123456789ab7','12345678-1234-4234-8234-123456789ab8','crash',1,'{"crash":[{"dd":-10,"pct":25}]}');raise exception 'FAIL reserve';exception when others then if sqlerrm<>'PAC_RESERVE_PERCENT_SUM' then raise;end if;end;
end $$;
reset role;
select pac_etf.write_batch('12345678-1234-4234-8234-123456789ab9','[{"type":"month","month":"2024-01-01","expected_revision":0,"operation_id":"12345678-1234-4234-8234-123456789ab0","observed":1000,"payload":{"real":false}}]');
set local role authenticated;
do $$ begin begin perform public.pac_v2_save_rule('12345678-1234-4234-8234-123456789ac1','12345678-1234-4234-8234-123456789ac2','pac',1,'{"budget":200,"target":200,"minInvest":100}');raise exception 'FAIL historical estimate';exception when others then if sqlerrm<>'PAC_HISTORIC_ESTIMATES_REQUIRE_RECONCILIATION' then raise;end if;end;end $$;
reset role;select 'PASS: revision, replay, stale, reserve validation, historical guard' as result,has_function_privilege('anon','public.pac_v2_save_rule(uuid,uuid,text,integer,jsonb)','EXECUTE') as anon_execute;
rollback;