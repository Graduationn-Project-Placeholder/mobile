-- DB-36 to DB-38: levels, streak and multiplier, badges, nightly awards,
-- reward redemption and the leaderboard (docs/09 section 4).
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.

begin;

create function pg_temp.u(n integer) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-00000000a0' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.h(n integer) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-00000000b0' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.c(n integer) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-00000000c0' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.person(n integer, p_goal numeric default null, p_budget numeric default null)
returns void language plpgsql as $$
begin
  perform tests.add_user(pg_temp.u(n));
  perform tests.add_home(pg_temp.h(n), pg_temp.u(n), 'North Cairo', 1, p_goal, p_budget);
  perform tests.add_device(pg_temp.c(n), pg_temp.h(n));
end;
$$;
create function pg_temp.give(n integer, p_points integer, p_source text default 'streak') returns void language sql as $$
  insert into public.points (user_id, home_id, source, points) values (pg_temp.u(n), pg_temp.h(n), p_source, p_points)
$$;
create function pg_temp.g(n integer) returns public.user_gamification language sql as $$
  select * from public.user_gamification where user_id = pg_temp.u(n) $$;
create function pg_temp.level(n integer) returns integer language sql as $$
  select l.level_number from public.user_gamification ug join public.levels l on l.id = ug.level_id
  where ug.user_id = pg_temp.u(n) $$;
create function pg_temp.notes(n integer, p_kind text) returns bigint language sql as $$
  select count(*) from public.notifications where user_id = pg_temp.u(n) and kind = p_kind $$;
create function pg_temp.has_badge(n integer, p_code text) returns boolean language sql as $$
  select exists (select 1 from public.user_badges ub join public.badge_catalogue b on b.id = ub.badge_id
                 where ub.user_id = pg_temp.u(n) and b.code = p_code) $$;
-- One hourly row of p_kwh at noon on a Cairo day.
create function pg_temp.day(n integer, p_day date, p_kwh numeric) returns void language sql as $$
  select tests.add_hourly(pg_temp.c(n), tests.cairo(p_day, '12:00'), 1, p_kwh) $$;
create function pg_temp.flag(n integer, p_day date, p_code text) returns void language sql as $$
  insert into public.flagged_readings (device_id, home_id, device_recorded_at, reason_code, group_no, raw_payload, check_day)
  values (pg_temp.c(n), pg_temp.h(n), tests.cairo(p_day), p_code::public.flag_reason_code, 2, '{}', p_day) $$;

create temp table today as select (now() at time zone 'Africa/Cairo')::date as d;

-- ---------------------------------------------------------------------------
-- DB-36: levels at 199/200 and 999/1,000 points, with a level-up notice.
-- ---------------------------------------------------------------------------
select pg_temp.person(1);
select pg_temp.give(1, 199);
select tests.eq('DB-36 199 points: level 1 (Bronze)', pg_temp.level(1), 1);
select tests.eq('DB-36 199 points: total kept', (pg_temp.g(1)).total_points, 199);
select tests.eq('DB-36 the first level is not a level-up', pg_temp.notes(1, 'level_up'), 0);
select pg_temp.give(1, 1);
select tests.eq('DB-36 200 points: level 2 (Silver)', pg_temp.level(1), 2);
select tests.eq('DB-36 200 points: told once', pg_temp.notes(1, 'level_up'), 1);
select pg_temp.give(1, 799);
select tests.eq('DB-36 999 points: level 3 (Gold)', pg_temp.level(1), 3);
select pg_temp.give(1, 1);
select tests.eq('DB-36 1,000 points: level 4 (Platinum)', pg_temp.level(1), 4);
select tests.eq('DB-36 three level-ups told', pg_temp.notes(1, 'level_up'), 3);
select public.recompute_user_gamification(pg_temp.u(1));
select tests.eq('DB-36 recomputing tells nobody again', pg_temp.notes(1, 'level_up'), 3);

