-- Questions go to everyone, newest first, and are forgotten after two days without an answer.
-- Also: a theme chosen when asking, and a notification when someone answers.
create extension if not exists pg_net;

alter table wk.questions add column theme text not null default '' check (char_length(theme) <= 30);
alter table wk.questions drop constraint questions_body_check, add constraint questions_body_check check (char_length(body) between 3 and 700);
create index questions_newest on wk.questions (created_at desc);
alter table wk.profiles
  add column last_open_at timestamptz not null default now(),
  add column alert_answers boolean not null default true;
comment on table wk.recipients is 'Questions someone skipped or reported. (Before questions went to everyone, also who each one was sent to.)';

create table wk.devices (
  token text primary key check (token ~ '^[0-9a-f]{32,200}$'),
  user_id uuid not null references wk.profiles (id) on delete cascade,
  sandbox boolean not null default false, -- true for builds run from Xcode
  updated_at timestamptz not null default now()
);
create index devices_user on wk.devices (user_id);

create table wk.pushes (
  id bigint generated always as identity primary key,
  user_id uuid not null references wk.profiles (id) on delete cascade,
  body text not null,
  tab text not null, -- where a tap goes
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  result text
);
create index pushes_user on wk.pushes (user_id);
create index pushes_waiting on wk.pushes (created_at) where sent_at is null;
alter table wk.devices enable row level security;
alter table wk.pushes enable row level security;
revoke all on wk.devices, wk.pushes from public, anon, authenticated;

-- ---------- who sees what ----------
-- Real people and the App Review demo never see each other's questions.
create function wk.same_world(a uuid, b uuid) returns boolean language sql stable set search_path = '' as $$
  select (select p.is_demo from wk.profiles p where p.id = a) = (select p.is_demo from wk.profiles p where p.id = b);
$$;

-- Open for two days. Demo questions stay open, because a review can take longer.
create function wk.is_open(q wk.questions) returns boolean language sql stable set search_path = '' as $$
  select q.hidden_at is null and (q.created_at > now() - interval '2 days' or (select p.is_demo from wk.profiles p where p.id = q.asker));
$$;

create or replace function wk.behind(viewer uuid, kind text, target uuid, out who uuid, out known boolean, out body text)
language plpgsql stable set search_path = '' as $$
begin
  if kind = 'question' then
    select q.asker, exists (select 1 from wk.answers a where a.question_id = q.id and a.author = viewer and a.read_at is not null), q.body
      into who, known, body from wk.questions q where q.id = target and q.asker <> viewer and wk.same_world(viewer, q.asker);
  elsif kind = 'answer' then
    select a.author, a.reaction is not null, a.body into who, known, body
      from wk.answers a join wk.questions q on q.id = a.question_id where a.id = target and q.asker = viewer and a.read_at is not null;
  elsif kind = 'person' then
    select p.id, true, concat_ws(' | ', p.name, p.username, p.place, p.bio, array_to_string(p.loves, ', ')) into who, known, body from wk.profiles p where p.id = target and p.id <> viewer;
  end if;
  if who is null then raise exception 'That isn''t available any more.'; end if;
end $$;

create or replace function public.wk_feed() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := wk.uid();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'body', x.body, 'topic', x.topic, 'theme', x.theme) order by x.created_at desc), '[]') from (
    select q.* from wk.questions q
    where q.asker <> u and wk.is_open(q) and wk.same_world(u, q.asker) and not wk.cut_off(u, q.asker)
      and not exists (select 1 from wk.recipients r where r.question_id = q.id and r.user_id = u and r.skipped is not null)
      and not exists (select 1 from wk.answers a where a.question_id = q.id and a.author = u)
    order by q.created_at desc limit 200) x);
end $$;

create or replace function public.wk_skip_question(question uuid, reason text default '') returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into wk.recipients (question_id, user_id, skipped) select q.id, wk.uid(), left(coalesce(reason, ''), 20) from wk.questions q where q.id = question
    on conflict (question_id, user_id) do update set skipped = excluded.skipped;
