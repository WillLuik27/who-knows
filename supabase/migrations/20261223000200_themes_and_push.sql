-- Themes, chosen once when a question is asked, and push notifications.
create extension if not exists pg_net;

alter table wk.questions add column theme text not null default '' check (char_length(theme) <= 30);
alter table wk.profiles
  add column last_open_at timestamptz not null default now(),
  add column unseen int not null default 0, -- questions received since they last opened the app
  add column alert_questions boolean not null default true,
  add column alert_answers boolean not null default true;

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

-- What a notification may say a question is about. Personal topics never show their theme on a lock screen.
create function wk.about(topic text, theme text) returns text language sql immutable set search_path = '' as $$
  select coalesce(' about ' || nullif(case when theme <> '' and topic not in ('health', 'relations', 'money') then theme
    else case topic when 'ent' then 'entertainment' when 'relations' then 'relationships' else topic end end, ''), '');
$$;

-- Wakes the "push" function, which sends whatever is waiting. A failure here never blocks a question or an answer.
create function wk.wake_push() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform net.http_post(url := 'https://sqhxaxcjlfzriyyeysxo.supabase.co/functions/v1/push', body := '{}'::jsonb);
  return null;
exception when others then return null;
end $$;
create trigger wake_push after insert on wk.pushes for each statement execute function wk.wake_push();

create or replace function public.wk_me() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p wk.profiles; u uuid := auth.uid();
begin
  if u is null then raise exception 'Please sign in again.'; end if;
  select * into p from wk.profiles where id = u;
  if p.id is null then return null; end if;
  if p.banned_at is not null then return jsonb_build_object('id', u, 'username', p.username, 'name', p.name, 'place', '', 'bio', '', 'loves', '[]'::jsonb, 'up', 0, 'troll', 0, 'banned', true); end if;
  return wk.person(u, u) || jsonb_build_object('banned', false, 'alert_questions', p.alert_questions, 'alert_answers', p.alert_answers);
end $$;

create or replace function public.wk_feed() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := wk.uid();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'body', x.body, 'urgency', x.urgency, 'topic', x.topic, 'theme', x.theme) order by x.urgency desc, x.created_at desc), '[]') from (
    select q.* from wk.recipients r join wk.questions q on q.id = r.question_id
    where r.user_id = u and r.skipped is null and q.hidden_at is null and wk.are_friends(u, q.asker) and not wk.cut_off(u, q.asker)
      and not exists (select 1 from wk.answers a where a.question_id = q.id and a.author = u)
    order by q.created_at desc limit 200) x);
end $$;

drop function public.wk_ask(text, int, text);
create function public.wk_ask(body text, urgency int default 0, topic text default '', theme text default '') returns uuid language plpgsql security definer set search_path = '' as $$
declare u uuid := wk.uid(); q uuid; f uuid; t text := left(btrim(regexp_replace(coalesce(wk_ask.theme, ''), '\s+', ' ', 'g')), 30); ab text;
begin
  if char_length(btrim(wk_ask.body)) not between 3 and 140 then raise exception 'Questions are 3 to 140 characters.'; end if;
  perform wk.check_text(wk_ask.body, t);
  if (select count(*) from wk.questions x where x.asker = u and x.created_at > now() - interval '1 day') >= 20 then raise exception 'That''s 20 questions today. Try again tomorrow.'; end if;
  insert into wk.questions (asker, body, urgency, topic, theme) values (u, btrim(wk_ask.body), wk_ask.urgency, coalesce(wk_ask.topic, ''), t) returning id into q;
  insert into wk.recipients (question_id, user_id)
    select q, p.id from wk.profiles p where p.id <> u and wk.are_friends(u, p.id) and not wk.cut_off(u, p.id);
  if not found then raise exception 'Add a friend first. Questions only go to friends.'; end if;
  -- The 1st, 5th, 10th, 15th, 20th and 25th question since they last opened the app. Nothing after that until they do.
  ab := wk.about(coalesce(wk_ask.topic, ''), t);
  with bumped as (
    update wk.profiles p set unseen = p.unseen + 1 from wk.recipients r where r.question_id = q and r.user_id = p.id returning p.id, p.unseen, p.alert_questions)
  insert into wk.pushes (user_id, body, tab)
    select b.id, case when b.unseen = 1 then 'Your friend asked a question' || ab || '.' when b.unseen = 25 then '25 and more questions are going unanswered.'
      else 'Your friend asked a question' || ab || '. That''s ' || b.unseen || ' waiting since you last opened the app.' end, 'answer'
    from bumped b where b.alert_questions and b.unseen in (1, 5, 10, 15, 20, 25) and exists (select 1 from wk.devices d where d.user_id = b.id);
  -- The App Review demo account gets a sample reply, so the whole flow can be tried by one person.
  if (select p.is_demo from wk.profiles p where p.id = u) then
    select r.user_id into f from wk.recipients r where r.question_id = q order by random() limit 1;
    insert into wk.answers (question_id, author, body, how) values (q, f, 'Sample reply from a demo friend. Open it, then react to see who wrote it.', 2);
  end if;
  return q;
end $$;

-- Tells the asker. A trigger, so every way an answer can arrive is covered. Never quotes the question.
create function wk.tell_asker() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into wk.pushes (user_id, body, tab)
    select p.id, 'A friend answered your question.', 'question' from wk.questions q join wk.profiles p on p.id = q.asker
    where q.id = new.question_id and p.alert_answers and exists (select 1 from wk.devices d where d.user_id = p.id);
  return null;
end $$;
create trigger tell_asker after insert on wk.answers for each row execute function wk.tell_asker();

-- The app calls this while it is open, which starts the count again.
create function public.wk_opened() returns void language sql security definer set search_path = '' as $$
  update wk.profiles p set last_open_at = now(), unseen = 0 where p.id = wk.uid();
$$;

create function public.wk_save_device(token text, sandbox boolean default false) returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into wk.devices (token, user_id, sandbox) values (lower(wk_save_device.token), wk.uid(), wk_save_device.sandbox)
    on conflict on constraint devices_pkey do update set user_id = excluded.user_id, sandbox = excluded.sandbox, updated_at = now();
end $$;

create function public.wk_forget_device(token text) returns void language sql security definer set search_path = '' as $$
  delete from wk.devices d where d.token = lower(wk_forget_device.token) and d.user_id = auth.uid();
$$;

create function public.wk_save_alerts(questions boolean, answers boolean) returns void language sql security definer set search_path = '' as $$
  update wk.profiles p set alert_questions = questions, alert_answers = answers where p.id = wk.uid();
$$;

revoke all on function wk.about(text, text), wk.wake_push(), wk.tell_asker() from public, anon, authenticated;
do $$ declare f text; begin
  foreach f in array array['ask(text,int,text,text)', 'opened()', 'save_device(text,boolean)', 'forget_device(text)', 'save_alerts(boolean,boolean)'] loop
    execute format('revoke all on function public.wk_%s from public, anon', f);
    execute format('grant execute on function public.wk_%s to authenticated', f);
  end loop;
end $$;

update wk.questions q set theme = v.theme from (values ('Is it cheating to use a bread machine?', 'baking'), ('Does everyone secretly hate the first mile of a run?', 'running'),
  ('How do I get birds to visit a new feeder?', 'birds'), ('Does closing all your apps actually do anything?', 'phones')) v (body, theme) where q.body = v.body;
