begin;
-- Manual assets are explicitly marked, never edited by the broker reconciliation.
create function pac_etf.save_manual_asset(p_request_id uuid,p_operation_id uuid,p_holding_id uuid,p_expected integer,p_archived boolean,p_values jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); prior pac_etf.holdings%rowtype; body jsonb; q numeric; a numeric; price numeric; asset_name text; ops jsonb; k text; v text;
begin
 if p_request_id is null or p_operation_id is null or p_holding_id is null or p_expected is null or p_expected<0 or p_archived is null then raise exception 'PAC_INVALID_ASSET';end if;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 if not exists(select 1 from pac_etf.rule_revisions where owner_id=u and rule_type='settings') then raise exception 'PAC_IMPORT_REQUIRED';end if;
 if p_expected>0 then
   select * into prior from pac_etf.holdings where owner_id=u and holding_id=p_holding_id and revision=p_expected and not archived;
   if not found or prior.payload->'manual' is distinct from 'true'::jsonb then raise exception 'PAC_MANUAL_ASSET_REQUIRED';end if;
 else
   if p_archived or exists(select 1 from pac_etf.holdings where owner_id=u and holding_id=p_holding_id) and not exists(select 1 from pac_etf.write_receipts where owner_id=u and request_id=p_request_id) then raise exception 'PAC_INVALID_ASSET';end if;
 end if;
 if p_archived then
   if p_values is distinct from '{}'::jsonb then raise exception 'PAC_INVALID_ASSET';end if;
   body:=prior.payload;q:=prior.quantity;a:=prior.average_price;
 else
   if jsonb_typeof(p_values) is distinct from 'object' or (select count(*) from jsonb_object_keys(p_values))<>4 then raise exception 'PAC_INVALID_ASSET';end if;
   if jsonb_typeof(p_values->'name') is distinct from 'string' then raise exception 'PAC_INVALID_ASSET';end if;
   asset_name:=btrim(p_values->>'name');
   if length(asset_name) not between 1 and 120 then raise exception 'PAC_INVALID_ASSET';end if;
   foreach k in array array['quantity','average_price','price'] loop
     if jsonb_typeof(p_values->k) is distinct from 'string' then raise exception 'PAC_INVALID_ASSET_AMOUNT';end if;
     v:=p_values->>k;
     if v !~ '^[0-9]{1,14}(\.[0-9]{1,8})?$' then raise exception 'PAC_INVALID_ASSET_AMOUNT';end if;
   end loop;
   q:=(p_values->>'quantity')::numeric;a:=(p_values->>'average_price')::numeric;price:=(p_values->>'price')::numeric;
   if q<=0 or price<=0 or q*price>=1e15 then raise exception 'PAC_INVALID_ASSET_AMOUNT';end if;
   body:=coalesce(prior.payload,'{}'::jsonb)||jsonb_build_object('manual',true,'name',asset_name,'qty',q,'buyPrice',a,'price',price,'currency','EUR');
 end if;
 ops:=jsonb_build_array(jsonb_build_object('type','holding','holding_id',p_holding_id,'expected_revision',p_expected,'operation_id',p_operation_id,'archived',p_archived,'isin',prior.isin,'quantity',q,'average_price',a,'payload',body));
 return pac_etf.write_batch(p_request_id,ops);
end $$;
revoke all on function pac_etf.save_manual_asset(uuid,uuid,uuid,integer,boolean,jsonb) from public,anon,authenticated;
grant execute on function pac_etf.save_manual_asset(uuid,uuid,uuid,integer,boolean,jsonb) to authenticated;
create function public.pac_v2_save_manual_asset(p_request_id uuid,p_operation_id uuid,p_holding_id uuid,p_expected integer,p_archived boolean,p_values jsonb) returns jsonb
language sql security invoker set search_path='' as $$select pac_etf.save_manual_asset(p_request_id,p_operation_id,p_holding_id,p_expected,p_archived,p_values)$$;
revoke all on function public.pac_v2_save_manual_asset(uuid,uuid,uuid,integer,boolean,jsonb) from public,anon,authenticated;
grant execute on function public.pac_v2_save_manual_asset(uuid,uuid,uuid,integer,boolean,jsonb) to authenticated;
create function public.pac_v2_transactions(p_offset integer default 0,p_limit integer default 50) returns jsonb
language plpgsql stable security invoker set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if not pac_etf.session_allowed() then raise exception 'PAC_MFA_REQUIRED' using errcode='42501';end if;
 if p_offset is null or p_offset<0 or p_offset>1000000 or p_limit is null or p_limit not between 1 and 100 then raise exception 'PAC_INVALID_PAGE';end if;
 return jsonb_build_object('total',(select count(*) from pac_etf.transactions where owner_id=u),'items',(select coalesce(jsonb_agg(to_jsonb(x) order by occurred_at desc nulls last,created_at desc,source,external_id),'[]'::jsonb) from (select source,external_id,occurred_at,created_at,payload from pac_etf.transactions where owner_id=u order by occurred_at desc nulls last,created_at desc,source,external_id offset p_offset limit p_limit) x));
end $$;
revoke all on function public.pac_v2_transactions(integer,integer) from public,anon,authenticated;
grant execute on function public.pac_v2_transactions(integer,integer) to authenticated;
commit;