end $$;

create or replace function public.wk_send_answer(question uuid, body text, how int default 0) returns void language plpgsql security definer set search_path = '' as $$
declare u uuid := wk.uid(); a uuid;
begin
  if char_length(btrim(wk_send_answer.body)) not between 1 and 280 then raise exception 'Answers are 1 to 280 characters.'; end if;
  perform wk.check_text(wk_send_answer.body);
  select q.asker into a from wk.questions q
    where q.id = question and q.asker <> u and wk.is_open(q) and wk.same_world(u, q.asker) and not wk.cut_off(u, q.asker);
  if a is null then raise exception 'That question is closed.'; end if;
  insert into wk.answers (question_id, author, body, how, read_at, reaction)
    select question, u, btrim(wk_send_answer.body), wk_send_answer.how, case when p.is_demo then now() end, case when p.is_demo then 'up' end from wk.profiles p where p.id = a;
exception when unique_violation then raise exception 'You already answered that one.';
end $$;

drop function public.wk_ask(text, int, text);
create function public.wk_ask(body text, topic text default '', theme text default '') returns uuid language plpgsql security definer set search_path = '' as $$
declare u uuid := wk.uid(); q uuid; f uuid; t text := left(btrim(regexp_replace(coalesce(wk_ask.theme, ''), '\s+', ' ', 'g')), 30);
begin
  if char_length(btrim(wk_ask.body)) not between 3 and 700 then raise exception 'Questions are 3 to 700 characters.'; end if;
  perform wk.check_text(wk_ask.body, t);
  if (select count(*) from wk.questions x where x.asker = u and x.created_at > now() - interval '1 day') >= 20 then raise exception 'That''s 20 today. Try again tomorrow.'; end if;
  -- Forget anyone's questions that went two days without an answer.
  delete from wk.questions x where not wk.is_open(x) and x.hidden_at is null and not exists (select 1 from wk.answers a where a.question_id = x.id);
  insert into wk.questions (asker, body, topic, theme) values (u, btrim(wk_ask.body), coalesce(wk_ask.topic, ''), t) returning id into q;
  -- The App Review demo account gets a sample reply, so the whole flow can be tried by one person.
  if (select p.is_demo from wk.profiles p where p.id = u) then
    select p.id into f from wk.profiles p where p.is_demo and p.id <> u order by random() limit 1;
    insert into wk.answers (question_id, author, body, how) values (q, f, 'Sample reply. Open it, then react to see who wrote it.', 2);
  end if;
  return q;
end $$;

create or replace function public.wk_my_questions() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := wk.uid();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'body', q.body, 'topic', q.topic, 'open', wk.is_open(q),
      'answers', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'read', a.read_at is not null, 'reaction', a.reaction,
          'body', case when a.read_at is not null then a.body end, 'how', case when a.read_at is not null then a.how end,
          'author', case when a.reaction is not null then wk.mini(a.author) end) order by a.created_at), '[]')
        from wk.answers a where a.question_id = q.id and a.hidden_at is null and not a.asker_hid and not wk.cut_off(u, a.author))
    ) order by q.created_at desc), '[]') from wk.questions q
    where q.asker = u and q.hidden_at is null and (wk.is_open(q) or exists (select 1 from wk.answers a where a.question_id = q.id)));
end $$;

