-- Gentle notifications about questions nobody has answered yet:
--   "Someone's asking about baking. You'd know."          your strongest topics, at most once a day
--   "Maybe you can help. Someone's asking about birds."   a random theme, at most twice a week
-- Never at night, never within three hours of opening the app, and never more than one a day in total.
create extension if not exists pg_cron;

alter table wk.profiles
  add column alert_nudges boolean not null default true,
  add column tz text not null default 'America/New_York';
alter table wk.pushes
  add column kind text not null default 'answer' check (kind in ('answer', 'know', 'random')),
  add column question_id uuid references wk.questions (id) on delete set null;
create index pushes_question on wk.pushes (question_id);

create function wk.topic_name(topic text) returns text language sql immutable set search_path = '' as $$
  select case topic when 'ent' then 'entertainment' when 'relations' then 'relationships' else topic end;
$$;

-- What a lock screen may say. Personal topics never show their theme.
create function wk.about(topic text, theme text) returns text language sql immutable set search_path = '' as $$
  select nullif(case when theme <> '' and topic not in ('health', 'relations', 'money') then theme else wk.topic_name(topic) end, '');
$$;

-- How well someone knows what a question is about. An answer counts 1, or 3 with a thumbs up, and a profile pick counts 3.
create function wk.knows(who uuid, q wk.questions) returns bigint language sql stable set search_path = '' as $$
  select coalesce((select sum(case when a.reaction = 'up' then 3 else 1 end * case when x.theme <> '' and lower(x.theme) = lower(q.theme) then 2 else 1 end)
      from wk.answers a join wk.questions x on x.id = a.question_id
      where a.author = who and a.hidden_at is null and coalesce(a.reaction, '') <> 'troll' and x.topic = q.topic and q.topic <> ''), 0)::bigint
    + (select count(*) * 3 from wk.profiles p, unnest(p.loves) l where p.id = who and lower(l) in (wk.topic_name(q.topic), nullif(lower(q.theme), '')));
$$;

create function wk.nudge(luck double precision default 0.02) returns int language plpgsql set search_path = '' as $$
declare p wk.profiles; q wk.questions; k text; n int := 0;
begin
  for p in select x.* from wk.profiles x
    where x.alert_nudges and x.banned_at is null and not x.is_demo and x.last_open_at < now() - interval '3 hours'
      and extract(hour from now() at time zone x.tz) between 9 and 20
      and exists (select 1 from wk.devices d where d.user_id = x.id)
      and not exists (select 1 from wk.pushes s where s.user_id = x.id and s.kind <> 'answer' and s.created_at > now() - interval '20 hours')
  loop
    k := case when random() < luck and not exists (select 1 from wk.pushes s where s.user_id = p.id and s.kind = 'random' and s.created_at > now() - interval '3 days') then 'random' else 'know' end;
    select c.* into q from wk.questions c
      where c.asker <> p.id and wk.is_open(c) and c.created_at < now() - interval '1 hour' and wk.about(c.topic, c.theme) is not null
        and wk.same_world(p.id, c.asker) and not wk.cut_off(p.id, c.asker)
        and not exists (select 1 from wk.answers a where a.question_id = c.id)
        and not exists (select 1 from wk.recipients r where r.question_id = c.id and r.user_id = p.id and r.skipped is not null)
        and not exists (select 1 from wk.pushes s where s.question_id = c.id and s.user_id = p.id)
        and (select count(*) from wk.pushes s where s.question_id = c.id and s.kind <> 'answer') < 10 -- ask a few people, not everyone
        and (k = 'random' or wk.knows(p.id, c) >= 3)
      order by case when k = 'random' then random() else wk.knows(p.id, c) end desc, c.created_at desc limit 1;
    if q.id is not null then
      insert into wk.pushes (user_id, body, tab, kind, question_id) values (p.id,
        case when k = 'know' then 'Someone''s asking about ' || wk.about(q.topic, q.theme) || '. You''d know.' else 'Maybe you can help. Someone''s asking about ' || wk.about(q.topic, q.theme) || '.' end, 'answer', k, q.id);
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

create or replace function public.wk_me() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p wk.profiles; u uuid := auth.uid();
begin
  if u is null then raise exception 'Please sign in again.'; end if;
  select * into p from wk.profiles where id = u;
  if p.id is null then return null; end if;
  if p.banned_at is not null then return jsonb_build_object('id', u, 'username', p.username, 'name', p.name, 'place', '', 'bio', '', 'loves', '[]'::jsonb, 'up', 0, 'troll', 0, 'banned', true); end if;
  return wk.person(u, u) || jsonb_build_object('banned', false, 'alert_answers', p.alert_answers, 'alert_nudges', p.alert_nudges);
end $$;

drop function public.wk_save_device(text, boolean);
create function public.wk_save_device(token text, sandbox boolean default false, tz text default '') returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into wk.devices (token, user_id, sandbox) values (lower(wk_save_device.token), wk.uid(), wk_save_device.sandbox)
    on conflict on constraint devices_pkey do update set user_id = excluded.user_id, sandbox = excluded.sandbox, updated_at = now();
  update wk.profiles p set tz = wk_save_device.tz where p.id = auth.uid() and exists (select 1 from pg_catalog.pg_timezone_names z where z.name = wk_save_device.tz);
end $$;

drop function public.wk_save_alerts(boolean);
create function public.wk_save_alerts(answers boolean, nudges boolean) returns void language sql security definer set search_path = '' as $$
  update wk.profiles p set alert_answers = answers, alert_nudges = nudges where p.id = wk.uid();
$$;

revoke all on function wk.topic_name(text), wk.about(text, text), wk.knows(uuid, wk.questions), wk.nudge(double precision) from public, anon, authenticated;
revoke all on function public.wk_save_device(text, boolean, text), public.wk_save_alerts(boolean, boolean) from public, anon;
grant execute on function public.wk_save_device(text, boolean, text), public.wk_save_alerts(boolean, boolean) to authenticated;

select cron.schedule('who-knows-nudge', '*/15 * * * *', 'select wk.nudge()');