-- ---------------------------------------------------------------------------
-- DB-36: streak, multiplier capped at 2.0, frozen days.
-- Goal 30 kWh a month = 1 kWh a day. Dates are relative to today, the day the
-- points trigger recomputes from.
-- ---------------------------------------------------------------------------
select pg_temp.person(2, 30);
select pg_temp.day(2, (select d from today) - k, 0.5) from generate_series(1, 25) k;
select public.recompute_user_gamification(pg_temp.u(2));
select tests.eq('DB-36 25 days under the goal: streak 25', (pg_temp.g(2)).current_streak, 25);
select tests.eq('DB-36 multiplier capped at 2.0', (pg_temp.g(2)).streak_multiplier, 2.0);
select public.check_user_badges(pg_temp.u(2));
select tests.ok('DB-36 streak_7 badge', pg_temp.has_badge(2, 'streak_7'));
select tests.eq('DB-36 streak_7 pays 50 points',
  (select sum(points) from public.points where user_id = pg_temp.u(2) and source = 'badge'), 50);
select tests.eq('DB-36 badge notice', pg_temp.notes(2, 'badge'), 1);
-- Day 5 over the goal breaks the streak at 4; the longest stays 25.
update public.hourly_summaries set energy_kwh = 1.5
where device_id = pg_temp.c(2) and hour_start = tests.cairo((select d from today) - 5, '12:00');
select public.recompute_user_gamification(pg_temp.u(2));
select tests.eq('DB-36 a day over the goal: streak 4', (pg_temp.g(2)).current_streak, 4);
select tests.eq('DB-36 multiplier 1.4', (pg_temp.g(2)).streak_multiplier, 1.4);
select tests.eq('DB-36 longest streak kept', (pg_temp.g(2)).longest_streak, 25);
select tests.eq('DB-36 streak_7 is not awarded twice',
  (select count(*) from public.user_badges where user_id = pg_temp.u(2)), 1);

-- Frozen days: day 3 over the goal but a power cut, day 6 missing but offline.
-- Neither counts nor breaks the streak; day 11 has no data and no flag.
select pg_temp.person(3, 30);
select pg_temp.day(3, (select d from today) - k, case when k = 3 then 5 else 0.5 end)
from generate_series(1, 10) k where k <> 6;
select pg_temp.flag(3, (select d from today) - 3, 'house_outage');
select pg_temp.flag(3, (select d from today) - 6, 'device_offline');
select public.recompute_user_gamification(pg_temp.u(3));
select tests.eq('DB-36 frozen days skipped: streak 8', (pg_temp.g(3)).current_streak, 8);
-- The same days without the flags: day 3 ends the streak at 2.
delete from public.flagged_readings where home_id = pg_temp.h(3);
select public.recompute_user_gamification(pg_temp.u(3));
select tests.eq('DB-36 without the flags: streak 2', (pg_temp.g(3)).current_streak, 2);
-- A flag that is not a freeze code does not freeze.
select pg_temp.flag(3, (select d from today) - 3, 'gap');
select public.recompute_user_gamification(pg_temp.u(3));
select tests.eq('DB-36 a gap flag does not freeze', (pg_temp.g(3)).current_streak, 2);
-- No goal: no streak.
select tests.eq('DB-36 no goal: no streak', coalesce((pg_temp.g(1)).current_streak, 0), 0);

-- ---------------------------------------------------------------------------
-- DB-36: the other badges.
-- ---------------------------------------------------------------------------
select pg_temp.person(4);
select tests.as_user(pg_temp.u(4));
select public.save_calibrated_appliance_with_points(pg_temp.c(4), pg_temp.h(4), 'Kettle', 'single',
  '00000000-0000-0000-0000-0000000000e1', '[{"state_label": "ON", "active_power_w": 2000}]');
