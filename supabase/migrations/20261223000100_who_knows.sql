-- Who Knows: friends-only questions.
-- Tables live in the private "app" schema, which the API does not expose. The iOS app can only call the
-- functions in "public" below, so a hidden name is never sent to a phone before it should be.

create schema if not exists app;
revoke all on schema app from public, anon, authenticated;

-- ---------- tables ----------
create table app.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,20}$'),
  name text not null check (char_length(name) between 1 and 40),
  place text not null default '' check (char_length(place) <= 40),
  bio text not null default '' check (char_length(bio) <= 120),
  loves text[] not null default '{}' check (cardinality(loves) <= 40),
  agreed_at timestamptz not null default now(),
  banned_at timestamptz,
  is_demo boolean not null default false,
  created_at timestamptz not null default now()
);

create table app.friendships (
  requester uuid not null references app.profiles (id) on delete cascade,
  addressee uuid not null references app.profiles (id) on delete cascade,
  accepted_at timestamptz,
  created_at timestamptz not null default now(),
  primary key (requester, addressee),
  check (requester <> addressee)
);
create unique index friendships_pair on app.friendships (least(requester, addressee), greatest(requester, addressee));
create index friendships_addressee on app.friendships (addressee);

create table app.questions (
  id uuid primary key default gen_random_uuid(),
  asker uuid not null references app.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 3 and 140),
  urgency smallint not null default 0 check (urgency between 0 and 2),
  topic text not null default '' check (topic ~ '^[a-z]{0,12}$'),
  hidden_at timestamptz,
  created_at timestamptz not null default now()
);
create index questions_asker on app.questions (asker, created_at desc);

-- Who a question went to, fixed when it is asked. A friend added later does not see older questions,
-- otherwise the questions that appear right after adding someone would give them away.
create table app.recipients (
  question_id uuid not null references app.questions (id) on delete cascade,
  user_id uuid not null references app.profiles (id) on delete cascade,
  skipped text,
  primary key (question_id, user_id)
);
create index recipients_user on app.recipients (user_id);

create table app.answers (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references app.questions (id) on delete cascade,
  author uuid not null references app.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 280),
  how smallint not null default 0 check (how between 0 and 2),
  read_at timestamptz,
  reaction text check (reaction in ('up', 'troll')),
  hidden_at timestamptz,            -- hidden from everyone
  asker_hid boolean not null default false, -- reported by the asker, hidden from them
  created_at timestamptz not null default now(),
  unique (question_id, author)
);
create index answers_author on app.answers (author, created_at desc);

create table app.blocks (
  id uuid primary key default gen_random_uuid(),
  blocker uuid not null references app.profiles (id) on delete cascade,
  blocked uuid not null references app.profiles (id) on delete cascade,
  veiled boolean not null default false, -- blocked before the name was revealed
  created_at timestamptz not null default now(),
  unique (blocker, blocked)
);
create index blocks_blocked on app.blocks (blocked);

create table app.reports (
  id uuid primary key default gen_random_uuid(),
  reporter uuid references app.profiles (id) on delete set null,
  subject uuid references app.profiles (id) on delete set null,
  kind text not null check (kind in ('question', 'answer', 'person')),
  target_id uuid not null,
  body text not null,
  reason text not null,
  note text not null default '',
  resolved_at timestamptz,
  created_at timestamptz not null default now()
);
create index reports_target on app.reports (kind, target_id);
create index reports_reporter on app.reports (reporter);
create index reports_subject on app.reports (subject);

create table app.blocked_terms (term text primary key); -- filled in the database only, not in this public repo
create table app.banned_identities (provider_id text primary key, banned_at timestamptz not null default now());

alter table app.profiles enable row level security;
alter table app.friendships enable row level security;
alter table app.questions enable row level security;
alter table app.recipients enable row level security;
alter table app.answers enable row level security;
alter table app.blocks enable row level security;
alter table app.reports enable row level security;
alter table app.blocked_terms enable row level security;
alter table app.banned_identities enable row level security;

-- ---------- helpers ----------
-- The signed-in person. Stops everything for someone without a profile, or who was removed.
create function app.uid() returns uuid language plpgsql stable set search_path = '' as $$
declare p app.profiles;
begin
  select * into p from app.profiles where id = auth.uid();
  if p.id is null then raise exception 'Finish setting up your profile first.'; end if;
  if p.banned_at is not null then raise exception 'This account has been suspended.'; end if;
  return p.id;
