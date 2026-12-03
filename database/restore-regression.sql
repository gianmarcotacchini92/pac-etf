begin;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"55555555-5555-4555-8555-555555555555","role":"authenticated","aal":"aal2"}',true);
do $test$
declare b jsonb; r jsonb;
begin
 begin
  perform pac_etf.write_batch('55555555-5555-4555-8555-555555555551','[{"type":"month","month":"2024-01-01","expected_revision":0,"operation_id":"55555555-5555-4555-8555-555555555552","observed":100,"payload":{"label":"Gennaio 2024","observed":100}},{"type":"month","month":"2024-01-01","expected_revision":1,"operation_id":"55555555-5555-4555-8555-555555555553","observed":110,"payload":{"label":"Gennaio 2024","observed":110}},{"type":"holding","holding_id":"55555555-5555-4555-8555-555555555554","expected_revision":0,"operation_id":"55555555-5555-4555-8555-555555555555","isin":"IE00B4ND3602","quantity":2.5,"average_price":10,"payload":{"name":"Synthetic"}},{"type":"rule","rule_type":"pac","expected_revision":0,"operation_id":"55555555-5555-4555-8555-555555555556","payload":{"cfg":{"budget":50}}},{"type":"legacy_archive","source":"pc","payload":{"months":[{"label":"Gennaio 2024","observed":100}]}},{"type":"transaction","source":"scalable","external_id":"synthetic-restore","payload":{"test":true}},{"type":"snapshot","source":"scalable","snapshot_at":"2024-01-01T00:00:00Z","total_eur":100,"payload":{"test":true}},{"type":"quote","isin":"IE00B4ND3602","currency":"EUR","quoted_at":"2024-01-01T00:00:00Z","price":100}]');
  b:=pac_etf.export_backup();
  raise exception 'ROLLBACK_SYNTHETIC';
 exception when others then if sqlerrm<>'ROLLBACK_SYNTHETIC' then raise; end if; end;
 if (select count(*) from pac_etf.monthly_history)<>0 then raise exception 'FAIL fixture rollback'; end if;
 r:=pac_etf.restore_backup(b);
 if r->>'added'<>'9' or r->>'skipped'<>'0' then raise exception 'FAIL restore missing: %',r; end if;
 if pac_etf.export_backup()<>b then raise exception 'FAIL roundtrip'; end if;
 perform pac_etf.write_batch('55555555-5555-4555-8555-555555555557','[{"type":"month","month":"2024-02-01","expected_revision":0,"operation_id":"55555555-5555-4555-8555-555555555558","observed":200,"payload":{"label":"Febbraio 2024"}}]');
 r:=pac_etf.restore_backup(b);
 if r->>'added'<>'0' or r->>'skipped'<>'9' or (select count(*) from pac_etf.monthly_history)<>3 then raise exception 'FAIL additive restore'; end if;
end $test$;
select 'PASS: full backup, fresh restore, revision order, roundtrip, newer data preserved' as result;
rollback;