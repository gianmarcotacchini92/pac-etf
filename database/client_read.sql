begin;
-- Invoker only: RLS on the existing dedicated tables remains authoritative.
create function public.pac_v2_read() returns jsonb
language plpgsql stable security invoker set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'PAC_MFA_REQUIRED' using errcode='42501'; end if;
 return jsonb_build_object(
 'months',(select coalesce(jsonb_agg(to_jsonb(x) order by month),'[]'::jsonb) from (select distinct on(month) * from pac_etf.monthly_history where owner_id=u order by month,revision desc) x),
 'holdings',(select coalesce(jsonb_agg(to_jsonb(x) order by holding_id),'[]'::jsonb) from (select distinct on(holding_id) * from pac_etf.holdings where owner_id=u order by holding_id,revision desc) x),
 'quotes',(select coalesce(jsonb_agg(to_jsonb(x) order by isin,currency),'[]'::jsonb) from (select distinct on(isin,currency) * from pac_etf.quotes where owner_id=u order by isin,currency,quoted_at desc) x),
 'snapshots',(select coalesce(jsonb_agg(to_jsonb(x) order by snapshot_at desc),'[]'::jsonb) from (select * from pac_etf.portfolio_snapshots where owner_id=u order by snapshot_at desc limit 365) x),
 'rules',(select coalesce(jsonb_agg(to_jsonb(x) order by rule_type),'[]'::jsonb) from (select distinct on(rule_type) * from pac_etf.rule_revisions where owner_id=u order by rule_type,revision desc) x),
 'transaction_count',(select count(*) from pac_etf.transactions where owner_id=u)
 );
end $$;
revoke all on function public.pac_v2_read() from public,anon,authenticated;
grant execute on function public.pac_v2_read() to authenticated;
commit;
