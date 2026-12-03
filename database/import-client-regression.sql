begin;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"12121212-1212-4212-8212-121212121212","role":"authenticated","aal":"aal2"}',true);
do $$ declare p jsonb:='[{"type":"legacy_archive","source":"synthetic","payload":{"months":[{"label":"Gennaio 2024","observed":100}]}},{"type":"rule","rule_type":"pac","expected_revision":0,"operation_id":"12121212-1212-4212-8212-121212121211","payload":{"cfg":{}}},{"type":"rule","rule_type":"crash","expected_revision":0,"operation_id":"12121212-1212-4212-8212-121212121213","payload":{"crash":[]}},{"type":"rule","rule_type":"settings","expected_revision":0,"operation_id":"12121212-1212-4212-8212-121212121214","payload":{"initValue":0}},{"type":"month","month":"2024-01-01","expected_revision":0,"operation_id":"12121212-1212-4212-8212-121212121215","observed":100,"payload":{"label":"Gennaio 2024","observed":100}}]';r jsonb; c jsonb; rid uuid:='12121212-1212-4212-8212-121212121216';begin
 r:=public.pac_v2_import_preview(rid,p);
 if r->>'months'<>'1' or (select count(*) from pac_etf.monthly_history)<>0 then raise exception 'FAIL preview';end if;
 begin perform public.pac_v2_import_confirm(rid,jsonb_set(p,'{4,observed}','101'),r->>'plan_hash');raise exception 'FAIL altered plan';exception when others then if sqlerrm<>'PAC_IMPORT_PLAN_CHANGED' then raise;end if;end;
 c:=public.pac_v2_import_confirm(rid,p,r->>'plan_hash');
 if c->>'accepted'<>'5' or (select count(*) from pac_etf.monthly_history)<>1 then raise exception 'FAIL import';end if;
 if public.pac_v2_import_confirm(rid,p,r->>'plan_hash')<>c then raise exception 'FAIL retry';end if;
 begin perform public.pac_v2_import_preview('12121212-1212-4212-8212-121212121217',p);raise exception 'FAIL second';exception when others then if sqlerrm<>'PAC_IMPORT_NOT_EMPTY' then raise;end if;end;
end $$;
select set_config('request.jwt.claims','{"sub":"12121212-1212-4212-8212-121212121212","role":"authenticated","aal":"aal1"}',true);
do $$ begin begin perform public.pac_v2_import_preview('12121212-1212-4212-8212-121212121216','[]');raise exception 'FAIL MFA';exception when insufficient_privilege then null;end;end $$;
reset role;select 'PASS: rollback preview, changed plan rejected, atomic import, retry, second import blocked, MFA' as result,has_function_privilege('anon','public.pac_v2_import_confirm(uuid,jsonb,text)','EXECUTE') as anon_execute;
rollback;