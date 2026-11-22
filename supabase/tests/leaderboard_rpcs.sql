begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(13);

insert into auth.users (id, raw_user_meta_data)
values
  (
    '11111111-1111-1111-1111-111111111111',
    '{"username":"CurrentUser"}'::jsonb
  ),
  (
    '22222222-2222-2222-2222-222222222222',
    '{"username":"AcceptedFriend"}'::jsonb
  ),
  (
    '33333333-3333-3333-3333-333333333333',
    '{"username":"PrivateUser"}'::jsonb
  ),
  (
    '44444444-4444-4444-4444-444444444444',
    '{"username":"GlobalStranger"}'::jsonb
  );

update public.profiles
set show_on_global_leaderboard = id in (
  '11111111-1111-1111-1111-111111111111',
  '22222222-2222-2222-2222-222222222222',
  '44444444-4444-4444-4444-444444444444'
);

insert into public.friendships (requester_id, addressee_id, status, responded_at)
values (
  '11111111-1111-1111-1111-111111111111',
  '22222222-2222-2222-2222-222222222222',
  'accepted',
  now()
);

insert into public.focus_sessions (
  user_id,
  source,
  status,
  activated_at,
  scheduled_ends_at,
  ended_at
)
values
  (
    '11111111-1111-1111-1111-111111111111',
    'local',
    'completed',
    now() - interval '150 minutes',
    now() - interval '120 minutes',
    now() - interval '120 minutes'
  ),
  (
    '22222222-2222-2222-2222-222222222222',
    'local',
    'completed',
    now() - interval '165 minutes',
    now() - interval '120 minutes',
    now() - interval '120 minutes'
  ),
  (
    '33333333-3333-3333-3333-333333333333',
    'local',
    'completed',
    now() - interval '180 minutes',
    now() - interval '120 minutes',
    now() - interval '120 minutes'
  ),
  (
    '44444444-4444-4444-4444-444444444444',
    'local',
    'completed',
    now() - interval '140 minutes',
    now() - interval '120 minutes',
    now() - interval '120 minutes'
  ),
  (
    '11111111-1111-1111-1111-111111111111',
    'local',
    'active',
    now() - interval '10 minutes',
    now() + interval '110 minutes',
    null
  ),
  (
    '11111111-1111-1111-1111-111111111111',
    'local',
    'completed',
    now() - interval '60 days 10 minutes',
    now() - interval '60 days',
    now() - interval '60 days'
  );

select ok(
  not has_function_privilege(
    'anon',
    'public.get_friend_leaderboard(text)',
    'execute'
  ),
  'anon cannot execute get_friend_leaderboard'
);

select ok(
  not has_function_privilege(
    'anon',
    'public.get_global_leaderboard(text, integer)',
    'execute'
  ),
  'anon cannot execute get_global_leaderboard'
);

select ok(
  has_function_privilege(
    'authenticated',
    'public.get_friend_leaderboard(text)',
    'execute'
  ),
  'authenticated can execute get_friend_leaderboard'
);

select ok(
  has_function_privilege(
    'authenticated',
    'public.get_global_leaderboard(text, integer)',
    'execute'
  ),
  'authenticated can execute get_global_leaderboard'
);

select ok(
  not exists (
    select 1
    from pg_proc
    join pg_namespace on pg_namespace.oid = pg_proc.pronamespace
    where pg_namespace.nspname = 'public'
      and pg_proc.proname in ('get_friend_leaderboard', 'get_global_leaderboard')
      and not ('search_path=""' = any(coalesce(pg_proc.proconfig, array[]::text[])))
  ),
  'leaderboard RPC search paths are empty'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '11111111-1111-1111-1111-111111111111',
  true
);

select is(
  (
    select jsonb_agg(to_jsonb(result) order by result.leaderboard_rank)
    from public.get_friend_leaderboard('week') as result
  ),
  jsonb_build_array(
    jsonb_build_object(
      'profile_id', '22222222-2222-2222-2222-222222222222',
      'username', 'AcceptedFriend',
      'total_minutes', 45,
      'leaderboard_rank', 1
    ),
    jsonb_build_object(
      'profile_id', '11111111-1111-1111-1111-111111111111',
      'username', 'CurrentUser',
      'total_minutes', 30,
      'leaderboard_rank', 2
    )
  ),
  'friend leaderboard returns the current user and accepted friend in rank order'
);

select is(
  (
    select jsonb_agg(to_jsonb(result) order by result.leaderboard_rank)
    from public.get_global_leaderboard('week', 1000) as result
  ),
  jsonb_build_array(
    jsonb_build_object(
      'profile_id', '22222222-2222-2222-2222-222222222222',
      'username', 'AcceptedFriend',
      'total_minutes', 45,
      'leaderboard_rank', 1
    ),
    jsonb_build_object(
      'profile_id', '11111111-1111-1111-1111-111111111111',
      'username', 'CurrentUser',
      'total_minutes', 30,
      'leaderboard_rank', 2
    ),
    jsonb_build_object(
      'profile_id', '44444444-4444-4444-4444-444444444444',
      'username', 'GlobalStranger',
      'total_minutes', 20,
      'leaderboard_rank', 3
    )
  ),
  'global leaderboard excludes private users and returns rank order'
);

select is(
  (select count(*) from public.get_global_leaderboard('week', 0)),
  1::bigint,
  'global limit clamps values below 1 to 1'
);

select is(
  (
    select total_minutes
    from public.get_friend_leaderboard('all_time')
    where profile_id = '11111111-1111-1111-1111-111111111111'
  ),
  40::bigint,
  'all_time includes the older completed session'
);

select ok(
  not exists (
    select 1
    from public.get_friend_leaderboard('week') as weekly
    join public.get_friend_leaderboard('month') as monthly
      on monthly.profile_id = weekly.profile_id
    where weekly.total_minutes > monthly.total_minutes
  ),
  'week totals do not exceed month totals'
);

select is(
  greatest(
    date_trunc('week', timestamp with time zone '2026-11-01 12:00:00+00' at time zone 'UTC') at time zone 'UTC',
    date_trunc('month', timestamp with time zone '2026-11-01 12:00:00+00' at time zone 'UTC') at time zone 'UTC'
  ),
  timestamp with time zone '2026-11-01 00:00:00+00',
  'the first partial week of a month starts on the first day of that month'
);

select throws_ok(
  $$select public.get_friend_leaderboard('year')$$,
  '22023',
  null,
  'an invalid leaderboard period is rejected'
);

reset role;
select set_config('request.jwt.claim.sub', '', true);

select throws_ok(
  $$select public.get_friend_leaderboard('week')$$,
  '28000',
  null,
  'an unauthenticated leaderboard call is rejected'
);

select * from finish();

rollback;
