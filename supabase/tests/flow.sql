-- Walks through every rule that matters. Any failure stops the run.
\set ON_ERROR_STOP on
create schema tst;
create function tst.be(n int) returns void language sql as $$ select set_config('request.uid', ('00000000-0000-0000-0000-00000000000' || n), false) $$;
create function tst.ok(b boolean, what text) returns void language plpgsql as $$ begin if b is not true then raise exception 'FAILED: %', what; end if; raise notice 'ok: %', what; end $$;
create function tst.fails(cmd text, expect text) returns void language plpgsql as $$ begin
  begin execute cmd; exception when others then if sqlerrm like expect then raise notice 'ok: refused, %', sqlerrm; return; end if; raise exception 'FAILED: % gave "%"', cmd, sqlerrm; end;
  raise exception 'FAILED: % was allowed', cmd; end $$;
insert into auth.users (id, email) select ('00000000-0000-0000-0000-00000000000' || n)::uuid, 'u' || n || '@x.test' from generate_series(1, 5) n;
insert into auth.identities select id, case when email = 'u5@x.test' then 'email' else 'apple' end, 'sub-' || email from auth.users;
insert into wk.blocked_terms values ('badword'), ('go away forever');
grant usage on schema tst to authenticated; grant execute on all functions in schema tst to authenticated;
set role authenticated;

select tst.be(1);
select tst.ok(public.wk_me() is null, 'no profile yet');
select tst.fails($$select public.wk_feed()$$, 'Finish setting up%');
select tst.fails($$select public.wk_save_profile('ann', 'Ann')$$, 'Please agree%');
select tst.fails($$select public.wk_save_profile('ann', 'B@dw0rd', agreed => true)$$, '%language%');
select public.wk_save_profile('Ann', 'Ann', 'NYC', '', array['Travel', ' ', 'Travel'], true);
select tst.be(2); select tst.fails($$select public.wk_save_profile('ann', 'Bob', agreed => true)$$, '%taken%');
select public.wk_save_profile('bob', 'Bob', 'Queens', agreed => true);
select tst.be(3); select public.wk_save_profile('cat', 'Cat', agreed => true);
select tst.be(4); select public.wk_save_profile('dan', 'Dan', agreed => true);
select tst.be(5); select tst.fails($$select public.wk_save_profile('eve', 'Eve', agreed => true)$$, '%Sign in with Apple%');
select tst.fails($$select * from wk.profiles$$, 'permission denied%');

-- friends
select tst.be(1);
select tst.fails($$select public.wk_ask('Anyone there?')$$, 'Add a friend first%');
select tst.ok(jsonb_array_length(public.wk_search_people('bo')) = 1, 'search finds Bob');
select tst.ok(public.wk_search_people('bo') -> 0 -> 'up' = 'null', 'counts hidden from non-friends');
select tst.ok(jsonb_array_length(public.wk_search_people('%%')) = 0, 'wildcards are not special');
select public.wk_add_friend('00000000-0000-0000-0000-000000000002'), public.wk_add_friend('00000000-0000-0000-0000-000000000003');
select tst.fails($$select public.wk_ask('Still nobody?')$$, 'Add a friend first%');
select tst.be(2); select tst.ok(public.wk_my_people() -> 0 ->> 'relation' = 'incoming', 'Bob sees the request'); select public.wk_add_friend('00000000-0000-0000-0000-000000000001');
select tst.be(3); select public.wk_add_friend('00000000-0000-0000-0000-000000000001');

