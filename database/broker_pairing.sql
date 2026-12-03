begin;
-- One-time proof that the user requesting a broker publication controls this PAC account.
create table pac_etf.broker_pairing (
 owner_id uuid primary key references auth.users(id),
 code_hash text not null unique check(code_hash ~ '^[0-9a-f]{64}$'),
 expires_at timestamptz not null,
 created_at timestamptz not null default now()
);
alter table pac_etf.broker_pairing enable row level security;
revoke all on pac_etf.broker_pairing from public,anon,authenticated;
create policy own_mfa_pairing_read on pac_etf.broker_pairing for select to authenticated using (owner_id=(select auth.uid()) and (select auth.jwt()->>'aal')='aal2');
-- No SELECT grant: pairing details cannot be read from client API.
create function pac_etf.start_pairing(p_hash text) returns timestamptz
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); expires timestamptz:=now()+interval '10 minutes';
begin
 if p_hash is null or p_hash !~ '^[0-9a-f]{64}$' then raise exception 'PAC_INVALID_PAIRING';end if;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 insert into pac_etf.broker_pairing(owner_id,code_hash,expires_at) values(u,p_hash,expires)
 on conflict(owner_id) do update set code_hash=excluded.code_hash,expires_at=excluded.expires_at,created_at=now();
 return expires;
end $$;
revoke all on function pac_etf.start_pairing(text) from public,anon,authenticated;
grant execute on function pac_etf.start_pairing(text) to authenticated;
create function public.pac_v2_pair_broker(p_hash text) returns timestamptz language sql security invoker set search_path='' as $$select pac_etf.start_pairing(p_hash)$$;
revoke all on function public.pac_v2_pair_broker(text) from public,anon,authenticated;
grant execute on function public.pac_v2_pair_broker(text) to authenticated;

-- Called only by trusted database administration after the user supplies the one-time code.
-- It is not exposed as an API function and accepts no caller-supplied owner ID.
create function pac_etf.publish_paired_snapshot(p_code text,p_snapshot jsonb) returns timestamptz
language plpgsql security invoker set search_path='' as $$
declare u uuid; ts timestamptz; h text; existing jsonb;
begin
 if p_code is null or p_code !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then raise exception 'PAC_INVALID_PAIRING';end if;
 h:=encode(sha256(convert_to(p_code,'UTF8')),'hex');
 select owner_id into u from pac_etf.broker_pairing where code_hash=h and expires_at>now() for update;
 if not found then raise exception 'PAC_PAIRING_EXPIRED_OR_INVALID';end if;
 if jsonb_typeof(p_snapshot) is distinct from 'object' or jsonb_typeof(p_snapshot->'positions') is distinct from 'array' or jsonb_typeof(p_snapshot->'prices') is distinct from 'array' or jsonb_typeof(p_snapshot->'total') is distinct from 'number' then raise exception 'PAC_INVALID_SNAPSHOT';end if;
 ts:=(p_snapshot->>'asOf')::timestamptz;
 if ts is null or ts>now()+interval '5 minutes' or (p_snapshot->>'total')::numeric<0 then raise exception 'PAC_INVALID_SNAPSHOT';end if;
 if exists(select 1 from pac_etf.broker_inbox where owner_id=u and snapshot_at>ts) then raise exception 'PAC_STALE_SNAPSHOT';end if;
 insert into pac_etf.broker_inbox(owner_id,snapshot_at,payload) values(u,ts,p_snapshot) on conflict do nothing;
 select payload into existing from pac_etf.broker_inbox where owner_id=u and snapshot_at=ts;
 if existing is distinct from p_snapshot then raise exception 'PAC_SNAPSHOT_CONFLICT';end if;
 delete from pac_etf.broker_pairing where owner_id=u and code_hash=h;
 return ts;
end $$;
revoke all on function pac_etf.publish_paired_snapshot(text,jsonb) from public,anon,authenticated;
commit;