select tests.as_owner();
select tests.ok('DB-36 first_steps after the first setup', pg_temp.has_badge(4, 'first_steps'));

insert into public.tips (home_id, rule_id, title, suggested_action)
select pg_temp.h(4), 'goal_pace', 'Tip ' || k, 'Do less' from generate_series(1, 10) k;
select tests.as_user(pg_temp.u(4));
select public.award_tip_points(id) from public.tips where home_id = pg_temp.h(4) and title = 'Tip 1';
select tests.as_owner();
select tests.ok('DB-36 first_saving after the first tip', pg_temp.has_badge(4, 'first_saving'));
select tests.ok('DB-36 no tip_master after one tip', not pg_temp.has_badge(4, 'tip_master'));
select tests.as_user(pg_temp.u(4));
select public.award_tip_points(id) from public.tips where home_id = pg_temp.h(4) and title <> 'Tip 1';
select tests.as_owner();
select tests.ok('DB-36 tip_master after ten tips', pg_temp.has_badge(4, 'tip_master'));
select tests.eq('DB-36 badge points: 20 + 30 + 100',
  (select sum(points) from public.points where user_id = pg_temp.u(4) and source = 'badge'), 150);
select tests.eq('DB-36 one notice per badge', pg_temp.notes(4, 'badge'), 3);
select tests.ok('DB-36 a badge is awarded once', not public.award_badge(pg_temp.u(4), 'first_steps'));
select tests.ok('DB-36 an unknown badge is not awarded', not public.award_badge(pg_temp.u(4), 'no_such_badge'));
update public.badge_catalogue set is_active = false where code = 'goal_met';
select tests.ok('DB-36 an inactive badge is not awarded', not public.award_badge(pg_temp.u(4), 'goal_met'));
update public.badge_catalogue set is_active = true where code = 'goal_met';
select tests.eq('DB-36 badge points unchanged',
  (select sum(points) from public.points where user_id = pg_temp.u(4) and source = 'badge'), 150);

-- goal_met, baseline_ace and the budget award at the close of a cycle. The
-- February 2026 cycle (1 February to 1 March) closes on 28 February.
-- Home 5: 10 kWh a day in the 28 days before, 5 kWh a day in February (140 kWh,
-- 139.00 EGP), goal 200 kWh, budget 1,000 EGP: every award.
-- Home 6: 5 kWh every day (no saving against its usual), goal 100 kWh,
-- budget 100 EGP: none.
-- Home 7: only 6 days of history before the cycle: no baseline_ace.
-- Homes 8 and 9: home 5's pattern, but the meter reported on only 22 and 23 of
-- February's 28 days (the cut is 80%, 22.4 days): 8 gets nothing, 9 gets all.
-- Home 2 (above) had no meter in February: nothing.
select pg_temp.person(5, 200, 1000);
select pg_temp.person(6, 100, 100);
select pg_temp.person(7, 200, 1000);
select pg_temp.person(8, 200, 1000);
select pg_temp.person(9, 200, 1000);
select pg_temp.day(n, d::date, case when d < '2026-02-01' then 10 else 5 end)
from generate_series(8, 9) n, generate_series(date '2026-01-04', date '2026-02-28', interval '1 day') d
where d < '2026-02-01' or extract(day from d) > (case n when 8 then 6 else 5 end);
select pg_temp.day(n, d::date, case when n = 5 and d < '2026-02-01' then 10 else 5 end)
from generate_series(5, 6) n, generate_series(date '2026-01-04', date '2026-02-28', interval '1 day') d;
select pg_temp.day(7, d::date, case when d < '2026-02-01' then 10 else 5 end)
from generate_series(date '2026-01-26', date '2026-02-28', interval '1 day') d;

select public.award_daily_points('2026-02-27');
select tests.ok('DB-36 no cycle awards before the last day',
  not pg_temp.has_badge(5, 'goal_met') and not pg_temp.has_badge(5, 'baseline_ace')
  and not exists (select 1 from public.points where user_id = pg_temp.u(5) and source = 'budget_goal'));
