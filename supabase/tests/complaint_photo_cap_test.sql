-- SQL checks for the complaint photo cap (handoff item 12, decided 4 December
-- 2026: at most 3 photos per complaint).
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/complaint_photo_cap_test.sql
--
-- On a hosted project migration 003 attaches the trigger to the real
-- storage.objects table. This file builds a stand-in storage schema and attaches
-- the same function, so the guard itself is what gets tested. Everything rolls
-- back.

begin;

create schema if not exists storage;

create or replace function storage.foldername(p_name text)
returns text[] language sql immutable as $$
  select string_to_array(p_name, '/');
$$;

create table if not exists storage.objects (
  id        uuid primary key default gen_random_uuid(),
  bucket_id text not null,
  name      text not null,
  owner     uuid
);

drop trigger if exists trg_complaint_photo_cap on storage.objects;
create trigger trg_complaint_photo_cap
  before insert on storage.objects
  for each row execute function public.enforce_complaint_photo_cap();

create or replace function pg_temp.check_eq(p_label text, p_got numeric, p_want numeric)
returns void language plpgsql as $$
begin
  if p_got is distinct from p_want then
    raise exception 'FAIL %: got %, want %', p_label, p_got, p_want;
  end if;
  raise notice 'ok   % = %', p_label, p_got;
end;
$$;

create or replace function pg_temp.expect_error(p_label text, p_sql text)
returns void language plpgsql as $$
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

-- Three photos in one complaint's folder are accepted.
insert into storage.objects (bucket_id, name) values
  ('complaint-photos', 'aaaaaaaa-0000-0000-0000-000000000001/1.jpg'),
  ('complaint-photos', 'aaaaaaaa-0000-0000-0000-000000000001/2.jpg'),
  ('complaint-photos', 'aaaaaaaa-0000-0000-0000-000000000001/3.jpg');
select pg_temp.check_eq('photos in complaint A',
  (select count(*) from storage.objects where bucket_id = 'complaint-photos'), 3);

-- The fourth is refused.
select pg_temp.expect_error('fourth photo on one complaint', $q$
  insert into storage.objects (bucket_id, name)
  values ('complaint-photos', 'aaaaaaaa-0000-0000-0000-000000000001/4.jpg')
$q$);

-- A different complaint has its own three.
insert into storage.objects (bucket_id, name)
values ('complaint-photos', 'bbbbbbbb-0000-0000-0000-000000000002/1.jpg');
select pg_temp.check_eq('photos in complaint B',
  (select count(*) from storage.objects
    where bucket_id = 'complaint-photos' and name like 'bbbbbbbb-%'), 1);

-- Another bucket is not affected by the cap.
insert into storage.objects (bucket_id, name) values
  ('other-bucket', 'x/1.jpg'), ('other-bucket', 'x/2.jpg'),
  ('other-bucket', 'x/3.jpg'), ('other-bucket', 'x/4.jpg');
select pg_temp.check_eq('objects in another bucket',
  (select count(*) from storage.objects where bucket_id = 'other-bucket'), 4);

rollback;
