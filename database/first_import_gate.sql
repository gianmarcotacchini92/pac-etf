begin;
-- First import gate: installed but NOT granted to client until migration approval.
-- The private writer already locks the owner and validates all constraints.
create function pac_etf.import_first(p_request_id uuid,p_ops jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); op jsonb; typ text; receipt pac_etf.write_receipts%rowtype;
begin
 if p_request_id is null or jsonb_typeof(p_ops) is distinct from 'array' then raise exception 'PAC_INVALID_IMPORT'; end if;
 if jsonb_array_length(p_ops) not between 4 and 2000 or octet_length(p_ops::text)>4000000 then raise exception 'PAC_IMPORT_SIZE'; end if;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 select * into receipt from pac_etf.write_receipts where owner_id=u and request_id=p_request_id;
 if found then
   if receipt.operations is distinct from p_ops then raise exception 'PAC_REPLAY_MISMATCH'; end if;
   return receipt.result;
 end if;
 if exists(select 1 from pac_etf.monthly_history where owner_id=u) or exists(select 1 from pac_etf.holdings where owner_id=u)
 or exists(select 1 from pac_etf.rule_revisions where owner_id=u) or exists(select 1 from pac_etf.transactions where owner_id=u)
 or exists(select 1 from pac_etf.quotes where owner_id=u) or exists(select 1 from pac_etf.portfolio_snapshots where owner_id=u)
 or exists(select 1 from pac_etf.import_batches where owner_id=u) or exists(select 1 from pac_etf.write_receipts where owner_id=u) then raise exception 'PAC_IMPORT_NOT_EMPTY';end if;
 if (select count(*) from jsonb_array_elements(p_ops) x where x->>'type'='legacy_archive')<1 then raise exception 'PAC_IMPORT_SOURCE_REQUIRED'; end if;
 if (select count(*) from jsonb_array_elements(p_ops) x where x->>'type'='rule')<>3 or
 (select count(distinct x->>'rule_type') from jsonb_array_elements(p_ops) x where x->>'type'='rule' and x->>'rule_type' in ('pac','crash','settings'))<>3 then raise exception 'PAC_IMPORT_RULES_REQUIRED'; end if;
 for op in select value from jsonb_array_elements(p_ops) loop
   typ:=op->>'type';
   if typ is null or typ not in ('month','holding','rule','transaction','legacy_archive') then raise exception 'PAC_IMPORT_OPERATION';end if;
   if typ in ('month','holding','rule') and (op->>'expected_revision' is distinct from '0' or coalesce((op->>'archived')::boolean,false)) then raise exception 'PAC_IMPORT_INITIAL_REVISION';end if;
 end loop;
 return pac_etf.write_batch(p_request_id,p_ops);
end $$;
revoke all on function pac_etf.import_first(uuid,jsonb) from public,anon,authenticated;
-- No public wrapper or client grant until independent backup and real-source review.
commit;