select public.award_daily_points('2026-02-28');
select tests.ok('DB-36 goal_met at the cycle close', pg_temp.has_badge(5, 'goal_met'));
select tests.ok('DB-36 baseline_ace at the cycle close', pg_temp.has_badge(5, 'baseline_ace'));
select tests.eq('DB-36 budget award 100 points once',
  (select sum(points) from public.points
    where user_id = pg_temp.u(5) and source = 'budget_goal' and idempotency_key = 'budget:' || pg_temp.h(5) || ':2026-02-01'), 100);
select tests.ok('DB-36 over the goal and budget: no awards',
  not pg_temp.has_badge(6, 'goal_met') and not pg_temp.has_badge(6, 'baseline_ace')
  and not exists (select 1 from public.points where user_id = pg_temp.u(6) and source = 'budget_goal'));
select tests.ok('DB-36 under a week of history: no baseline_ace, goal_met still',
  not pg_temp.has_badge(7, 'baseline_ace') and pg_temp.has_badge(7, 'goal_met'));
select tests.ok('DB-36 readings on 22 of 28 days: no cycle awards',
  not pg_temp.has_badge(8, 'goal_met') and not pg_temp.has_badge(8, 'baseline_ace')
  and not exists (select 1 from public.points where user_id = pg_temp.u(8) and source = 'budget_goal'));
select tests.ok('DB-36 readings on 23 of 28 days: every cycle award',
  pg_temp.has_badge(9, 'goal_met') and pg_temp.has_badge(9, 'baseline_ace')
  and exists (select 1 from public.points where user_id = pg_temp.u(9) and source = 'budget_goal'));
select tests.ok('DB-36 no meter in the cycle: no cycle awards',
  not pg_temp.has_badge(2, 'goal_met') and not pg_temp.has_badge(2, 'baseline_ace'));
-- The streak points that day: 28 days under the goal, multiplier 2.0, 5 x 2.
select tests.eq('DB-36 streak points with the multiplier',
  (select points from public.points where idempotency_key = 'streak:' || pg_temp.h(5) || ':2026-02-28'), 10);

create temp table pts_before as select count(*) as n, sum(points) as s from public.points;
select public.award_daily_points('2026-02-28');
select tests.ok('DB-36 the same night again adds nothing',
  (select count(*) = (select n from pts_before) and sum(points) = (select s from pts_before) from public.points));

-- ---------------------------------------------------------------------------
-- DB-37: nightly saving points and flagged days. Goal 30 kWh: 1 kWh a day.
-- ---------------------------------------------------------------------------
-- One home per freeze code, each 0.5 kWh on 10 March and flagged that day, and
-- one home flagged only for a short gap.
select pg_temp.person(n, 30) from generate_series(10, 14) n;
select pg_temp.day(n, '2026-03-10', 0.5) from generate_series(10, 14) n;
select pg_temp.day(10, '2026-03-09', 0.5);
select pg_temp.flag(10, '2026-03-10', 'flat_zero');
select pg_temp.flag(11, '2026-03-10', 'house_outage');
select pg_temp.flag(12, '2026-03-10', 'device_offline');
select pg_temp.flag(13, '2026-03-10', 'fake_saving');
select pg_temp.flag(14, '2026-03-10', 'gap');
select public.award_daily_points('2026-03-10');
select public.award_daily_points('2026-03-09');
create function pg_temp.streak_pts(n integer, p_day date) returns bigint language sql as $$
  select count(*) from public.points where idempotency_key = 'streak:' || pg_temp.h(n) || ':' || p_day $$;
