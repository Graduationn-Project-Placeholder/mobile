-- DB-06 to DB-08: the admin tariff editor, replace_tariff().
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.

begin;

select tests.add_user('00000000-0000-0000-0000-0000000000a1');                -- user
select tests.add_user('00000000-0000-0000-0000-0000000000a2', 'technician');
select tests.add_user('00000000-0000-0000-0000-0000000000a3', 'app_admin');

-- The new tariff starts ten days from today (Cairo).
create function pg_temp.d() returns date language sql as $$
  select (now() at time zone 'Africa/Cairo')::date + 10
$$;

-- Three bands: class 0-100 in two blocks, everything above in one block.
create function pg_temp.good_rows() returns jsonb language sql as $$
  select '[
    {"class_min_kwh": 0,   "class_max_kwh": 100,  "from_kwh": 0,  "to_kwh": 50,   "rate_pt_per_kwh": 70,  "service_charge_egp": 1},
    {"class_min_kwh": 0,   "class_max_kwh": 100,  "from_kwh": 50, "to_kwh": null, "rate_pt_per_kwh": 80,  "service_charge_egp": 2},
    {"class_min_kwh": 101, "class_max_kwh": null, "from_kwh": 0,  "to_kwh": null, "rate_pt_per_kwh": 100, "service_charge_egp": 5}
  ]'::jsonb
$$;

-- Fingerprint of the whole table, to prove a refused call changed nothing.
create function pg_temp.fingerprint() returns text language sql as $$
  select md5(string_agg(t::text, ',' order by t.id)) from public.tariff_brackets t
$$;
create temp table before_fp as
select pg_temp.fingerprint() as fp,
       (select count(*) from public.audit_log where target_table = 'tariff_brackets') as audits;

-- DB-08: only an admin may replace the tariff.
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.refused('DB-08 user calls replace_tariff',
  format('select public.replace_tariff(%L, %L)', pg_temp.d(), pg_temp.good_rows()));
select tests.denied('DB-08 user updates a tariff row directly',
  'update public.tariff_brackets set rate_pt_per_kwh = 1');