end $$;

create function app.are_friends(a uuid, b uuid) returns boolean language sql stable set search_path = '' as $$
  select exists (select 1 from app.friendships f where f.accepted_at is not null
    and ((f.requester = a and f.addressee = b) or (f.requester = b and f.addressee = a)));
$$;

create function app.cut_off(a uuid, b uuid) returns boolean language sql stable set search_path = '' as $$
  select exists (select 1 from app.blocks x where (x.blocker = a and x.blocked = b) or (x.blocker = b and x.blocked = a))
    or exists (select 1 from app.profiles p where p.id in (a, b) and p.banned_at is not null);
$$;

-- Refuses text containing a blocked term, including common letter swaps.
create function app.check_text(variadic parts text[]) returns void language plpgsql stable set search_path = '' as $$
declare t text := lower(array_to_string(parts, ' | '));
        u text := translate(lower(array_to_string(parts, ' | ')), '013457@$!', 'oieastasi');
begin
  if exists (select 1 from app.blocked_terms b where t ~ ('\m' || b.term || '(s|es)?\M') or u ~ ('\m' || b.term || '(s|es)?\M')) then
    raise exception 'That has language we don''t allow here. Please reword it.';
  end if;
end $$;

create function app.mini(who uuid) returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('id', p.id, 'username', p.username, 'name', p.name, 'place', p.place) from app.profiles p where p.id = who;
$$;

create function app.tally(who uuid, r text) returns bigint language sql stable set search_path = '' as $$
  select count(*) from app.answers a where a.author = who and a.reaction = r and a.hidden_at is null;
$$;

create function app.relation(viewer uuid, who uuid) returns text language sql stable set search_path = '' as $$
  select case when viewer = who then 'me' else coalesce((select case when f.accepted_at is not null then 'friend' when f.requester = viewer then 'outgoing' else 'incoming' end
    from app.friendships f where (f.requester = viewer and f.addressee = who) or (f.requester = who and f.addressee = viewer)), 'none') end;
$$;

-- A person as someone else sees them. Counts are for friends only.
create function app.person(viewer uuid, who uuid) returns jsonb language sql stable set search_path = '' as $$
  select app.mini(who) || jsonb_build_object('bio', p.bio, 'loves', p.loves, 'relation', r.rel,
      'up', case when r.rel in ('me', 'friend') then app.tally(who, 'up') end,
      'troll', case when r.rel in ('me', 'friend') then app.tally(who, 'troll') end)
  from app.profiles p, (select app.relation(viewer, who) as rel) r where p.id = who;
$$;

-- Finds who is behind something the viewer can see, and whether the viewer knows that yet.
create function app.behind(viewer uuid, kind text, target uuid, out who uuid, out known boolean, out body text)
language plpgsql stable set search_path = '' as $$
begin
  if kind = 'question' then
    select q.asker, exists (select 1 from app.answers a where a.question_id = q.id and a.author = viewer and a.read_at is not null), q.body
      into who, known, body from app.questions q join app.recipients r on r.question_id = q.id and r.user_id = viewer where q.id = target;
  elsif kind = 'answer' then
    select a.author, a.reaction is not null, a.body into who, known, body
      from app.answers a join app.questions q on q.id = a.question_id where a.id = target and q.asker = viewer and a.read_at is not null;
  elsif kind = 'person' then
    select p.id, true, concat_ws(' | ', p.name, p.username, p.place, p.bio, array_to_string(p.loves, ', ')) into who, known, body from app.profiles p where p.id = target and p.id <> viewer;
  end if;
  if who is null then raise exception 'That isn''t available any more.'; end if;
end $$;

-- ---------- you ----------
create function public.me() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p app.profiles; u uuid := auth.uid();
begin
  if u is null then raise exception 'Please sign in again.'; end if;
  select * into p from app.profiles where id = u;
  if p.id is null then return null; end if;
  if p.banned_at is not null then return jsonb_build_object('id', u, 'username', p.username, 'name', p.name, 'place', '', 'bio', '', 'loves', '[]'::jsonb, 'up', 0, 'troll', 0, 'banned', true); end if;
  return app.person(u, u) || jsonb_build_object('banned', false);
