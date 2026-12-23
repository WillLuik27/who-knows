-- Your own answers now carry the question's theme, so your profile can show what you know: "Food: baking, mushrooms".
create or replace function public.wk_my_answers() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := wk.uid();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'question', q.body, 'question_id', q.id, 'topic', q.topic, 'theme', q.theme, 'body', a.body, 'how', a.how,
      'read', a.read_at is not null, 'reaction', a.reaction, 'asker', case when a.read_at is not null then wk.mini(q.asker) end) order by a.created_at desc), '[]')
    from wk.answers a join wk.questions q on q.id = a.question_id
    where a.author = u and a.hidden_at is null and q.hidden_at is null and not wk.cut_off(u, q.asker));
end $$;
