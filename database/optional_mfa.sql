begin;
-- Optional enrollment, not optional verification: a verified Auth factor requires AAL2.
-- Scope changes to PAC only; never modify shared Auth settings or MMP policies.
create function pac_etf.session_allowed() returns boolean
language sql stable security definer set search_path='' as $$
 select auth.uid() is not null
 and coalesce(auth.jwt()->>'role','')='authenticated'
 and (coalesce(auth.jwt()->>'aal','')='aal2'
 or (coalesce(auth.jwt()->>'aal','')='aal1'
 and not exists(select 1 from auth.mfa_factors f where f.user_id=auth.uid() and f.status='verified')))
$$;
revoke all on function pac_etf.session_allowed() from public,anon,authenticated;
grant execute on function pac_etf.session_allowed() to authenticated;
create or replace function pac_etf.require_owner() returns uuid
language plpgsql stable security invoker set search_path='' as $$
begin
 if not pac_etf.session_allowed() then raise exception 'PAC_MFA_REQUIRED' using errcode='42501';end if;
 return auth.uid();
end $$;
-- Preserve existing read functions and grants, change only their exact assurance check.
do $$
declare p record; d text; old_condition text:='u is null or coalesce(auth.jwt()->>''aal'','''')<>''aal2''';
begin
 for p in select oid,proname from pg_proc where pronamespace='public'::regnamespace and proname in ('pac_v2_read','pac_v2_broker_preview','pac_v2_month_revisions') loop
  d:=pg_get_functiondef(p.oid);
  if strpos(d,old_condition)=0 then raise exception 'Unexpected definition: %',p.proname;end if;
  execute replace(d,old_condition,'not pac_etf.session_allowed()');
 end loop;
end $$;
alter policy own_read on pac_etf.monthly_history using (owner_id=(select auth.uid()) and (select pac_etf.session_allowed()));
alter policy own_read on pac_etf.holdings using (owner_id=(select auth.uid()) and (select pac_etf.session_allowed()));
alter policy own_read on pac_etf.transactions using (owner_id=(select auth.uid()) and (select pac_etf.session_allowed()));
alter policy own_read on pac_etf.portfolio_snapshots using (owner_id=(select auth.uid()) and (select pac_etf.session_allowed()));
alter policy own_read on pac_etf.quotes using (owner_id=(select auth.uid()) and (select pac_etf.session_allowed()));
alter policy own_read on pac_etf.rule_revisions using (owner_id=(select auth.uid()) and (select pac_etf.session_allowed()));
alter policy own_read on pac_etf.import_batches using (owner_id=(select auth.uid()) and (select pac_etf.session_allowed()));
alter policy own_mfa_read on pac_etf.broker_inbox using (owner_id=(select auth.uid()) and (select pac_etf.session_allowed()));
alter policy own_mfa_pairing_read on pac_etf.broker_pairing using (owner_id=(select auth.uid()) and (select pac_etf.session_allowed()));
commit;