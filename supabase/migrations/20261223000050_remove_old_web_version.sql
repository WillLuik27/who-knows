-- Removes the first web version of Who Knows. Its data is not kept.
drop function if exists public.answer(uuid, text, integer);
drop function if exists public.ask(text, text, text, text, integer, uuid);
drop function if exists public.ask_more(uuid, uuid);
drop function if exists public.delete_me();
drop function if exists public.helped(uuid, boolean);
drop function if exists public.join_app(text, text, text, text[]);
drop function if exists public.mark_seen(uuid);
drop function if exists public.matches(text, text, text, uuid);
drop function if exists public.others();
drop function if exists public.report(uuid);
drop function if exists public.restore_me(text);
drop function if exists public.save_me(text, text, text[]);
drop function if exists public.skip(uuid, integer);
drop function if exists public.starters();
drop function if exists public.sync();
drop function if exists public.take_down(uuid);
drop schema if exists app cascade;
delete from auth.users where is_anonymous;