create or replace function public.wk_report(kind text, target uuid, reason text, note text default '') returns void language plpgsql security definer set search_path = '' as $$
declare u uuid := wk.uid(); b record;
begin
  if (select count(*) from wk.reports r where r.reporter = u and r.created_at > now() - interval '1 day') >= 50 then raise exception 'Too many reports today. Email us instead.'; end if;
  select * into b from wk.behind(u, wk_report.kind, target);
  insert into wk.reports (reporter, subject, kind, target_id, body, reason, note) values (u, b.who, wk_report.kind, target, b.body, left(coalesce(wk_report.reason, ''), 40), left(coalesce(wk_report.note, ''), 500));
  if wk_report.kind = 'question' then perform public.wk_skip_question(target, 'reported');
  elsif wk_report.kind = 'answer' then update wk.answers a set asker_hid = true where a.id = target; end if;
  if wk_report.kind = 'question' and (select count(distinct r.reporter) from wk.reports r where r.kind = 'question' and r.target_id = target) >= 2 then
    update wk.questions q set hidden_at = now() where q.id = target and q.hidden_at is null;
  end if;
end $$;

create or replace function public.wk_me() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p wk.profiles; u uuid := auth.uid();
begin
  if u is null then raise exception 'Please sign in again.'; end if;
  select * into p from wk.profiles where id = u;
  if p.id is null then return null; end if;
  if p.banned_at is not null then return jsonb_build_object('id', u, 'username', p.username, 'name', p.name, 'place', '', 'bio', '', 'loves', '[]'::jsonb, 'up', 0, 'troll', 0, 'banned', true); end if;
  return wk.person(u, u) || jsonb_build_object('banned', false, 'alert_answers', p.alert_answers);
end $$;

-- ---------- notifications ----------
-- Wakes the "push" function, which sends whatever is waiting. A failure here never blocks an answer.
create function wk.wake_push() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform net.http_post(url := 'https://sqhxaxcjlfzriyyeysxo.supabase.co/functions/v1/push', body := '{}'::jsonb);
  return null;
exception when others then return null;
end $$;
create trigger wake_push after insert on wk.pushes for each statement execute function wk.wake_push();

create function wk.tell_asker() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into wk.pushes (user_id, body, tab)
    select p.id, 'Someone answered your question.', 'question' from wk.questions q join wk.profiles p on p.id = q.asker
    where q.id = new.question_id and p.alert_answers and exists (select 1 from wk.devices d where d.user_id = p.id);
  return null;
end $$;
create trigger tell_asker after insert on wk.answers for each row execute function wk.tell_asker();

create function public.wk_opened() returns void language sql security definer set search_path = '' as $$
  update wk.profiles p set last_open_at = now() where p.id = wk.uid();
$$;

create function public.wk_save_device(token text, sandbox boolean default false) returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into wk.devices (token, user_id, sandbox) values (lower(wk_save_device.token), wk.uid(), wk_save_device.sandbox)
    on conflict on constraint devices_pkey do update set user_id = excluded.user_id, sandbox = excluded.sandbox, updated_at = now();
end $$;

create function public.wk_forget_device(token text) returns void language sql security definer set search_path = '' as $$
  delete from wk.devices d where d.token = lower(wk_forget_device.token) and d.user_id = auth.uid();
$$;

create function public.wk_save_alerts(answers boolean) returns void language sql security definer set search_path = '' as $$
  update wk.profiles p set alert_answers = answers where p.id = wk.uid();
$$;

revoke all on function wk.same_world(uuid, uuid), wk.is_open(wk.questions), wk.wake_push(), wk.tell_asker() from public, anon, authenticated;
do $$ declare f text; begin
  foreach f in array array['ask(text,text,text)', 'opened()', 'save_device(text,boolean)', 'forget_device(text)', 'save_alerts(boolean)'] loop
    execute format('revoke all on function public.wk_%s from public, anon', f);
    execute format('grant execute on function public.wk_%s to authenticated', f);
  end loop;
end $$;

update wk.questions q set theme = v.theme from (values ('Is it cheating to use a bread machine?', 'baking'), ('Does everyone secretly hate the first mile of a run?', 'running'),
  ('How do I get birds to visit a new feeder?', 'birds'), ('Does closing all your apps actually do anything?', 'phones')) v (body, theme) where q.body = v.body;