end $$;

create function public.save_profile(username text, name text, place text default '', bio text default '', loves text[] default '{}', agreed boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); un text := lower(btrim(save_profile.username)); l text[];
begin
  if u is null then raise exception 'Please sign in again.'; end if;
  if un !~ '^[a-z0-9_]{3,20}$' then raise exception 'Usernames are 3 to 20 letters, numbers or underscores.'; end if;
  if char_length(btrim(save_profile.name)) not between 1 and 40 then raise exception 'Add your name.'; end if;
  select coalesce(array_agg(distinct left(btrim(x), 40)), '{}') into l from unnest(save_profile.loves) x where btrim(x) <> '';
  perform app.check_text(un, replace(un, '_', ' '), save_profile.name, save_profile.place, save_profile.bio, array_to_string(l, ' | '));
  if exists (select 1 from app.profiles p where p.id = u) then
    perform app.uid();
    update app.profiles p set username = un, name = btrim(save_profile.name), place = left(btrim(save_profile.place), 40), bio = left(btrim(save_profile.bio), 120), loves = l[1:40] where p.id = u;
  else
    if not agreed then raise exception 'Please agree to the community rules first.'; end if;
    if not exists (select 1 from auth.identities i where i.user_id = u and i.provider = 'apple') then raise exception 'Please use Sign in with Apple.'; end if;
    if exists (select 1 from auth.identities i join app.banned_identities b on b.provider_id = i.provider_id where i.user_id = u) then raise exception 'This account has been suspended.'; end if;
    insert into app.profiles (id, username, name, place, bio, loves) values (u, un, btrim(save_profile.name), left(btrim(save_profile.place), 40), left(btrim(save_profile.bio), 120), l[1:40]);
  end if;
  return public.me();
exception when unique_violation then raise exception 'That username is taken.';
end $$;

-- Deletes the sign-in, which takes the profile, friendships, questions, answers and reactions with it.
create function public.delete_me() returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Please sign in again.'; end if;
  delete from auth.users where id = auth.uid();
end $$;

-- ---------- answering ----------
-- Questions waiting for you. Never says who asked, or exactly when.
create function public.feed() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := app.uid();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'body', x.body, 'urgency', x.urgency, 'topic', x.topic) order by x.urgency desc, x.created_at desc), '[]') from (
    select q.* from app.recipients r join app.questions q on q.id = r.question_id
    where r.user_id = u and r.skipped is null and q.hidden_at is null and app.are_friends(u, q.asker) and not app.cut_off(u, q.asker)
      and not exists (select 1 from app.answers a where a.question_id = q.id and a.author = u)
    order by q.created_at desc limit 200) x);
end $$;

create function public.skip_question(question uuid, reason text default '') returns void language plpgsql security definer set search_path = '' as $$
begin
  update app.recipients r set skipped = left(coalesce(reason, ''), 20) where r.question_id = question and r.user_id = app.uid();
end $$;

create function public.send_answer(question uuid, body text, how int default 0) returns void language plpgsql security definer set search_path = '' as $$
declare u uuid := app.uid(); a uuid;
begin
  if char_length(btrim(send_answer.body)) not between 1 and 280 then raise exception 'Answers are 1 to 280 characters.'; end if;
  perform app.check_text(send_answer.body);
  select q.asker into a from app.questions q join app.recipients r on r.question_id = q.id and r.user_id = u
    where q.id = question and q.hidden_at is null and app.are_friends(u, q.asker) and not app.cut_off(u, q.asker);
  if a is null then raise exception 'That question isn''t open any more.'; end if;
  insert into app.answers (question_id, author, body, how, read_at, reaction)
    select question, u, btrim(send_answer.body), send_answer.how, case when p.is_demo then now() end, case when p.is_demo then 'up' end from app.profiles p where p.id = a;
exception when unique_violation then raise exception 'You already answered that one.';
end $$;

-- What you answered. Who asked appears once they have read it.
create function public.my_answers() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := app.uid();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'question', q.body, 'question_id', q.id, 'topic', q.topic, 'body', a.body, 'how', a.how,
      'read', a.read_at is not null, 'reaction', a.reaction, 'asker', case when a.read_at is not null then app.mini(q.asker) end) order by a.created_at desc), '[]')
    from app.answers a join app.questions q on q.id = a.question_id
    where a.author = u and a.hidden_at is null and q.hidden_at is null and not app.cut_off(u, q.asker));
