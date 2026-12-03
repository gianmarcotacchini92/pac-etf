begin;
-- Only PAC ETF objects are modified. No API exposure or MMP changes.
create table pac_etf.write_receipts (
 owner_id uuid not null,
 request_id uuid not null,
 operations jsonb not null check (jsonb_typeof(operations)='array'),
 result jsonb not null check (jsonb_typeof(result)='object'),
 created_at timestamptz not null default now(),
 primary key(owner_id,request_id)
);
alter table pac_etf.write_receipts enable row level security;
revoke all on pac_etf.write_receipts from public,anon,authenticated;

create function pac_etf.require_owner() returns uuid
language plpgsql stable security invoker set search_path='' as $$
declare u uuid := auth.uid();
begin
 if u is null or coalesce(auth.jwt()->>'aal','') <> 'aal2' then
   raise exception 'PAC_MFA_REQUIRED' using errcode='42501';
 end if;
 return u;
end $$;
revoke all on function pac_etf.require_owner() from public,anon,authenticated;

-- The caller cannot supply an owner. Fixed table names, fully qualified SQL,
-- no dynamic SQL in this write path. Single owner lock also serializes restores.
create function pac_etf.write_batch(p_request_id uuid,p_ops jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid := pac_etf.require_owner(); op jsonb; typ text; expected integer;
 actual integer; rev integer; d date; hid uuid; oid uuid; rt text; src text; eid text;
 ts timestamptz; ins text; cur text; n numeric; body jsonb; old jsonb; report jsonb;
 receipt pac_etf.write_receipts%rowtype;
begin
 if p_request_id is null or jsonb_typeof(p_ops) is distinct from 'array' then raise exception 'PAC_INVALID_BATCH'; end if;
 if jsonb_array_length(p_ops) not between 1 and 2000 or octet_length(p_ops::text)>4000000 then raise exception 'PAC_BATCH_SIZE'; end if;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 select * into receipt from pac_etf.write_receipts where owner_id=u and request_id=p_request_id;
 if found then
   if receipt.operations is distinct from p_ops then raise exception 'PAC_REPLAY_MISMATCH'; end if;
   return receipt.result;
 end if;
 for op in select value from jsonb_array_elements(p_ops) loop
   if jsonb_typeof(op) is distinct from 'object' or op ? 'owner_id' then raise exception 'PAC_INVALID_OPERATION'; end if;
   typ:=op->>'type'; body:=op->'payload';
   if typ in ('month','holding','rule') then
     if jsonb_typeof(op->'expected_revision') is distinct from 'number' or (op->>'expected_revision') !~ '^[0-9]+$' then raise exception 'PAC_EXPECTED_REVISION'; end if;
     expected:=(op->>'expected_revision')::integer; rev:=expected+1; oid:=(op->>'operation_id')::uuid;
     if oid is null or jsonb_typeof(body) is distinct from 'object' then raise exception 'PAC_INVALID_REVISION'; end if;
     if op ? 'archived' and jsonb_typeof(op->'archived') is distinct from 'boolean' then raise exception 'PAC_INVALID_ARCHIVE_FLAG'; end if;
   end if;
   case typ
   when 'month' then
     d:=(op->>'month')::date;
     select coalesce(max(revision),0) into actual from pac_etf.monthly_history where owner_id=u and month=d;
     if actual<>expected then raise exception 'PAC_STALE_REVISION' using errcode='40001'; end if;
     insert into pac_etf.monthly_history(owner_id,month,revision,previous_revision,archived,observed,payload,operation_id)
       values(u,d,rev,nullif(expected,0),coalesce((op->>'archived')::boolean,false),(op->>'observed')::numeric,body,oid);
   when 'holding' then
     hid:=(op->>'holding_id')::uuid;
     select coalesce(max(revision),0) into actual from pac_etf.holdings where owner_id=u and holding_id=hid;
     if actual<>expected then raise exception 'PAC_STALE_REVISION' using errcode='40001'; end if;
     insert into pac_etf.holdings(owner_id,holding_id,revision,previous_revision,archived,isin,quantity,average_price,payload,operation_id)
       values(u,hid,rev,nullif(expected,0),coalesce((op->>'archived')::boolean,false),op->>'isin',(op->>'quantity')::numeric,(op->>'average_price')::numeric,body,oid);
   when 'rule' then
     rt:=op->>'rule_type';
     select coalesce(max(revision),0) into actual from pac_etf.rule_revisions where owner_id=u and rule_type=rt;
     if actual<>expected then raise exception 'PAC_STALE_REVISION' using errcode='40001'; end if;
     insert into pac_etf.rule_revisions(owner_id,rule_type,revision,previous_revision,payload,operation_id)
       values(u,rt,rev,nullif(expected,0),body,oid);
   when 'transaction' then
     src:=op->>'source'; eid:=op->>'external_id'; ts:=(op->>'occurred_at')::timestamptz;
     insert into pac_etf.transactions(owner_id,source,external_id,occurred_at,payload) values(u,src,eid,ts,body) on conflict do nothing;
     if not exists(select 1 from pac_etf.transactions where owner_id=u and source=src and external_id=eid and occurred_at is not distinct from ts and payload=body) then raise exception 'PAC_TRANSACTION_CONFLICT'; end if;
   when 'quote' then
     ins:=op->>'isin'; cur:=op->>'currency'; ts:=(op->>'quoted_at')::timestamptz; n:=(op->>'price')::numeric;
     insert into pac_etf.quotes(owner_id,isin,quoted_at,currency,price) values(u,ins,ts,cur,n) on conflict do nothing;
     if not exists(select 1 from pac_etf.quotes where owner_id=u and isin=ins and quoted_at=ts and currency=cur and price=n) then raise exception 'PAC_QUOTE_CONFLICT'; end if;
   when 'snapshot' then
     src:=op->>'source'; ts:=(op->>'snapshot_at')::timestamptz; n:=(op->>'total_eur')::numeric;
     insert into pac_etf.portfolio_snapshots(owner_id,source,snapshot_at,total_eur,payload) values(u,src,ts,n,body) on conflict do nothing;
     if not exists(select 1 from pac_etf.portfolio_snapshots where owner_id=u and source=src and snapshot_at=ts and total_eur=n and payload=body) then raise exception 'PAC_SNAPSHOT_CONFLICT'; end if;
   when 'legacy_archive' then
     src:=op->>'source';
     if jsonb_typeof(body) is distinct from 'object' or coalesce(length(src),0) not between 1 and 256 then raise exception 'PAC_INVALID_ARCHIVE'; end if;
     eid:=encode(sha256(convert_to(body::text,'UTF8')),'hex');
     insert into pac_etf.import_batches(owner_id,sha256,source,original_payload) values(u,eid,src,body) on conflict do nothing;
     if not exists(select 1 from pac_etf.import_batches where owner_id=u and sha256=eid and original_payload=body) then raise exception 'PAC_ARCHIVE_CONFLICT'; end if;
   else raise exception 'PAC_UNKNOWN_OPERATION';
   end case;
 end loop;
 report:=jsonb_build_object('request_id',p_request_id,'accepted',jsonb_array_length(p_ops));
 insert into pac_etf.write_receipts(owner_id,request_id,operations,result) values(u,p_request_id,p_ops,report);
 return report;
end $$;
revoke all on function pac_etf.write_batch(uuid,jsonb) from public,anon,authenticated;
grant execute on function pac_etf.write_batch(uuid,jsonb) to authenticated;

-- Export complete revision chains, original archives and receipts in a single
-- transaction. Output is plaintext JSON for the encryption layer, not a file.
create function pac_etf.export_backup() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); tables jsonb:='{}'; t text; rows jsonb;
begin
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 foreach t in array array['monthly_history','holdings','transactions','portfolio_snapshots','quotes','rule_revisions','import_batches','write_receipts'] loop
   execute format('select coalesce(jsonb_agg(to_jsonb(x) order by to_jsonb(x)::text),''[]''::jsonb) from pac_etf.%I x where owner_id=$1',t) into rows using u;
   tables:=tables||jsonb_build_object(t,rows);
 end loop;
 return jsonb_build_object('format','pac-etf-backup','version',1,'owner_id',u,'tables',tables);
