-- DB-39 news feeds and items, DB-42 push tokens.
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.

begin;

select tests.add_user('00000000-0000-0000-0000-00000000a001');                       -- user A
select tests.add_user('00000000-0000-0000-0000-00000000a002');                       -- user B
select tests.add_user('00000000-0000-0000-0000-00000000a0ad', 'app_admin');          -- admin
select tests.add_user('00000000-0000-0000-0000-00000000a0e1', 'technician');         -- technician

-- ---------------------------------------------------------------------------
-- DB-39: news feeds (admin-listed) and items (written by fetch-news).
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-00000000a0ad', 'app_admin');
select tests.allowed('DB-39 the admin adds a feed',
  $q$insert into public.news_feeds (id, name, url) values
     ('00000000-0000-0000-0000-0000000000f1', 'Ahram energy', 'https://example.org/energy.rss')$q$);
select tests.allowed('DB-39 an http feed is accepted',
  $q$insert into public.news_feeds (name, url) values ('Old site', 'HTTP://example.net/feed')$q$);
select tests.refused('DB-39 a feed without http(s)',
  $q$insert into public.news_feeds (name, url) values ('Bad', 'ftp://example.org/feed')$q$);
select tests.refused('DB-39 a feed with a script url',
  $q$insert into public.news_feeds (name, url) values ('Bad', 'javascript:alert(1)')$q$);
select tests.refused('DB-39 the same feed twice',
  $q$insert into public.news_feeds (name, url) values ('Again', 'https://example.org/energy.rss')$q$);
select tests.allowed('DB-39 the admin pauses a feed',
  $q$update public.news_feeds set is_active = false where name = 'Old site'$q$);
select tests.allowed('DB-39 the admin removes a feed',
  $q$delete from public.news_feeds where name = 'Old site'$q$);

-- fetch-news runs as the service role and inserts with "on conflict do nothing".
select tests.as_service();
select tests.allowed('DB-39 the service stores an English item',
  $q$insert into public.news_items (feed_id, title, link, language, matched_keywords)
     values ('00000000-0000-0000-0000-0000000000f1', 'Tariff update', 'https://example.org/a', 'en', '{tariff}')
     on conflict (link) do nothing$q$);
select tests.allowed('DB-39 the service stores an Arabic item',
  $q$insert into public.news_items (feed_id, title, link, language, matched_keywords)
     values ('00000000-0000-0000-0000-0000000000f1', 'انقطاع الكهرباء', 'https://example.org/b', 'ar', '{انقطاع}')
     on conflict (link) do nothing$q$);
select tests.allowed('DB-39 the same link again is skipped',
  $q$insert into public.news_items (feed_id, title, link, language)
     values ('00000000-0000-0000-0000-0000000000f1', 'Tariff update (edited)', 'https://example.org/a', 'en')
     on conflict (link) do nothing$q$, 0);
select tests.refused('DB-39 the same link without on conflict',
  $q$insert into public.news_items (title, link, language) values ('Dup', 'https://example.org/a', 'en')$q$);
select tests.refused('DB-39 a language other than ar or en',
  $q$insert into public.news_items (title, link, language) values ('Bonjour', 'https://example.org/c', 'fr')$q$);
select tests.refused('DB-39 an item without a title',
  $q$insert into public.news_items (link, language) values ('https://example.org/d', 'en')$q$);
select tests.as_owner();
select tests.eq('DB-39 stored once per link', (select count(*) from public.news_items where link = 'https://example.org/a'), 1);
select tests.eq_text('DB-39 the first title is kept',
  (select title from public.news_items where link = 'https://example.org/a'), 'Tariff update');
select tests.eq_text('DB-39 Arabic text kept as written',
  (select title from public.news_items where link = 'https://example.org/b'), 'انقطاع الكهرباء');
select tests.eq('DB-39 never an area alert', (select count(*) from public.notifications), 0);

-- A removed feed keeps its items.
delete from public.news_feeds where id = '00000000-0000-0000-0000-0000000000f1';
select tests.eq('DB-39 items outlive their feed', (select count(*) from public.news_items where feed_id is null), 2);

-- Who reads and writes the news.
select tests.as_user('00000000-0000-0000-0000-00000000a0ad', 'app_admin');
select tests.eq('DB-39 the admin reads the items', tests.visible('public.news_items'), 2);
select tests.allowed('DB-39 the admin deletes an item', $q$delete from public.news_items where link = 'https://example.org/b'$q$);
select tests.as_user('00000000-0000-0000-0000-00000000a001');
select tests.eq('DB-39 a user reads no feeds', tests.visible('public.news_feeds'), 0);
select tests.eq('DB-39 a user reads no items', tests.visible('public.news_items'), 0);
select tests.refused('DB-39 a user adds a feed',
  $q$insert into public.news_feeds (name, url) values ('Mine', 'https://example.org/mine')$q$);
