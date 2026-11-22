begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(10);

insert into auth.users (id, raw_user_meta_data)
values
  (
    '51111111-1111-1111-1111-111111111111',
    '{"username":"GoalRequester"}'::jsonb
  ),
  (
    '52222222-2222-2222-2222-222222222222',
    '{"username":"GoalApprover"}'::jsonb
  ),
  (
    '53333333-3333-3333-3333-333333333333',
    '{"username":"GoalOutsider"}'::jsonb
  );

insert into public.friendships (requester_id, addressee_id, status, responded_at)
values (
  '51111111-1111-1111-1111-111111111111',
  '52222222-2222-2222-2222-222222222222',
  'accepted',
  now()
);

select ok(
  not has_table_privilege('anon', 'public.focus_request_goals', 'select'),
  'anon cannot read focus request goals'
);

select ok(
  not has_table_privilege(
    'authenticated',
    'public.focus_request_goals',
    'insert,update,delete'
  ),
  'authenticated clients cannot write goal rows directly'
);

select ok(
  has_function_privilege(
    'authenticated',
    'public.create_focus_request(uuid,integer,text)',
    'execute'
  ),
  'authenticated clients can execute create_focus_request'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '51111111-1111-1111-1111-111111111111',
  true
);

do $setup$
begin
  perform public.create_focus_request(
    '52222222-2222-2222-2222-222222222222',
    25,
    '  Finish the project outline  '
  );
end;
$setup$;

select is(
  (select goal from public.focus_request_goals),
  'Finish the project outline',
  'the requester sees the normalized goal'
);

select set_config(
  'request.jwt.claim.sub',
  '53333333-3333-3333-3333-333333333333',
  true
);

select is(
  (select count(*) from public.focus_request_goals),
  0::bigint,
  'an unrelated user cannot see a pending goal'
);

select set_config(
  'request.jwt.claim.sub',
  '52222222-2222-2222-2222-222222222222',
  true
);

select is(
  (select goal from public.focus_request_goals),
  'Finish the project outline',
  'the approver sees the goal while the request is pending'
);

do $setup$
begin
  perform public.accept_focus_request(
    (
      select id
      from public.focus_requests
      where requester_id = '51111111-1111-1111-1111-111111111111'
    )
  );
end;
$setup$;

select is(
  (select count(*) from public.focus_request_goals),
  0::bigint,
  'the approver loses goal access after accepting'
);

select set_config(
  'request.jwt.claim.sub',
  '51111111-1111-1111-1111-111111111111',
  true
);

do $setup$
begin
  perform public.mark_focus_request_activated(
    (
      select id
      from public.focus_requests
      where requester_id = '51111111-1111-1111-1111-111111111111'
    )
  );
end;
$setup$;

select is(
  (
    select goal
    from public.focus_sessions
    where user_id = '51111111-1111-1111-1111-111111111111'
      and source = 'friend_request'::public.focus_session_source
  ),
  'Finish the project outline',
  'activation copies the goal onto the requester session'
);

select is(
  (select goal from public.focus_request_goals),
  'Finish the project outline',
  'the requester retains access to their goal'
);

select set_config(
  'request.jwt.claim.sub',
  '53333333-3333-3333-3333-333333333333',
  true
);

do $setup$
begin
  perform public.start_local_focus_session(15, '  Read one chapter  ');
end;
$setup$;

select is(
  (
    select goal
    from public.focus_sessions
    where user_id = '53333333-3333-3333-3333-333333333333'
      and source = 'local'::public.focus_session_source
  ),
  'Read one chapter',
  'local sessions persist the normalized goal'
);

select * from finish();

rollback;