end $$;
revoke all on function pac_etf.export_backup() from public,anon,authenticated;
grant execute on function pac_etf.export_backup() to authenticated;

-- Restore never updates/deletes existing rows. An exact existing row is a no-op;
-- a conflicting primary/unique key aborts the complete restore. Same owner only.
create function pac_etf.restore_backup(p_backup jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); t text; item jsonb; n integer; added integer:=0; skipped integer:=0; exact_match boolean;
 names text[]:=array['monthly_history','holdings','transactions','portfolio_snapshots','quotes','rule_revisions','import_batches','write_receipts'];
begin
 if p_backup->>'format' is distinct from 'pac-etf-backup' or p_backup->>'version' is distinct from '1' or p_backup->>'owner_id' is distinct from u::text or jsonb_typeof(p_backup->'tables') is distinct from 'object' then raise exception 'PAC_INVALID_BACKUP'; end if;
 if octet_length(p_backup::text)>12000000 then raise exception 'PAC_BACKUP_TOO_LARGE'; end if;
 if (select count(*) from jsonb_object_keys(p_backup->'tables'))<>array_length(names,1) then raise exception 'PAC_INVALID_BACKUP_TABLES'; end if;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 foreach t in array names loop
   if jsonb_typeof(p_backup->'tables'->t) is distinct from 'array' then raise exception 'PAC_INVALID_BACKUP_TABLE'; end if;
   for item in select value from jsonb_array_elements(p_backup->'tables'->t) order by coalesce((value->>'revision')::integer,0) loop
     if jsonb_typeof(item) is distinct from 'object' or item->>'owner_id' is distinct from u::text then raise exception 'PAC_BACKUP_OWNER_MISMATCH'; end if;
     -- Round-trip through the known row type: reject missing/unknown fields.
     execute format('select to_jsonb(r)= $1 from jsonb_populate_record(null::pac_etf.%I,$1) r',t) into exact_match using item;
     if not coalesce(exact_match,false) then raise exception 'PAC_INVALID_BACKUP_ROW'; end if;
     execute format('insert into pac_etf.%I select * from jsonb_populate_record(null::pac_etf.%I,$1) on conflict do nothing',t,t) using item;
     get diagnostics n = row_count;
     if n=0 then
       execute format('select exists(select 1 from pac_etf.%I x where owner_id=$2 and to_jsonb(x)=$1)',t) into exact_match using item,u;
       if not exact_match then raise exception 'PAC_RESTORE_CONFLICT'; end if;
       skipped:=skipped+1;
     else added:=added+1;
     end if;
   end loop;
 end loop;
 return jsonb_build_object('added',added,'skipped',skipped);
end $$;
revoke all on function pac_etf.restore_backup(jsonb) from public,anon,authenticated;
grant execute on function pac_etf.restore_backup(jsonb) to authenticated;
commit;