select tests.refused('DB-39 a user adds an item',
  $q$insert into public.news_items (title, link, language) values ('Mine', 'https://example.org/m', 'en')$q$);
select tests.denied('DB-39 a user deletes an item', 'delete from public.news_items');
select tests.as_user('00000000-0000-0000-0000-00000000a0e1', 'technician');
select tests.eq('DB-39 a technician reads no items', tests.visible('public.news_items'), 0);
select tests.refused('DB-39 a technician adds a feed',
  $q$insert into public.news_feeds (name, url) values ('Tech', 'https://example.org/tech')$q$);
select tests.as_anon();
select tests.eq('DB-39 anonymous reads no feeds', tests.visible('public.news_feeds'), -1);
select tests.eq('DB-39 anonymous reads no items', tests.visible('public.news_items'), -1);
select tests.as_owner();

-- Retention: items older than 90 days go; the news job never touches feeds.
update public.news_items set fetched_at = now() - interval '91 days';
insert into public.news_items (title, link, language) values ('Fresh', 'https://example.org/e', 'en');
select tests.eq('DB-39 cleanup removes items over 90 days', public.cleanup_old_news(), 1);
select tests.eq('DB-39 the fresh item stays', (select count(*) from public.news_items), 1);

-- ---------------------------------------------------------------------------
-- DB-42: push tokens.
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-00000000a001');
select public.register_push_token('token-a-android', 'android');
select public.register_push_token('token-a-web', 'web');
select public.register_push_token('token-a-android', 'android');
select tests.eq('DB-42 a user registers two phones, once each', tests.visible('public.push_tokens'), 2);
select tests.refused('DB-42 an unknown platform', $q$select public.register_push_token('token-x', 'windows')$q$);
select tests.refused('DB-42 an empty token', $q$select public.register_push_token('', 'android')$q$);
select tests.refused('DB-42 a null token', $q$select public.register_push_token(null, 'android')$q$);
select tests.refused('DB-42 a null platform', $q$select public.register_push_token('token-y', null)$q$);
select tests.refused('DB-42 a token stored for someone else directly',
  $q$insert into public.push_tokens (token, user_id, platform)
     values ('token-forged', '00000000-0000-0000-0000-00000000a002', 'android')$q$);
select tests.allowed('DB-42 a token stored for oneself directly',
  $q$insert into public.push_tokens (token, user_id, platform)
     values ('token-a-ios', '00000000-0000-0000-0000-00000000a001', 'ios')$q$);
select tests.refused('DB-42 a user hands a token to someone else',
  $q$update public.push_tokens set user_id = '00000000-0000-0000-0000-00000000a002' where token = 'token-a-ios'$q$);

select tests.as_user('00000000-0000-0000-0000-00000000a002');
select public.register_push_token('token-b-ios', 'ios');
select tests.eq('DB-42 user B sees only their own token', tests.visible('public.push_tokens'), 1);
select tests.denied('DB-42 user B deletes user A''s token',
  $q$delete from public.push_tokens where token = 'token-a-web'$q$);
select tests.denied('DB-42 user B edits user A''s token',
  $q$update public.push_tokens set platform = 'ios' where token = 'token-a-web'$q$);
-- A shared phone: user B signs in on user A's Android phone.
select public.register_push_token('token-a-android', 'android');
select tests.eq('DB-42 the shared phone moves to user B', tests.visible('public.push_tokens'), 2);
select tests.allowed('DB-42 user B signs out on that phone',
  $q$delete from public.push_tokens where token = 'token-a-android'$q$);

select tests.as_user('00000000-0000-0000-0000-00000000a001');
select tests.eq('DB-42 user A keeps the web and iOS tokens', tests.visible('public.push_tokens'), 2);
select tests.as_user('00000000-0000-0000-0000-00000000a0ad', 'app_admin');
select tests.eq('DB-42 the admin reads no one''s tokens', tests.visible('public.push_tokens'), 0);
select tests.as_user('00000000-0000-0000-0000-00000000a0e1', 'technician');
select tests.eq('DB-42 a technician reads no one''s tokens', tests.visible('public.push_tokens'), 0);
select tests.as_anon();
select tests.refused('DB-42 anonymous registers a token', $q$select public.register_push_token('token-anon', 'android')$q$);
select tests.eq('DB-42 anonymous reads no tokens', tests.visible('public.push_tokens'), -1);

-- send-push runs as the service role: it reads every token and drops rejected ones.
select tests.as_service();
select tests.eq('DB-42 the service reads every token', (select count(*) from public.push_tokens), 3);
select tests.allowed('DB-42 the service removes a token Firebase rejected',
  $q$delete from public.push_tokens where token = 'token-b-ios'$q$);
select tests.as_owner();

-- A deleted account takes its tokens with it.
delete from auth.users where id = '00000000-0000-0000-0000-00000000a001';
select tests.eq('DB-42 tokens go with the account', (select count(*) from public.push_tokens), 0);

rollback;
