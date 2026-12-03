-- TickScalper runtime account access.
-- Account additions/revocations update these rows; no MQL5 rebuild is required.

create table if not exists public.tickscalper_mt5_account_allowlist (
    account_login bigint primary key check (account_login > 0),
    broker_company text not null default 'Tickmill' check (char_length(broker_company) between 1 and 120),
    broker_server text not null default 'Tickmill-Demo' check (char_length(broker_server) between 1 and 120),
    account_mode text not null default 'DEMO' check (account_mode = 'DEMO'),
    allowed_products text[] not null default array['STR01','STR02','E0_TEST','E3_OBSERVER']::text[],
    status text not null default 'ACTIVE' check (status in ('ACTIVE','REVOKED')),
    valid_from timestamptz not null default now(),
    valid_until timestamptz,
    owner_note text not null default '',
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    constraint tickscalper_allowlist_products_valid check (
      cardinality(allowed_products) > 0
      and allowed_products <@ array['STR01','STR02','E0_TEST','E3_OBSERVER']::text[]
    ),
    constraint tickscalper_allowlist_dates_valid check (
      valid_until is null or valid_until > valid_from
    )
);

create table if not exists public.tickscalper_mt5_authorization_audit (
    request_id text primary key check (request_id ~ '^[A-Za-z0-9_-]{12,80}$'),
    account_login bigint not null check (account_login > 0),
    broker_company text not null,
    broker_server text not null,
    account_mode text not null,
    product text not null check (product in ('STR01','STR02','E0_TEST','E3_OBSERVER')),
    decision text not null check (decision in ('ALLOW','DENY')),
    reason_code text not null,
    checked_at timestamptz not null default now()
);

create index if not exists tickscalper_mt5_auth_audit_account_checked_idx
  on public.tickscalper_mt5_authorization_audit (account_login, checked_at desc);

alter table public.tickscalper_mt5_account_allowlist enable row level security;
alter table public.tickscalper_mt5_authorization_audit enable row level security;

revoke all on table public.tickscalper_mt5_account_allowlist from public, anon, authenticated;
revoke all on table public.tickscalper_mt5_authorization_audit from public, anon, authenticated;
grant select on table public.tickscalper_mt5_account_allowlist to service_role;
grant select, insert on table public.tickscalper_mt5_authorization_audit to service_role;

comment on table public.tickscalper_mt5_account_allowlist is
  'Private runtime MT5 account allowlist for TickScalper. Changes take effect without recompiling any EA.';
comment on table public.tickscalper_mt5_authorization_audit is
  'Append-only service-role authorization decisions for TickScalper EA runtime checks.';

insert into public.tickscalper_mt5_account_allowlist
  (account_login, broker_company, broker_server, account_mode, allowed_products, status, owner_note)
values
  (25397846, 'Tickmill', 'Tickmill-Demo', 'DEMO', array['STR01','STR02','E0_TEST','E3_OBSERVER']::text[], 'ACTIVE', 'Owner supplied initial allowlist'),
  (25397488, 'Tickmill', 'Tickmill-Demo', 'DEMO', array['STR01','STR02','E0_TEST','E3_OBSERVER']::text[], 'ACTIVE', 'Owner supplied initial allowlist'),
  (25397487, 'Tickmill', 'Tickmill-Demo', 'DEMO', array['STR01','STR02','E0_TEST','E3_OBSERVER']::text[], 'ACTIVE', 'Owner supplied initial allowlist'),
  (25397446, 'Tickmill', 'Tickmill-Demo', 'DEMO', array['STR01','STR02','E0_TEST','E3_OBSERVER']::text[], 'ACTIVE', 'Owner supplied initial allowlist'),
  (25398651, 'Tickmill', 'Tickmill-Demo', 'DEMO', array['STR01','STR02','E0_TEST','E3_OBSERVER']::text[], 'ACTIVE', 'Owner supplied initial allowlist'),
  (25399329, 'Tickmill', 'Tickmill-Demo', 'DEMO', array['STR01','STR02','E0_TEST','E3_OBSERVER']::text[], 'ACTIVE', 'Owner supplied initial allowlist'),
  (25399270, 'Tickmill', 'Tickmill-Demo', 'DEMO', array['STR01','STR02','E0_TEST','E3_OBSERVER']::text[], 'ACTIVE', 'Owner supplied initial allowlist')
on conflict (account_login) do update set
  broker_company=excluded.broker_company,
  broker_server=excluded.broker_server,
  account_mode=excluded.account_mode,
  allowed_products=excluded.allowed_products,
  status='ACTIVE',
  updated_at=now();