select tests.denied('DB-08 user inserts a tariff row directly',
  $q$insert into public.tariff_brackets (effective_from, class_min_kwh, from_kwh, rate_pt_per_kwh, service_charge_egp)
     values ('2030-01-01', 0, 0, 1, 0)$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000a2', 'technician');
select tests.refused('DB-08 technician calls replace_tariff',
  format('select public.replace_tariff(%L, %L)', pg_temp.d(), pg_temp.good_rows()));
select tests.denied('DB-08 technician deletes tariff rows directly', 'delete from public.tariff_brackets');
select tests.as_anon();
select tests.refused('DB-08 anonymous calls replace_tariff',
  format('select public.replace_tariff(%L, %L)', pg_temp.d(), pg_temp.good_rows()));
select tests.as_owner();
select tests.ok('DB-08 nothing changed', pg_temp.fingerprint() = (select fp from before_fp));

-- DB-07: invalid tariffs are refused and change nothing.
select tests.as_user('00000000-0000-0000-0000-0000000000a3', 'app_admin');
create function pg_temp.bad(p_label text, p_from date, p_rows text) returns void
language plpgsql as $$
begin
  perform tests.refused(p_label, format('select public.replace_tariff(%L, %L::jsonb)', p_from, p_rows));
end;
$$;

select pg_temp.bad('DB-07 gap between blocks', pg_temp.d(), '[
  {"class_min_kwh": 0, "class_max_kwh": null, "from_kwh": 0,  "to_kwh": 50,   "rate_pt_per_kwh": 70, "service_charge_egp": 1},
  {"class_min_kwh": 0, "class_max_kwh": null, "from_kwh": 60, "to_kwh": null, "rate_pt_per_kwh": 80, "service_charge_egp": 2}]');
select pg_temp.bad('DB-07 overlapping blocks', pg_temp.d(), '[
  {"class_min_kwh": 0, "class_max_kwh": null, "from_kwh": 0,  "to_kwh": 50,   "rate_pt_per_kwh": 70, "service_charge_egp": 1},
  {"class_min_kwh": 0, "class_max_kwh": null, "from_kwh": 40, "to_kwh": null, "rate_pt_per_kwh": 80, "service_charge_egp": 2}]');
select pg_temp.bad('DB-07 closed last block', pg_temp.d(), '[
  {"class_min_kwh": 0, "class_max_kwh": null, "from_kwh": 0,  "to_kwh": 50,  "rate_pt_per_kwh": 70, "service_charge_egp": 1},
  {"class_min_kwh": 0, "class_max_kwh": null, "from_kwh": 50, "to_kwh": 100, "rate_pt_per_kwh": 80, "service_charge_egp": 2}]');
select pg_temp.bad('DB-07 first block not at 0', pg_temp.d(), '[
  {"class_min_kwh": 0, "class_max_kwh": null, "from_kwh": 10, "to_kwh": null, "rate_pt_per_kwh": 70, "service_charge_egp": 1}]');
select pg_temp.bad('DB-07 class not starting at 0', pg_temp.d(), '[
  {"class_min_kwh": 1, "class_max_kwh": null, "from_kwh": 0, "to_kwh": null, "rate_pt_per_kwh": 70, "service_charge_egp": 1}]');
select pg_temp.bad('DB-07 gap between classes', pg_temp.d(), '[
  {"class_min_kwh": 0,   "class_max_kwh": 100,  "from_kwh": 0, "to_kwh": null, "rate_pt_per_kwh": 70, "service_charge_egp": 1},
  {"class_min_kwh": 102, "class_max_kwh": null, "from_kwh": 0, "to_kwh": null, "rate_pt_per_kwh": 80, "service_charge_egp": 2}]');
select pg_temp.bad('DB-07 overlapping classes', pg_temp.d(), '[
  {"class_min_kwh": 0,  "class_max_kwh": 100,  "from_kwh": 0, "to_kwh": null, "rate_pt_per_kwh": 70, "service_charge_egp": 1},
  {"class_min_kwh": 90, "class_max_kwh": null, "from_kwh": 0, "to_kwh": null, "rate_pt_per_kwh": 80, "service_charge_egp": 2}]');
select pg_temp.bad('DB-07 closed last class', pg_temp.d(), '[
  {"class_min_kwh": 0,   "class_max_kwh": 100, "from_kwh": 0, "to_kwh": null, "rate_pt_per_kwh": 70, "service_charge_egp": 1},
  {"class_min_kwh": 101, "class_max_kwh": 500, "from_kwh": 0, "to_kwh": null, "rate_pt_per_kwh": 80, "service_charge_egp": 2}]');
select pg_temp.bad('DB-07 rate of zero', pg_temp.d(), '[
  {"class_min_kwh": 0, "class_max_kwh": null, "from_kwh": 0, "to_kwh": null, "rate_pt_per_kwh": 0, "service_charge_egp": 1}]');
select pg_temp.bad('DB-07 negative service charge', pg_temp.d(), '[
  {"class_min_kwh": 0, "class_max_kwh": null, "from_kwh": 0, "to_kwh": null, "rate_pt_per_kwh": 70, "service_charge_egp": -1}]');
select pg_temp.bad('DB-07 missing rate', pg_temp.d(), '[
  {"class_min_kwh": 0, "class_max_kwh": null, "from_kwh": 0, "to_kwh": null, "service_charge_egp": 1}]');
select pg_temp.bad('DB-07 empty list', pg_temp.d(), '[]');
select pg_temp.bad('DB-07 not a list', pg_temp.d(), '{"class_min_kwh": 0}');
select pg_temp.bad('DB-07 start date in the past', pg_temp.d() - 11, pg_temp.good_rows()::text);
select pg_temp.bad('DB-07 no start date', null, pg_temp.good_rows()::text);
select pg_temp.bad('DB-07 start date of the current tariff', '2024-08-01', pg_temp.good_rows()::text);
select tests.as_owner();
select tests.ok('DB-07 nothing changed', pg_temp.fingerprint() = (select fp from before_fp));
select tests.eq('DB-07 no audit rows from refused calls',
  (select count(*) from public.audit_log where target_table = 'tariff_brackets'),
  (select audits from before_fp));

-- DB-06: a valid replacement by the admin.
select tests.as_user('00000000-0000-0000-0000-0000000000a3', 'app_admin');
select tests.eq('DB-06 rows inserted', public.replace_tariff(pg_temp.d(), pg_temp.good_rows()), 3);
select tests.as_owner();

select tests.eq('DB-06 every old row closed the day before',
  (select count(*) from public.tariff_brackets
    where effective_from = '2024-08-01' and effective_to = pg_temp.d() - 1), 7);
select tests.eq('DB-06 new rows open-ended from the start date',
  (select count(*) from public.tariff_brackets
    where effective_from = pg_temp.d() and effective_to is null), 3);
select tests.eq('DB-06 old price the day before (50 kWh)', public.price_kwh_egp(50, pg_temp.d() - 1), 35.00);
select tests.eq('DB-06 new price on the start date (50 kWh)', public.price_kwh_egp(50, pg_temp.d()), 36.00);
select tests.eq('DB-06 new price, second block (60 kWh)', public.price_kwh_egp(60, pg_temp.d()), 45.00);
select tests.eq('DB-06 new price, open class (200 kWh)', public.price_kwh_egp(200, pg_temp.d()), 205.00);
select tests.eq('DB-06 today still prices with the old tariff', public.price_kwh_egp(250), 278.50);

select tests.eq('DB-06 one tariff_replaced audit row',
  (select count(*) from public.audit_log
    where action = 'tariff_replaced' and actor_id = '00000000-0000-0000-0000-0000000000a3'), 1);
select tests.ok('DB-06 audit row keeps the old and the new rows',
  (select jsonb_array_length(before_state -> 'rows') = 7
      and jsonb_array_length(after_state -> 'rows') = 3
      and after_state ->> 'effective_from' = pg_temp.d()::text
     from public.audit_log where action = 'tariff_replaced'));
select tests.eq('DB-06 every row change logged as the admin (7 closed, 3 added)',
  (select count(*) from public.audit_log
    where action in ('tariff_update', 'tariff_insert')
      and actor_role = 'app_admin' and actor_id = '00000000-0000-0000-0000-0000000000a3'), 10);

-- A second change must start after the one just scheduled.
select tests.as_user('00000000-0000-0000-0000-0000000000a3', 'app_admin');
select tests.refused('DB-06 second change on the same date',
  format('select public.replace_tariff(%L, %L)', pg_temp.d(), pg_temp.good_rows()));
select tests.eq('DB-06 a later change closes the scheduled one',
  public.replace_tariff(pg_temp.d() + 30, pg_temp.good_rows()), 3);
select tests.as_owner();
select tests.eq('DB-06 first new tariff closed the day before the second',
  (select count(*) from public.tariff_brackets
    where effective_from = pg_temp.d() and effective_to = pg_temp.d() + 29), 3);
select tests.eq('DB-06 the 2024 rows keep their end date',
  (select count(*) from public.tariff_brackets
    where effective_from = '2024-08-01' and effective_to = pg_temp.d() - 1), 7);

-- An admin's direct edit of a row is logged too.
select tests.as_user('00000000-0000-0000-0000-0000000000a3', 'app_admin');
select tests.allowed('DB-06 admin edits a row directly',
  format('update public.tariff_brackets set service_charge_egp = 3
          where effective_from = %L and from_kwh = 50', pg_temp.d() + 30));
select tests.as_owner();
select tests.ok('DB-06 direct edit logged with before and after',
  (select (before_state ->> 'service_charge_egp')::numeric = 2
      and (after_state ->> 'service_charge_egp')::numeric = 3
     from public.audit_log
    where action = 'tariff_update' and (after_state ->> 'effective_from')::date = pg_temp.d() + 30));

rollback;
