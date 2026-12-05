-- The parts of a Supabase database that the migrations expect, for a plain
-- Postgres 15 test database: the three API roles, the auth schema with
-- auth.uid() / auth.jwt() reading the request claims the way PostgREST sets
-- them, the Realtime publication and Supabase's default grants.
-- Used only by supabase/tests/run.sh. Never run it on a Supabase project.

-- Roles belong to the whole server, so a second run on the same server keeps them.
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin noinherit;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin noinherit;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    create role service_role nologin noinherit bypassrls;
  end if;
end;
$$;

create schema auth;

create table auth.users (
  id                 uuid primary key,
  email              text,
  raw_app_meta_data  jsonb not null default '{}'::jsonb,
  raw_user_meta_data jsonb not null default '{}'::jsonb,
  created_at         timestamptz not null default now()
);

create function auth.jwt() returns jsonb
language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb
$$;

create function auth.uid() returns uuid
language sql stable as $$
  select nullif(auth.jwt() ->> 'sub', '')::uuid
$$;

create function auth.role() returns text
language sql stable as $$
  select nullif(auth.jwt() ->> 'role', '')
$$;

grant usage on schema auth to anon, authenticated, service_role;
grant execute on all functions in schema auth to anon, authenticated, service_role;

create publication supabase_realtime;

-- Supabase grants the API roles everything in public by default; row-level
-- security and explicit revokes do the limiting. The tests check exactly that.
grant usage on schema public to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Test helpers. Every test file runs in one transaction and rolls back.
-- ---------------------------------------------------------------------------
create schema tests;
grant usage on schema tests to public;

-- Some helpers name tables that the migrations create after this file.
set check_function_bodies = off;

create function tests.ok(p_label text, p_ok boolean) returns void
language plpgsql as $$
begin
  if not coalesce(p_ok, false) then
    raise exception 'FAIL %', p_label;
  end if;
  raise notice 'ok   %', p_label;
end;
$$;

create function tests.eq(p_label text, p_got numeric, p_want numeric) returns void
language plpgsql as $$
begin
  if p_got is distinct from p_want then
    raise exception 'FAIL %: got %, want %', p_label, p_got, p_want;
  end if;
  raise notice 'ok   % = %', p_label, p_got;
end;
$$;

create function tests.eq_text(p_label text, p_got text, p_want text) returns void
language plpgsql as $$
begin
  if p_got is distinct from p_want then
    raise exception 'FAIL %: got %, want %', p_label, p_got, p_want;
  end if;
  raise notice 'ok   % = %', p_label, p_got;
end;
$$;

-- The statement must fail. A refusal by row-level security on INSERT raises;
-- a refused UPDATE or DELETE touches no rows, so use tests.rows for those.
create function tests.refused(p_label text, p_sql text) returns void
language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    raise notice 'ok   % refused: %', p_label, sqlerrm;
    return;
  end;
  raise exception 'FAIL %: the statement was accepted but should have been refused', p_label;
end;
$$;

-- Runs a statement and returns how many rows it touched or returned.
create function tests.rows(p_sql text) returns bigint
language plpgsql as $$
declare v_n bigint;
begin
  execute p_sql;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

-- Act as a signed-in person. p_app_role is the role in app_metadata:
-- 'user' (none), 'technician' or 'app_admin'.
create function tests.as_user(p_user_id uuid, p_app_role text default 'user') returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', p_user_id, 'role', 'authenticated',
    'app_metadata', case when p_app_role = 'user' then '{}'::jsonb
                         else jsonb_build_object('role', p_app_role) end)::text, true);
  perform set_config('role', 'authenticated', true);
end;
$$;

create function tests.as_anon() returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role": "anon"}', true);
  perform set_config('role', 'anon', true);
end;
$$;

create function tests.as_service() returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role": "service_role"}', true);
  perform set_config('role', 'service_role', true);
end;
$$;

-- Back to the test owner (postgres) with no claims.
create function tests.as_owner() returns void
language plpgsql as $$
begin
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);
end;
$$;

-- A person with an app role, stored the way Supabase stores it.
create function tests.add_user(p_id uuid, p_app_role text default 'user') returns uuid
language sql as $$
  insert into auth.users (id, email, raw_app_meta_data)
  values (p_id, p_id::text || '@test.invalid',
          case when p_app_role = 'user' then '{}'::jsonb else jsonb_build_object('role', p_app_role) end)
  returning id;
$$;

