-- Just enough of Supabase's auth schema to run the migration and tests on a plain local Postgres.
do $$ begin create role anon; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated; exception when duplicate_object then null; end $$;
create schema auth;
create table auth.users (instance_id uuid, id uuid primary key default gen_random_uuid(), aud text, role text, email text, created_at timestamptz, updated_at timestamptz,
  confirmation_token text, recovery_token text, email_change text, email_change_token_new text, is_anonymous boolean not null default false);
create table auth.identities (user_id uuid references auth.users on delete cascade, provider text, provider_id text);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.uid', true), '')::uuid $$;
grant usage on schema auth, public to anon, authenticated;
create schema net; create function net.http_post(url text, body jsonb default '{}') returns bigint language sql as 'select 1::bigint';
grant usage on schema net to authenticated;
create schema cron; create function cron.schedule(a text, b text, c text) returns bigint language sql as 'select 1::bigint';
