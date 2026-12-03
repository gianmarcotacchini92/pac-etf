begin;
select set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated","aal":"aal2"}',true);
do $$ declare b text; p jsonb; r jsonb; begin
 begin
 perform pac_etf.write_batch('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','[{"type":"month","month":"2024-01-01","expected_revision":0,"operation_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2","observed":100,"payload":{}}]');
 b:=pac_etf.export_backup()::text;
 raise exception 'FIXTURE_ROLLBACK';
 exception when others then if sqlerrm<>'FIXTURE_ROLLBACK' then raise;end if;end;
 p:=public.pac_v2_restore_preview(b);
 if p->>'added'<>'2' or (select count(*) from pac_etf.monthly_history where owner_id=auth.uid())<>0 then raise exception 'FAIL dry run';end if;
 begin perform public.pac_v2_restore_confirm(b||' ',p->>'current_hash',p->>'incoming_hash');raise exception 'FAIL altered file';exception when others then if sqlerrm<>'PAC_RESTORE_CHANGED' then raise;end if;end;
 r:=public.pac_v2_restore_confirm(b,p->>'current_hash',p->>'incoming_hash');
 if r->>'added'<>'2' or pac_etf.export_backup()::text<>b then raise exception 'FAIL restore';end if;
 begin perform public.pac_v2_restore_confirm(b,p->>'current_hash',p->>'incoming_hash');raise exception 'FAIL stale';exception when serialization_failure then null;end;
 p:=public.pac_v2_restore_preview(b);if p->>'added'<>'0' or p->>'skipped'<>'2' then raise exception 'FAIL replay';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated","aal":"aal1"}',true);
do $$ begin begin perform public.pac_v2_restore_preview('{}');raise exception 'FAIL MFA';exception when insufficient_privilege then null;end;end $$;
reset role;select 'PASS: rollback preview, exact restore, altered backup and stale state blocked, MFA' as result,has_function_privilege('anon','public.pac_v2_restore_confirm(text,text,text)','EXECUTE') as anon_execute;
rollback;