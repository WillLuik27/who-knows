-- Runs after push.sql. Everyone's clock is set so it is noon, unless a test says otherwise.
\set ON_ERROR_STOP on
delete from wk.questions; delete from wk.pushes; delete from auth.users where email like 'p%@x.test';
create function tst.zone(h int) returns text language sql as $$ select name from pg_timezone_names where name like 'Etc/GMT%' and extract(hour from now() at time zone name) = h limit 1 $$;
insert into auth.users (id, email) select ('00000000-0000-0000-0000-0000000000' || n)::uuid, 'n' || n || '@x.test' from generate_series(30, 33) n;
insert into wk.profiles (id, username, name, last_open_at, loves, tz) select ('00000000-0000-0000-0000-0000000000' || n)::uuid, 'n' || n, 'N' || n, now() - interval '1 day', case n when 31 then array['Food'] when 32 then array['Lisbon'] else '{}' end, tst.zone(12) from generate_series(30, 33) n;
insert into wk.devices (token, user_id) select md5(id::text), id from wk.profiles where username like 'n3%' and username <> 'n30';
create function tst.q(b text, t text, th text, hours int) returns void language sql as $$ insert into wk.questions (asker, body, topic, theme, created_at) values ('00000000-0000-0000-0000-000000000030', b, t, th, now() - make_interval(hours => hours)) $$;
create function tst.got() returns text language sql as $$ select string_agg(p.username || ': ' || s.body, ' | ' order by p.username, s.id) from wk.pushes s join wk.profiles p on p.id = s.user_id $$;

select tst.q('Fresh question', 'food', 'baking', 0); select wk.nudge(0);
select tst.ok(tst.got() is null, 'nothing in the first hour');
select tst.q('Old enough', 'food', 'baking', 2); select wk.nudge(0);
select tst.ok(tst.got() = 'n31: Someone''s asking about baking. You''d know.', 'only the person who knows food');
select tst.q('Another', 'food', 'soup', 3); select wk.nudge(0);
select tst.ok((select count(*) from wk.pushes) = 1, 'at most one a day');
select tst.q('Where in town?', 'travel', 'Lisbon', 3); select wk.nudge(0);
select tst.ok(tst.got() ~ 'n32: Someone''s asking about Lisbon. You''d know.', 'a place from the profile counts');
select wk.nudge(1);
select tst.ok(tst.got() ~ 'n33: Maybe you can help. Someone''s asking about (baking|soup|Lisbon)\.' and (select count(*) from wk.pushes) = 3, 'a random one for someone else');
update wk.pushes set created_at = now() - interval '1 day'; select wk.nudge(1);
select tst.ok((select count(*) from wk.pushes where kind = 'random') = 3 and (select count(*) from wk.pushes p join wk.profiles x on x.id = p.user_id where x.username = 'n33') = 1, 'random ones are days apart, and never the same question twice');

delete from wk.pushes; delete from wk.questions; select tst.q('Private thing', 'health', 'rashes', 2);
update wk.profiles set loves = '{Health}', tz = tst.zone(3) where username = 'n31'; select wk.nudge(0);
select tst.ok(tst.got() is null, 'nothing at night');
update wk.profiles set tz = tst.zone(12), last_open_at = now() where username = 'n31'; select wk.nudge(0);
select tst.ok(tst.got() is null, 'nothing just after using the app');
update wk.profiles set last_open_at = now() - interval '5 hours', alert_nudges = false where username = 'n31'; select wk.nudge(0);
select tst.ok(tst.got() is null, 'can be turned off');
update wk.profiles set alert_nudges = true where username = 'n31'; select wk.nudge(0);
select tst.ok(tst.got() = 'n31: Someone''s asking about health. You''d know.', 'personal topics never show the theme');

-- knowing a topic from answers alone
delete from wk.pushes; delete from wk.questions; select tst.q('Seed', 'tech', 'phones', 30);
insert into wk.answers (question_id, author, body, reaction, read_at) select id, '00000000-0000-0000-0000-000000000033', 'Yes', 'up', now() from wk.questions;
select tst.q('Next', 'tech', 'laptops', 2); select wk.nudge(0);
select tst.ok(tst.got() ~ 'n33: Someone''s asking about laptops. You''d know.' and (select count(*) from wk.pushes where kind <> 'answer') = 1, 'one thumbs up in a topic is enough');
insert into wk.answers (question_id, author, body) select id, '00000000-0000-0000-0000-000000000031', 'Got it' from wk.questions where body = 'Next'; update wk.pushes set created_at = now() - interval '2 days', question_id = null; select wk.nudge(1);
select tst.ok((select count(*) from wk.pushes where kind = 'random') = 0, 'answered questions are left alone');
select set_config('request.uid', '00000000-0000-0000-0000-000000000033', false); set role authenticated;
select public.wk_save_device(repeat('ef', 32), false, 'Europe/Paris'); select public.wk_save_device(repeat('ef', 32), false, 'Not/AZone'); select public.wk_save_alerts(true, false);
reset role; select tst.ok((select tz = 'Europe/Paris' and not alert_nudges from wk.profiles where username = 'n33'), 'time zone and choice are saved');
