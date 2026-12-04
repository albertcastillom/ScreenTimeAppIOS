create table public.push_tokens (
  device_token text primary key,
  user_id uuid not null
    references public.profiles(id) on delete cascade,
  platform text not null default 'ios',
  environment text not null,
  bundle_id text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint push_tokens_device_token_format_check
    check (
      char_length(device_token) between 32 and 512
      and device_token ~ '^[0-9a-f]+$'
    ),
  constraint push_tokens_platform_check
    check (platform = 'ios'),
  constraint push_tokens_environment_check
    check (environment in ('sandbox', 'production')),
  constraint push_tokens_bundle_id_check
    check (char_length(bundle_id) between 1 and 255)
);

create index push_tokens_user_id_index
on public.push_tokens (user_id);

alter table public.push_tokens enable row level security;

revoke all on table public.push_tokens from public, anon, authenticated;
grant select, insert, update, delete on table public.push_tokens to authenticated;
grant select, insert, update, delete on table public.push_tokens to service_role;

create policy "Users can view their own push tokens"
on public.push_tokens
for select
to authenticated
using ((select auth.uid()) = user_id);

create policy "Users can register their own push tokens"
on public.push_tokens
for insert
to authenticated
with check ((select auth.uid()) = user_id);

create policy "Users can update their own push tokens"
on public.push_tokens
for update
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

create policy "Users can delete their own push tokens"
on public.push_tokens
for delete
to authenticated
using ((select auth.uid()) = user_id);

comment on table public.push_tokens is
'Stores per-installation APNs device tokens. Client access is restricted to the signed-in owner by RLS.';