-- The statement must be refused: it raises (permission or policy) or, for an
-- UPDATE or DELETE that row-level security filters, touches no rows.
create function tests.denied(p_label text, p_sql text) returns void
language plpgsql as $$
declare v_n bigint;
begin
  begin
    execute p_sql;
    get diagnostics v_n = row_count;
  exception when others then
    raise notice 'ok   % refused: %', p_label, sqlerrm;
    return;
  end;
  if v_n > 0 then
    raise exception 'FAIL %: % rows touched, want none', p_label, v_n;
  end if;
  raise notice 'ok   % touched no rows', p_label;
end;
$$;

-- The statement must run and touch exactly p_rows rows.
create function tests.allowed(p_label text, p_sql text, p_rows bigint default 1) returns void
language plpgsql as $$
declare v_n bigint;
begin
  begin
    execute p_sql;
    get diagnostics v_n = row_count;
  exception when others then
    raise exception 'FAIL %: refused: %', p_label, sqlerrm;
  end;
  if v_n is distinct from p_rows then
    raise exception 'FAIL %: % rows touched, want %', p_label, v_n, p_rows;
  end if;
  raise notice 'ok   % (% rows)', p_label, v_n;
end;
$$;

-- Rows the current role can read from a table or view; -1 when reading is
-- refused outright (no privilege).
create function tests.visible(p_relation text) returns bigint
language plpgsql as $$
declare v_n bigint;
begin
  begin
    execute format('select count(*) from %s', p_relation) into v_n;
  exception when insufficient_privilege then
    return -1;
  end;
  return v_n;
end;
$$;

-- A home and a meter with the usual test defaults. The meter is paired 90 days
-- before now unless told otherwise, so nightly checks see it for the whole day.
create function tests.add_home(p_id uuid, p_owner uuid, p_area text default 'North Cairo',
                               p_cycle_day integer default 1, p_goal_kwh numeric default null,
                               p_budget_egp numeric default null)
returns uuid
language sql as $$
  insert into public.homes (id, owner_id, name, distribution_area, billing_cycle_start_day,
                            monthly_goal_kwh, monthly_budget_egp, created_at)
  values (p_id, p_owner, 'Test home ' || left(p_id::text, 8), p_area, p_cycle_day,
          p_goal_kwh, p_budget_egp, now() - interval '400 days')
  returning id;
$$;

create function tests.add_device(p_id uuid, p_home uuid, p_created_at timestamptz default null)
returns uuid
language sql as $$
  insert into public.devices (id, home_id, device_token, created_at)
  values (p_id, p_home, encode(sha256(p_id::text::bytea), 'hex'),
          coalesce(p_created_at, now() - interval '90 days'))
  returning id;
$$;

-- Hourly totals: p_hours rows of p_kwh each, starting at p_from.
create function tests.add_hourly(p_device uuid, p_from timestamptz, p_hours integer, p_kwh numeric)
returns void
language sql as $$
  insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh, reading_count)
  select p_device, d.home_id, p_from + make_interval(hours => h), p_kwh, 450
  from public.devices d, generate_series(0, p_hours - 1) h
  where d.id = p_device
  on conflict (device_id, hour_start) do update set energy_kwh = excluded.energy_kwh;
$$;

-- A Cairo wall-clock time on a Cairo calendar day.
create function tests.cairo(p_day date, p_time time default '00:00') returns timestamptz
language sql stable as $$
  select (p_day + p_time)::timestamp at time zone 'Africa/Cairo'
$$;

-- Readings for one meter: every p_step from p_from (inclusive) to p_to
-- (exclusive) at p_power_w. With p_wobble every other row adds p_wobble watts,
-- so the rows are never identical (no stuck_value run).
create function tests.add_readings(p_device_id uuid, p_from timestamptz, p_to timestamptz,
                                   p_power_w numeric, p_step interval default '8 seconds',
                                   p_wobble numeric default 0)
returns bigint
language plpgsql as $$
declare v_n bigint;
begin
  insert into public.readings (device_id, home_id, recorded_at, active_power_w, max_power_w,
                               voltage_v, power_factor, created_at)
  select p_device_id, d.home_id, g.t, p_power_w + (g.n % 2) * p_wobble,
         p_power_w + (g.n % 2) * p_wobble, 220, 0.95, g.t
  from public.devices d,
       generate_series(p_from, p_to - interval '1 microsecond', p_step) with ordinality g(t, n)
  where d.id = p_device_id
  on conflict (device_id, recorded_at) do update
    set active_power_w = excluded.active_power_w, max_power_w = excluded.max_power_w;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;