end $$;

-- ---------- asking ----------
create function public.ask(body text, urgency int default 0, topic text default '') returns uuid language plpgsql security definer set search_path = '' as $$
declare u uuid := app.uid(); q uuid; f uuid;
begin
  if char_length(btrim(ask.body)) not between 3 and 140 then raise exception 'Questions are 3 to 140 characters.'; end if;
  perform app.check_text(ask.body);
  if (select count(*) from app.questions x where x.asker = u and x.created_at > now() - interval '1 day') >= 20 then raise exception 'That''s 20 questions today. Try again tomorrow.'; end if;
  insert into app.questions (asker, body, urgency, topic) values (u, btrim(ask.body), ask.urgency, coalesce(ask.topic, '')) returning id into q;
  insert into app.recipients (question_id, user_id)
    select q, p.id from app.profiles p where p.id <> u and app.are_friends(u, p.id) and not app.cut_off(u, p.id);
  if not found then raise exception 'Add a friend first. Questions only go to friends.'; end if;
  -- The App Review demo account gets a sample reply, so the whole flow can be tried by one person.
  if (select p.is_demo from app.profiles p where p.id = u) then
    select r.user_id into f from app.recipients r where r.question_id = q order by random() limit 1;
    insert into app.answers (question_id, author, body, how) values (q, f, 'Sample reply from a demo friend. Open it, then react to see who wrote it.', 2);
  end if;
  return q;
end $$;

-- Your questions. An answer's text appears once you open it, and its author once you react.
create function public.my_questions() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := app.uid();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'body', q.body, 'urgency', q.urgency, 'topic', q.topic,
      'sent_to', (select count(*) from app.recipients r where r.question_id = q.id),
      'answers', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'read', a.read_at is not null, 'reaction', a.reaction,
          'body', case when a.read_at is not null then a.body end, 'how', case when a.read_at is not null then a.how end,
          'author', case when a.reaction is not null then app.mini(a.author) end) order by a.created_at), '[]')
        from app.answers a where a.question_id = q.id and a.hidden_at is null and not a.asker_hid and not app.cut_off(u, a.author))
    ) order by q.created_at desc), '[]') from app.questions q where q.asker = u and q.hidden_at is null);
end $$;

-- Opening an answer tells its author who asked.
create function public.read_answer(answer uuid) returns void language plpgsql security definer set search_path = '' as $$
declare u uuid := app.uid();
begin
  update app.answers a set read_at = coalesce(a.read_at, now()) from app.questions q
    where a.id = answer and q.id = a.question_id and q.asker = u and a.hidden_at is null and not app.cut_off(u, a.author);
  if not found then raise exception 'That answer isn''t available any more.'; end if;
end $$;

create function public.react(answer uuid, reaction text) returns void language plpgsql security definer set search_path = '' as $$
declare u uuid := app.uid();
begin
  if react.reaction is null or react.reaction not in ('up', 'troll') then raise exception 'Pick a reaction.'; end if;
  update app.answers a set reaction = react.reaction from app.questions q
    where a.id = answer and q.id = a.question_id and q.asker = u and a.read_at is not null and a.hidden_at is null and not app.cut_off(u, a.author);
  if not found then raise exception 'Open the answer first.'; end if;
end $$;

create function public.delete_question(question uuid) returns void language sql security definer set search_path = '' as $$
  delete from app.questions q where q.id = question and q.asker = app.uid();
$$;

