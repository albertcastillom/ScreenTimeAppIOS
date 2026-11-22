alter table public.focus_sessions
add column goal text;

alter table public.focus_sessions
add constraint focus_sessions_goal_check
check (
  goal is null
  or (
    goal = btrim(goal)
    and char_length(goal) between 1 and 500
  )
);

create table public.focus_request_goals (
  focus_request_id uuid primary key
    references public.focus_requests(id) on delete cascade,
  goal text not null,
  constraint focus_request_goals_goal_check
    check (
      goal = btrim(goal)
      and char_length(goal) between 1 and 500
    )
);

alter table public.focus_request_goals enable row level security;

revoke all on table public.focus_request_goals from public, anon, authenticated;
grant select on table public.focus_request_goals to authenticated;
grant select, insert, update, delete on table public.focus_request_goals to service_role;

create policy "Participants can view available focus request goals"
on public.focus_request_goals
for select
to authenticated
using (
  exists (
    select 1
    from public.focus_requests as request
    where request.id = focus_request_id
      and (
        request.requester_id = (select auth.uid())
        or (
          request.approver_id = (select auth.uid())
          and request.status = 'pending'::public.focus_request_status
        )
      )
  )
);

create or replace function public.create_focus_request(
  p_approver_id uuid,
  p_duration_minutes integer,
  p_goal text default null
)
returns public.focus_requests
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_user_id uuid := auth.uid();
  normalized_goal text := nullif(btrim(p_goal), '');
  new_request public.focus_requests;
begin
  if current_user_id is null then
    raise exception 'Authentication required';
  end if;

  if p_approver_id is null or p_approver_id = current_user_id then
    raise exception 'Choose another user to approve the request';
  end if;

  if not exists (
    select 1
    from public.friendships as friendship
    where friendship.status = 'accepted'::public.friendship_status
      and (
        (friendship.requester_id = current_user_id and friendship.addressee_id = p_approver_id)
        or
        (friendship.addressee_id = current_user_id and friendship.requester_id = p_approver_id)
      )
  ) then
    raise exception 'Focus requests can only be sent to accepted friends';
  end if;

  if p_duration_minutes is null
    or p_duration_minutes < 1
    or p_duration_minutes > 1440
  then
    raise exception 'Duration must be between 1 and 1440 minutes';
  end if;

  if normalized_goal is not null and char_length(normalized_goal) > 500 then
    raise exception 'Goal must be 500 characters or fewer';
  end if;

  insert into public.focus_requests (
    requester_id,
    approver_id,
    duration_minutes,
    status
  )
  values (
    current_user_id,
    p_approver_id,
    p_duration_minutes,
    'pending'::public.focus_request_status
  )
  returning * into new_request;

  if normalized_goal is not null then
    insert into public.focus_request_goals (focus_request_id, goal)
    values (new_request.id, normalized_goal);
  end if;

  return new_request;
end;
$function$;

revoke all
on function public.create_focus_request(uuid, integer, text)
from public, anon, authenticated;
grant execute
on function public.create_focus_request(uuid, integer, text)
to authenticated;

create or replace function public.start_local_focus_session(
  duration_minutes integer,
  goal text
)
returns public.focus_sessions
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_user_id uuid := auth.uid();
  v_activated_at timestamp with time zone := clock_timestamp();
  normalized_goal text := nullif(btrim(goal), '');
  new_session public.focus_sessions;
begin
  if current_user_id is null then
    raise exception 'Authentication required';
  end if;

  if duration_minutes is null or duration_minutes < 1 or duration_minutes > 1440 then
    raise exception 'Duration must be between 1 and 1440 minutes';
  end if;

  if normalized_goal is not null and char_length(normalized_goal) > 500 then
    raise exception 'Goal must be 500 characters or fewer';
  end if;

  insert into public.focus_sessions (
    user_id,
    source,
    status,
    activated_at,
    scheduled_ends_at,
    goal
  )
  values (
    current_user_id,
    'local'::public.focus_session_source,
    'active'::public.focus_session_status,
    v_activated_at,
    v_activated_at + make_interval(mins => duration_minutes),
    normalized_goal
  )
  returning * into new_session;

  return new_session;
end;
$function$;

revoke all
on function public.start_local_focus_session(integer, text)
from public, anon, authenticated;
grant execute
on function public.start_local_focus_session(integer, text)
to authenticated;

create or replace function public.mark_focus_request_activated(request_id uuid)
returns public.focus_requests
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_user_id uuid := auth.uid();
  v_activated_at timestamp with time zone := clock_timestamp();
  v_goal text;
  updated_request public.focus_requests;
begin
  if current_user_id is null then
    raise exception 'Authentication required';
  end if;

  update public.focus_requests
  set
    status = 'activated'::public.focus_request_status,
    activated_at = v_activated_at,
    ends_at = v_activated_at + make_interval(mins => duration_minutes)
  where id = request_id
    and requester_id = current_user_id
    and status = 'accepted'::public.focus_request_status
  returning * into updated_request;

  if updated_request.id is null then
    raise exception
      'Request not found, unauthorized, or request is not accepted';
  end if;

  select request_goal.goal
  into v_goal
  from public.focus_request_goals as request_goal
  where request_goal.focus_request_id = updated_request.id;

  insert into public.focus_sessions (
    user_id,
    focus_request_id,
    source,
    status,
    activated_at,
    scheduled_ends_at,
    goal
  )
  values (
    updated_request.requester_id,
    updated_request.id,
    'friend_request'::public.focus_session_source,
    'active'::public.focus_session_status,
    updated_request.activated_at,
    updated_request.ends_at,
    v_goal
  );

  return updated_request;
end;
$function$;

revoke all
on function public.mark_focus_request_activated(uuid)
from public, anon, authenticated;
grant execute
on function public.mark_focus_request_activated(uuid)
to authenticated;

comment on table public.focus_request_goals
is 'Optional focus-request goals. Requesters retain access; approvers can read them only while the request is pending.';