select tests.eq('DB-37 flat_zero day: no points', pg_temp.streak_pts(10, '2026-03-10'), 0);
select tests.eq('DB-37 house_outage day: no points', pg_temp.streak_pts(11, '2026-03-10'), 0);
select tests.eq('DB-37 device_offline day: no points', pg_temp.streak_pts(12, '2026-03-10'), 0);
select tests.eq('DB-37 fake_saving day: no points', pg_temp.streak_pts(13, '2026-03-10'), 0);
select tests.eq('DB-37 a gap flag does not withhold points', pg_temp.streak_pts(14, '2026-03-10'), 1);
select tests.eq('DB-37 the unflagged day before earns them', pg_temp.streak_pts(10, '2026-03-09'), 1);

-- Baseline points: a day under 90 percent of the 28-day average.
select pg_temp.person(15);  -- 8 kWh against 10: points
select pg_temp.person(16);  -- 9.5 kWh against 10: none
select pg_temp.person(17);  -- 8 kWh, only 6 days of history: none
select pg_temp.day(n, '2026-03-10'::date - k, 10) from generate_series(15, 16) n, generate_series(1, 28) k;
select pg_temp.day(17, '2026-03-10'::date - k, 10) from generate_series(1, 6) k;
select pg_temp.day(15, '2026-03-10', 8);
select pg_temp.day(16, '2026-03-10', 9.5);
select pg_temp.day(17, '2026-03-10', 8);
select public.award_daily_points('2026-03-10');
create function pg_temp.base_pts(n integer) returns bigint language sql as $$
  select coalesce(sum(points), 0) from public.points where idempotency_key = 'baseline:' || pg_temp.h(n) || ':2026-03-10' $$;
select tests.eq('DB-37 80 percent of usual: 10 points', pg_temp.base_pts(15), 10);
select tests.eq('DB-37 95 percent of usual: none', pg_temp.base_pts(16), 0);
select tests.eq('DB-37 6 days of history: none', pg_temp.base_pts(17), 0);
select pg_temp.flag(15, '2026-03-10', 'flat_zero');
delete from public.points where idempotency_key = 'baseline:' || pg_temp.h(15) || ':2026-03-10';
select public.award_daily_points('2026-03-10');
select tests.eq('DB-37 a frozen day earns no baseline points either', pg_temp.base_pts(15), 0);

-- The nightly jobs are closed to the app.
select tests.as_user(pg_temp.u(15));
select tests.refused('DB-37 a user runs the awards', $q$select public.award_daily_points('2026-03-10')$q$);
select tests.refused('DB-37 a user awards a badge', format('select public.award_badge(%L, %L)', pg_temp.u(15), 'goal_met'));
select tests.refused('DB-37 a user recomputes', format('select public.recompute_user_gamification(%L)', pg_temp.u(15)));
select tests.as_owner();

-- ---------------------------------------------------------------------------
-- DB-38: redeeming a reward.
-- ---------------------------------------------------------------------------
select pg_temp.person(20);
select pg_temp.give(20, 100, 'complaint');
select tests.add_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
insert into public.partner_rewards (id, partner_name, title, points_cost, is_active)
values ('00000000-0000-0000-0000-0000000000f1', 'Bookshop', 'Voucher', 60, true),
       ('00000000-0000-0000-0000-0000000000f2', 'Cafe', 'Coffee', 10, false);
create function pg_temp.balance(n integer) returns bigint language sql as $$
  select (select coalesce(sum(points), 0) from public.points where user_id = pg_temp.u(n))
       - (select coalesce(sum(points_spent), 0) from public.reward_redemptions
           where user_id = pg_temp.u(n) and status <> 'cancelled') $$;

select tests.as_user(pg_temp.u(20));
select public.redeem_reward('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000aaa1') as first_id \gset
select tests.ok('DB-38 the same request returns the same redemption',
  public.redeem_reward('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000aaa1') = :'first_id');
select tests.refused('DB-38 too few points for a second voucher',
  $q$select public.redeem_reward('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000aaa2')$q$);