-- ---------- community ----------
create function public.search_people(term text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := app.uid(); t text := replace(replace(replace(lower(btrim(term)), '\', '\\'), '%', '\%'), '_', '\_');
begin
  if char_length(t) < 2 then return '[]'; end if;
  return (select coalesce(jsonb_agg(app.person(u, x.id) order by x.name), '[]') from (
    select p.id, p.name from app.profiles p
    where p.id <> u and not app.cut_off(u, p.id) and p.is_demo = (select m.is_demo from app.profiles m where m.id = u)
      and (p.username like ltrim(t, '@') || '%' or lower(p.name) like t || '%' or lower(p.name) like '% ' || t || '%' or lower(p.place) like t || '%')
    order by p.name limit 30) x);
end $$;

create function public.my_people() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := app.uid();
begin
  return (select coalesce(jsonb_agg(app.person(u, x.who) order by x.name), '[]') from (
    select p.id as who, p.name from app.friendships f join app.profiles p on p.id = case when f.requester = u then f.addressee else f.requester end
    where u in (f.requester, f.addressee) and not app.cut_off(u, p.id)) x);
end $$;

create function public.add_friend(person uuid) returns void language plpgsql security definer set search_path = '' as $$
declare u uuid := app.uid();
begin
  if person = u or app.cut_off(u, person) or not exists (select 1 from app.profiles p, app.profiles m where p.id = person and m.id = u and p.is_demo = m.is_demo) then raise exception 'That person isn''t available.'; end if;
  update app.friendships f set accepted_at = now() where f.requester = person and f.addressee = u and f.accepted_at is null;
  if found then return; end if;
  if (select count(*) from app.friendships f where f.requester = u and f.created_at > now() - interval '1 day') >= 50 then raise exception 'That''s a lot of requests for one day. Try again tomorrow.'; end if;
  insert into app.friendships (requester, addressee) values (u, person) on conflict do nothing;
end $$;

-- Declines a request, takes one back, or ends a friendship.
create function public.remove_friend(person uuid) returns void language plpgsql security definer set search_path = '' as $$
declare u uuid := app.uid();
begin
  delete from app.friendships f where (f.requester = u and f.addressee = person) or (f.requester = person and f.addressee = u);
end $$;

-- ---------- safety ----------
create function public.block(kind text, target uuid) returns void language plpgsql security definer set search_path = '' as $$
declare u uuid := app.uid(); b record;
begin
  select * into b from app.behind(u, block.kind, target);
  insert into app.blocks (blocker, blocked, veiled) values (u, b.who, not b.known) on conflict (blocker, blocked) do nothing;
  delete from app.friendships f where (f.requester = u and f.addressee = b.who) or (f.requester = b.who and f.addressee = u);
end $$;

create function public.my_blocks() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := app.uid();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'person', case when not b.veiled then app.mini(b.blocked) end) order by b.created_at desc), '[]') from app.blocks b where b.blocker = u);
end $$;

create function public.unblock(entry uuid) returns void language sql security definer set search_path = '' as $$
  delete from app.blocks b where b.id = entry and b.blocker = app.uid();
$$;

-- Saves a copy for review and hides it from the reporter at once. Two different reporters hide it from everyone.
create function public.report(kind text, target uuid, reason text, note text default '') returns void language plpgsql security definer set search_path = '' as $$
declare u uuid := app.uid(); b record;
begin
  if (select count(*) from app.reports r where r.reporter = u and r.created_at > now() - interval '1 day') >= 50 then raise exception 'Too many reports today. Email us instead.'; end if;
  select * into b from app.behind(u, report.kind, target);
  insert into app.reports (reporter, subject, kind, target_id, body, reason, note) values (u, b.who, report.kind, target, b.body, left(coalesce(report.reason, ''), 40), left(coalesce(report.note, ''), 500));
  if report.kind = 'question' then update app.recipients r set skipped = 'reported' where r.question_id = target and r.user_id = u;
  elsif report.kind = 'answer' then update app.answers a set asker_hid = true where a.id = target; end if;
  if report.kind = 'question' and (select count(distinct r.reporter) from app.reports r where r.kind = 'question' and r.target_id = target) >= 2 then
    update app.questions q set hidden_at = now() where q.id = target and q.hidden_at is null;
  end if;
end $$;

-- ---------- moderation: run these in the Supabase SQL editor ----------
create view app.open_reports as
  select r.created_at, r.kind, r.reason, r.note, r.body, s.username as reported_user, w.username as reported_by, r.id as report_id
  from app.reports r left join app.profiles s on s.id = r.subject left join app.profiles w on w.id = r.reporter where r.resolved_at is null order by r.created_at;

