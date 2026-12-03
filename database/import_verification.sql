begin;
-- Verify persisted first revisions and immutable original records against the exact
-- receipt. A mismatch aborts confirmation in the same transaction.
create function pac_etf.verify_first_import(p_request_id uuid,p_ops jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); op jsonb; body jsonb; ok boolean; n integer:=0;
begin
 if not exists(select 1 from pac_etf.write_receipts where owner_id=u and request_id=p_request_id and operations=p_ops) then raise exception 'PAC_IMPORT_RECEIPT_MISMATCH';end if;
 for op in select value from jsonb_array_elements(p_ops) loop
   body:=op->'payload';
   case op->>'type'
   when 'month' then
     select exists(select 1 from pac_etf.monthly_history where owner_id=u and month=(op->>'month')::date and revision=1 and not archived and operation_id=(op->>'operation_id')::uuid and observed=(op->>'observed')::numeric and payload=body) into ok;
   when 'holding' then
     select exists(select 1 from pac_etf.holdings where owner_id=u and holding_id=(op->>'holding_id')::uuid and revision=1 and not archived and operation_id=(op->>'operation_id')::uuid and isin is not distinct from op->>'isin' and quantity=(op->>'quantity')::numeric and average_price is not distinct from (op->>'average_price')::numeric and payload=body) into ok;
   when 'rule' then
     select exists(select 1 from pac_etf.rule_revisions where owner_id=u and rule_type=op->>'rule_type' and revision=1 and operation_id=(op->>'operation_id')::uuid and payload=body) into ok;
   when 'transaction' then
     select exists(select 1 from pac_etf.transactions where owner_id=u and source=op->>'source' and external_id=op->>'external_id' and occurred_at is not distinct from (op->>'occurred_at')::timestamptz and payload=body) into ok;
   when 'legacy_archive' then
     select exists(select 1 from pac_etf.import_batches where owner_id=u and sha256=encode(sha256(convert_to(body::text,'UTF8')),'hex') and original_payload=body) into ok;
   else ok:=false;
   end case;
   if not ok then raise exception 'PAC_IMPORT_VERIFICATION_FAILED: %',op->>'type';end if;
   n:=n+1;
 end loop;
 return jsonb_build_object('verified',true,'verified_operations',n);
end $$;
revoke all on function pac_etf.verify_first_import(uuid,jsonb) from public,anon,authenticated;
create or replace function pac_etf.confirm_first_import(p_request_id uuid,p_ops jsonb,p_plan_hash text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); result jsonb;
begin
 if p_plan_hash is distinct from encode(sha256(convert_to(jsonb_build_object('request_id',p_request_id,'operations',p_ops)::text,'UTF8')),'hex') then raise exception 'PAC_IMPORT_PLAN_CHANGED';end if;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 result:=pac_etf.import_first(p_request_id,p_ops);
 return result||pac_etf.verify_first_import(p_request_id,p_ops);
end $$;
commit;