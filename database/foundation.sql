-- PAC ETF 2.0: isolated, additive foundation. No changes to public or auth.
-- Keep schema out of the Data API until authentication and import tests pass.
begin;
create schema pac_etf;
revoke all on schema pac_etf from public, anon, authenticated;
grant usage on schema pac_etf to authenticated;

create table pac_etf.monthly_history (
  owner_id uuid not null default auth.uid(),
  month date not null check (extract(day from month)=1),
  revision integer not null check (revision>0),
  previous_revision integer,
  archived boolean not null default false,
  observed numeric not null check (observed >= 0 and observed < 1e15),
  payload jsonb not null check (jsonb_typeof(payload)='object'),
  operation_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (owner_id,month,revision),
  unique (owner_id,operation_id),
  foreign key (owner_id,month,previous_revision)
    references pac_etf.monthly_history(owner_id,month,revision),
  check ((revision=1 and previous_revision is null) or
         (revision>1 and previous_revision is not null and previous_revision=revision-1))
);

create table pac_etf.holdings (
  owner_id uuid not null default auth.uid(),
  holding_id uuid not null,
  revision integer not null check (revision>0),
  previous_revision integer,
  archived boolean not null default false,
  isin text check (isin is null or isin ~ '^[A-Z]{2}[A-Z0-9]{9}[0-9]$'),
  quantity numeric not null check (quantity>=0 and quantity<1e18),
  average_price numeric check (average_price>=0 and average_price<1e15),
  payload jsonb not null check (jsonb_typeof(payload)='object'),
  operation_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (owner_id,holding_id,revision),
  unique (owner_id,operation_id),
  foreign key (owner_id,holding_id,previous_revision)
    references pac_etf.holdings(owner_id,holding_id,revision),
  check ((revision=1 and previous_revision is null) or
         (revision>1 and previous_revision is not null and previous_revision=revision-1))
);

create table pac_etf.transactions (
  owner_id uuid not null default auth.uid(),
  source text not null check (source in ('scalable','manual','legacy')),
  external_id text not null check (length(external_id) between 1 and 256),
  occurred_at timestamptz,
  payload jsonb not null check (jsonb_typeof(payload)='object'),
  created_at timestamptz not null default now(),
  primary key (owner_id,source,external_id)
);

create table pac_etf.portfolio_snapshots (
  owner_id uuid not null default auth.uid(),
  source text not null check (source in ('scalable','manual','legacy')),
  snapshot_at timestamptz not null,
  total_eur numeric not null check (total_eur>=0 and total_eur<1e15),
  payload jsonb not null check (jsonb_typeof(payload)='object'),
  created_at timestamptz not null default now(),
  primary key (owner_id,source,snapshot_at)
);

create table pac_etf.quotes (
  owner_id uuid not null default auth.uid(),
  isin text not null check (isin ~ '^[A-Z]{2}[A-Z0-9]{9}[0-9]$'),
  quoted_at timestamptz not null,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  price numeric not null check (price>0 and price<1e15),
  created_at timestamptz not null default now(),
  primary key (owner_id,isin,quoted_at,currency)
);

create table pac_etf.rule_revisions (
  owner_id uuid not null default auth.uid(),
  rule_type text not null check (rule_type in ('pac','crash','settings')),
  revision integer not null check (revision>0),
  previous_revision integer,
  payload jsonb not null check (jsonb_typeof(payload)='object'),
  operation_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (owner_id,rule_type,revision),
  unique (owner_id,operation_id),
  foreign key (owner_id,rule_type,previous_revision)
    references pac_etf.rule_revisions(owner_id,rule_type,revision),
  check ((revision=1 and previous_revision is null) or
         (revision>1 and previous_revision is not null and previous_revision=revision-1))
);

-- Immutable record of source files (private, server-side only until import RPC exists).
create table pac_etf.import_batches (
  owner_id uuid not null,
  sha256 text not null check (sha256 ~ '^[a-f0-9]{64}$'),
  source text not null,
  original_payload jsonb not null check (jsonb_typeof(original_payload)='object'),
  created_at timestamptz not null default now(),
  primary key (owner_id,sha256)
);

do $$
declare t text;
begin
  foreach t in array array['monthly_history','holdings','transactions','portfolio_snapshots','quotes','rule_revisions','import_batches'] loop
    execute format('alter table pac_etf.%I enable row level security',t);
    execute format('revoke all on pac_etf.%I from public, anon, authenticated',t);
    execute format('create policy own_read on pac_etf.%I for select to authenticated using (owner_id=(select auth.uid()) and (select auth.jwt()->>''aal'')=''aal2'')',t);
  end loop;
end $$;

-- Initially client reads only. All writes remain server-controlled until audited
-- transactional RPCs enforce validated payloads, stale revisions and idempotency.
grant select on pac_etf.monthly_history,pac_etf.holdings,pac_etf.transactions,
  pac_etf.portfolio_snapshots,pac_etf.quotes,pac_etf.rule_revisions to authenticated;
commit;