-- ask, answer, reveal
select tst.be(1);
select tst.fails($$select public.wk_ask('you badwords')$$, '%language%');
select public.wk_ask('Is soup weird at a picnic?', 1, 'food');
select tst.be(4); select tst.ok(public.wk_feed() = '[]', 'strangers get nothing');
select tst.be(2);
select tst.ok(jsonb_array_length(public.wk_feed()) = 1 and public.wk_feed()::text !~* 'ann|0000001', 'Bob gets it with no name');
select set_config('t.q', public.wk_feed() -> 0 ->> 'id', false);
select tst.fails($$select public.wk_send_answer(current_setting('t.q')::uuid, 'go away forever')$$, '%language%');
select public.wk_send_answer(current_setting('t.q')::uuid, 'Only hot soup', 2);
select tst.fails($$select public.wk_send_answer(current_setting('t.q')::uuid, 'again')$$, '%already%');
select tst.ok(public.wk_feed() = '[]' and public.wk_my_answers() -> 0 -> 'asker' = 'null' and public.wk_my_answers()::text !~* 'ann"', 'asker hidden until read');
select tst.be(4); select tst.fails($$select public.wk_send_answer(current_setting('t.q')::uuid, 'me too')$$, '%isn''t open%');
select tst.be(1);
select set_config('t.a', public.wk_my_questions() -> 0 -> 'answers' -> 0 ->> 'id', false);
select tst.ok(public.wk_my_questions()::text !~* 'soup".*bob|only hot|bob', 'answer text and author hidden');
select tst.fails($$select public.wk_react(current_setting('t.a')::uuid, 'up')$$, 'Open the answer%');
select tst.be(2); select tst.fails($$select public.wk_read_answer(current_setting('t.a')::uuid)$$, '%available%');
select tst.be(1); select public.wk_read_answer(current_setting('t.a')::uuid);
select tst.ok(public.wk_my_questions()::text ~ 'Only hot' and public.wk_my_questions()::text !~* 'bob', 'opened: text yes, author no');
select tst.be(2); select tst.ok(public.wk_my_answers() -> 0 -> 'asker' ->> 'name' = 'Ann', 'Bob now knows it was Ann');
select tst.be(1); select public.wk_react(current_setting('t.a')::uuid, 'troll');
select tst.ok(public.wk_my_questions() -> 0 -> 'answers' -> 0 -> 'author' ->> 'name' = 'Bob', 'reacted: author shown');
select tst.be(2); select tst.ok((public.wk_me() ->> 'troll')::int = 1 and (public.wk_me() ->> 'up')::int = 0, 'Bob''s counts');

-- a later friend does not see older questions
select tst.be(4); select public.wk_add_friend('00000000-0000-0000-0000-000000000001');
select tst.be(1); select public.wk_add_friend('00000000-0000-0000-0000-000000000004');
select tst.be(4); select tst.ok(public.wk_feed() = '[]', 'late friend gets no old questions');

-- report and block, name still hidden
select tst.be(3); select public.wk_report('question', current_setting('t.q')::uuid, 'Bullying', 'x');
select tst.ok(public.wk_feed() = '[]', 'reported question disappears');
select public.wk_block('question', current_setting('t.q')::uuid);
select tst.ok(public.wk_my_people() = '[]' and public.wk_my_blocks() -> 0 -> 'person' = 'null', 'blocked while unnamed');
select tst.be(1); select tst.ok(public.wk_search_people('cat') = '[]', 'blocked both ways');
select tst.be(3); select public.wk_unblock((public.wk_my_blocks() -> 0 ->> 'id')::uuid); select tst.ok(public.wk_my_blocks() = '[]', 'unblocked');
select tst.be(1); select public.wk_report('answer', current_setting('t.a')::uuid, 'Spam'); select tst.ok(public.wk_my_questions() -> 0 -> 'answers' = '[]', 'reported answer disappears');
select tst.fails($$select public.wk_report('answer', '00000000-0000-0000-0000-000000000009', 'x')$$, '%available%');

-- moderation, ban, deletion, demo
reset role;
select tst.ok((select count(*) from wk.open_reports) = 2, 'two open reports');
select wk.resolve_report((select report_id from wk.open_reports where kind = 'answer'), true, true);
select tst.be(2); set role authenticated;
select tst.ok((public.wk_me() ->> 'banned')::boolean, 'Bob is suspended'); select tst.fails($$select public.wk_feed()$$, '%suspended%');
select public.wk_delete_me(); reset role;
insert into auth.users (id) values ('00000000-0000-0000-0000-000000000006'); insert into auth.identities values ('00000000-0000-0000-0000-000000000006', 'apple', 'sub-u2@x.test');
select tst.be(6); select tst.fails($$select public.wk_save_profile('bob2', 'Bob', agreed => true)$$, '%suspended%');
select tst.be(1); set role authenticated; select public.wk_delete_me(); reset role;
select tst.ok((select count(*) from wk.questions) = 0 and (select count(*) from wk.reports) = 2 and not exists (select 1 from wk.profiles where username = 'ann'), 'deleting an account clears its content');
select wk.seed_demo('u5@x.test'); select wk.seed_demo('u5@x.test');
select tst.be(5); set role authenticated;
select tst.ok(jsonb_array_length(public.wk_feed()) = 4 and jsonb_array_length(public.wk_my_people()) = 5 and jsonb_array_length(public.wk_my_questions() -> 0 -> 'answers') = 2, 'demo account is filled');
select public.wk_send_answer((public.wk_feed() -> 0 ->> 'id')::uuid, 'Sure'); select tst.ok(public.wk_my_answers() -> 0 ->> 'reaction' = 'up', 'demo friend reacts');
select public.wk_ask('Does this work?'); select tst.ok(jsonb_array_length(public.wk_my_questions() -> 0 -> 'answers') = 1, 'demo friend replies');
select tst.be(4); select tst.ok(public.wk_search_people('maya') = '[]' and public.wk_search_people('app_') = '[]', 'demo people invisible to real users');
reset role;