-- select app.resolve_report('<report_id>', remove_content => true, ban_user => true);
create function app.resolve_report(report_id uuid, remove_content boolean default false, ban_user boolean default false) returns text language plpgsql set search_path = '' as $$
declare r app.reports;
begin
  select * into r from app.reports x where x.id = report_id;
  if r.id is null then return 'No report with that id.'; end if;
  if remove_content then
    update app.questions q set hidden_at = now() where r.kind = 'question' and q.id = r.target_id;
    update app.answers a set hidden_at = now() where r.kind = 'answer' and a.id = r.target_id;
    update app.profiles p set bio = '', place = '', loves = '{}' where r.kind = 'person' and p.id = r.target_id;
  end if;
  if ban_user and r.subject is not null then
    update app.profiles p set banned_at = now() where p.id = r.subject;
    insert into app.banned_identities (provider_id) select i.provider_id from auth.identities i where i.user_id = r.subject on conflict do nothing;
  end if;
  update app.reports x set resolved_at = now() where x.kind = r.kind and x.target_id = r.target_id;
  return 'Done.';
end $$;

-- Turns an existing email login into the App Review demo account, with sample friends only it can see.
-- select app.seed_demo('review@example.com');
create function app.seed_demo(login text) returns text language plpgsql set search_path = '' as $$
declare u uuid; p record; q uuid; ids uuid[] := '{}'; n uuid;
begin
  select id into u from auth.users where email = lower(login);
  if u is null then return 'Create that login first, under Authentication > Users.'; end if;
  delete from auth.users x using app.profiles d where d.id = x.id and d.is_demo and d.id <> u;
  delete from app.profiles where id = u;
  insert into app.profiles (id, username, name, place, bio, is_demo) values (u, 'app_review', 'Review', 'Cupertino', 'Demo account', true);
  for p in select * from (values
      ('demo_maya', 'Maya', 'Chicago', 'Bakes on Sundays', 'Is it cheating to use a bread machine?', 'food'),
      ('demo_leo', 'Leo', 'Austin', 'Plays pickup, badly and often', 'Does everyone secretly hate the first mile of a run?', 'sports'),
      ('demo_ruth', 'Ruth', 'Boston', 'At war with one squirrel', 'How do I get birds to visit a new feeder?', 'pets'),
      ('demo_kofi', 'Kofi', 'Seattle', 'The one the family calls', 'Does closing all your apps actually do anything?', 'tech'),
      ('demo_nia', 'Nia', 'Denver', 'Reads every museum label', '', '')) v (un, nm, pl, b, qu, tp) loop
    n := gen_random_uuid(); ids := ids || n;
    insert into auth.users (instance_id, id, aud, role, email, created_at, updated_at, confirmation_token, recovery_token, email_change, email_change_token_new)
      values ('00000000-0000-0000-0000-000000000000', n, 'authenticated', 'authenticated', p.un || '@demo.invalid', now(), now(), '', '', '', '');
    insert into app.profiles (id, username, name, place, bio, is_demo) values (n, p.un, p.nm, p.pl, p.b, true);
    if p.qu = '' then insert into app.friendships (requester, addressee) values (n, u); continue; end if; -- a request to accept
    insert into app.friendships (requester, addressee, accepted_at) values (n, u, now());
    insert into app.questions (asker, body, topic) values (n, p.qu, p.tp) returning id into q;
    insert into app.recipients (question_id, user_id) values (q, u);
  end loop;
  insert into app.questions (asker, body, topic) values (u, 'What''s the one thing to eat in San Juan?', 'travel') returning id into q;
  insert into app.recipients (question_id, user_id) select q, x from unnest(ids[1:4]) x;
  insert into app.answers (question_id, author, body, how) values (q, ids[1], 'Mofongo stuffed with shrimp. Go somewhere loud and plain.', 0), (q, ids[2], 'The airport. Never leave the airport.', 2);
  return 'Ready. Sign in with ' || login;
end $$;

-- ---------- access ----------
revoke all on all tables in schema app from public, anon, authenticated;
revoke all on all functions in schema app from public, anon, authenticated;
do $$ declare f text; begin
  foreach f in array array['me()', 'save_profile(text,text,text,text,text[],boolean)', 'delete_me()', 'feed()', 'skip_question(uuid,text)', 'send_answer(uuid,text,int)',
    'my_answers()', 'ask(text,int,text)', 'my_questions()', 'read_answer(uuid)', 'react(uuid,text)', 'delete_question(uuid)', 'search_people(text)', 'my_people()',
    'add_friend(uuid)', 'remove_friend(uuid)', 'block(text,uuid)', 'my_blocks()', 'unblock(uuid)', 'report(text,uuid,text,text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
