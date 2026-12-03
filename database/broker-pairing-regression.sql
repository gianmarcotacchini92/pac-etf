begin;
insert into auth.users(id) values ('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select set_config('request.jwt.claims','{"sub":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
select public.pac_v2_pair_broker(encode(sha256(convert_to('dddddddd-dddd-4ddd-8ddd-dddddddddddd','UTF8')),'hex'));
reset role;
do $$ declare ts timestamptz; s jsonb:='{"asOf":"2024-01-01T10:00:00Z","total":100,"positions":[],"prices":[]}';begin
 ts:=pac_etf.publish_paired_snapshot('dddddddd-dddd-4ddd-8ddd-dddddddddddd',s);
 if ts<>'2024-01-01T10:00:00Z'::timestamptz or not exists(select 1 from pac_etf.broker_inbox where owner_id=auth.uid() and payload=s) then raise exception 'FAIL publish';end if;
 begin perform pac_etf.publish_paired_snapshot('dddddddd-dddd-4ddd-8ddd-dddddddddddd',s);raise exception 'FAIL replay';exception when others then if sqlerrm<>'PAC_PAIRING_EXPIRED_OR_INVALID' then raise;end if;end;
end $$;
set local role authenticated;
do $$ begin if public.pac_v2_broker_preview() is null then raise exception 'FAIL preview';end if;end $$;
select set_config('request.jwt.claims','{"sub":"eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee","role":"authenticated","aal":"aal2"}',true);
do $$ begin if public.pac_v2_broker_preview() is not null then raise exception 'FAIL cross user';end if;end $$;
reset role;select 'PASS: owner pairing, one-time code, private snapshot, cross-user isolation' as result,has_function_privilege('authenticated','pac_etf.publish_paired_snapshot(text,jsonb)','EXECUTE') as client_publish;
rollback;