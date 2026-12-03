begin;
-- Private broker inbox: only trusted administration can publish.
-- No account is inferred from Firebase or the shared Auth instance.
create table pac_etf.broker_inbox (
 owner_id uuid not null references auth.users(id),
 snapshot_at timestamptz not null,
 payload jsonb not null check (jsonb_typeof(payload)='object' and octet_length(payload::text)<=2000000),
 received_at timestamptz not null default now(),
 primary key(owner_id,snapshot_at),
 check ((payload->>'asOf')::timestamptz=snapshot_at)
);
alter table pac_etf.broker_inbox enable row level security;
revoke all on pac_etf.broker_inbox from public,anon,authenticated;
grant select on pac_etf.broker_inbox to authenticated;
create policy own_mfa_read on pac_etf.broker_inbox for select to authenticated
 using (owner_id=(select auth.uid()) and (select auth.jwt()->>'aal')='aal2');
create function public.pac_v2_broker_preview() returns jsonb
language plpgsql stable security invoker set search_path='' as $$
declare u uuid:=auth.uid(); result jsonb;
begin
 if u is null or coalesce(auth.jwt()->>'aal','')<>'aal2' then raise exception 'PAC_MFA_REQUIRED' using errcode='42501';end if;
 select jsonb_build_object('snapshot',payload,'received_at',received_at) into result
 from pac_etf.broker_inbox where owner_id=u order by snapshot_at desc limit 1;
 return result;
end $$;
revoke all on function public.pac_v2_broker_preview() from public,anon,authenticated;
grant execute on function public.pac_v2_broker_preview() to authenticated;
commit;