select tests.refused('DB-38 an inactive reward',
  $q$select public.redeem_reward('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-00000000aaa3')$q$);
select tests.refused('DB-38 no request id',
  $q$select public.redeem_reward('00000000-0000-0000-0000-0000000000f1', null)$q$);
select tests.refused('DB-38 a redemption inserted directly (DB-41)',
  format($q$insert into public.reward_redemptions (user_id, reward_id, points_spent) values (%L, %L, 1)$q$,
         pg_temp.u(20), '00000000-0000-0000-0000-0000000000f1'));
select tests.denied('DB-38 the user marks it issued', 'update public.reward_redemptions set status = ''issued''');
select tests.denied('DB-38 the user deletes it', 'delete from public.reward_redemptions');
select tests.eq('DB-38 the user sees their redemption', tests.visible('public.reward_redemptions'), 1);
select tests.as_anon();
select tests.refused('DB-38 anonymous redeems',
  $q$select public.redeem_reward('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000aaa4')$q$);
select tests.as_owner();
select tests.eq('DB-38 one redemption recorded', (select count(*) from public.reward_redemptions), 1);
select tests.eq('DB-38 balance 100 - 60', pg_temp.balance(20), 40);

select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.refused('DB-38 the admin changes the points spent',
  'update public.reward_redemptions set points_spent = 1');
select tests.allowed('DB-38 the admin cancels it', 'update public.reward_redemptions set status = ''cancelled''');
select tests.as_owner();
select tests.eq('DB-38 a cancelled redemption gives the points back', pg_temp.balance(20), 100);
select tests.as_user(pg_temp.u(20));
select tests.ok('DB-38 a new request works again',
  public.redeem_reward('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000aaa2') is not null);
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.allowed('DB-38 the admin marks it issued',
  'update public.reward_redemptions set status = ''issued'' where status = ''pending''');
select tests.as_owner();
select tests.eq('DB-38 balance 40 again', pg_temp.balance(20), 40);

-- ---------------------------------------------------------------------------
-- DB-36: nicknames and the leaderboard (this month's points).
-- ---------------------------------------------------------------------------
select tests.as_user(pg_temp.u(1));
select tests.allowed('DB-36 a user sets a nickname',
  format('update public.user_gamification set nickname = %L where user_id = %L', 'Bolt', pg_temp.u(1)));
select tests.refused('DB-36 a user cannot set their own points',
  format('update public.user_gamification set total_points = 99999 where user_id = %L', pg_temp.u(1)));
select tests.denied('DB-36 a user cannot rename someone else',
  format('update public.user_gamification set nickname = %L where user_id = %L', 'Nope', pg_temp.u(2)));
select tests.as_user(pg_temp.u(2));
select tests.refused('DB-36 nicknames are unique',
  format('update public.user_gamification set nickname = %L where user_id = %L', 'Bolt', pg_temp.u(2)));
select tests.allowed('DB-36 a second nickname',
  format('update public.user_gamification set nickname = %L where user_id = %L', 'Spark', pg_temp.u(2)));
create temp table board as select * from public.v_leaderboard;
select tests.as_owner();
select tests.eq('DB-36 leaderboard lists only people with a nickname', (select count(*) from board), 2);
select tests.ok('DB-36 leaderboard order and points',
  (select array_agg(nickname || ':' || month_points || ':' || rank order by rank) = array['Bolt:1000:1', 'Spark:50:2'] from board));
select tests.ok('DB-36 leaderboard shows the level', (select level_name = 'Platinum' from board where nickname = 'Bolt'));
select tests.ok('DB-36 leaderboard has no user ids',
  not exists (select 1 from information_schema.columns
              where table_schema = 'public' and table_name = 'v_leaderboard' and column_name in ('user_id', 'email')));
select tests.as_anon();
select tests.ok('DB-36 leaderboard closed to anonymous', tests.visible('public.v_leaderboard') = -1);
select tests.as_owner();

rollback;
