-- QAZTEST PRO schema. Run this in Supabase SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  email text not null unique,
  role text not null default 'student' check (role in ('teacher','student')),
  created_at timestamptz not null default now()
);

create table if not exists public.tests (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text not null,
  level text not null default 'B1',
  created_by uuid not null references public.profiles(id) on delete cascade,
  is_published boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.questions (
  id uuid primary key default gen_random_uuid(),
  test_id uuid not null references public.tests(id) on delete cascade,
  position integer not null,
  prompt text not null,
  options jsonb not null check (jsonb_typeof(options) = 'array' and jsonb_array_length(options) = 4),
  correct_index integer not null check (correct_index between 0 and 3),
  unique(test_id, position)
);

create table if not exists public.attempts (
  id uuid primary key default gen_random_uuid(),
  test_id uuid not null references public.tests(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  score integer not null,
  total integer not null,
  answers jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  check (score between 0 and total)
);

create index if not exists tests_creator_idx on public.tests(created_by);
create index if not exists questions_test_idx on public.questions(test_id, position);
create index if not exists attempts_student_idx on public.attempts(student_id, created_at desc);

create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles(id, full_name, email, role)
  values(new.id, coalesce(new.raw_user_meta_data->>'full_name',''), new.email, 'student')
  on conflict (id) do nothing;
  return new;
end; $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

create or replace function public.is_teacher() returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.profiles where id=auth.uid() and role='teacher');
$$;

alter table public.profiles enable row level security;
alter table public.tests enable row level security;
alter table public.questions enable row level security;
alter table public.attempts enable row level security;

create policy "profiles read self or teacher" on public.profiles for select to authenticated using (id=auth.uid() or public.is_teacher());
create policy "teachers update own profile only" on public.profiles for update to authenticated using (id=auth.uid() and role='teacher') with check (id=auth.uid() and role='teacher');
create policy "teachers manage own tests" on public.tests for all to authenticated using (created_by=auth.uid() and public.is_teacher()) with check (created_by=auth.uid() and public.is_teacher());
create policy "students read published tests" on public.tests for select to authenticated using (is_published=true);
create policy "teachers manage questions for own tests" on public.questions for all to authenticated using (exists(select 1 from public.tests t where t.id=test_id and t.created_by=auth.uid() and public.is_teacher())) with check (exists(select 1 from public.tests t where t.id=test_id and t.created_by=auth.uid() and public.is_teacher()));
create policy "students read questions of published tests" on public.questions for select to authenticated using (exists(select 1 from public.tests t where t.id=test_id and t.is_published=true));
create policy "students create own attempts" on public.attempts for insert to authenticated with check (student_id=auth.uid() and not public.is_teacher());
create policy "students read own and teachers read own tests attempts" on public.attempts for select to authenticated using (student_id=auth.uid() or exists(select 1 from public.tests t where t.id=test_id and t.created_by=auth.uid() and public.is_teacher()));

-- Never expose the questions table to browser SELECT. RPCs return only role-appropriate fields.
revoke select on public.questions from authenticated;
grant insert, update, delete on public.questions to authenticated;

create or replace function public.student_list_tests() returns jsonb
language sql stable security definer set search_path=public as $$
 select coalesce(jsonb_agg(jsonb_build_object(
   'id',t.id,'title',t.title,'category',t.category,'level',t.level,
   'questions',(select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'position',q.position,'prompt',q.prompt,'options',q.options) order by q.position),'[]'::jsonb) from public.questions q where q.test_id=t.id)
 ) order by t.created_at desc),'[]'::jsonb)
 from public.tests t where t.is_published=true and auth.uid() is not null;
$$;
grant execute on function public.student_list_tests() to authenticated;

create or replace function public.teacher_list_tests() returns jsonb
language plpgsql stable security definer set search_path=public as $$
begin
 if not public.is_teacher() then raise exception 'Teacher access required'; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'title',t.title,'category',t.category,'level',t.level,'is_published',t.is_published,'created_at',t.created_at,'questions',(select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'position',q.position,'prompt',q.prompt,'options',q.options,'correct_index',q.correct_index) order by q.position),'[]'::jsonb) from public.questions q where q.test_id=t.id)) order by t.created_at desc),'[]'::jsonb) from public.tests t where t.created_by=auth.uid());
end; $$;
grant execute on function public.teacher_list_tests() to authenticated;

-- Grading happens in the database; correct answers are never returned to the student client.
create or replace function public.submit_test_attempt(p_test_id uuid, p_answers jsonb) returns jsonb
language plpgsql security definer set search_path=public as $$
declare v_total integer; v_score integer; v_attempt uuid;
begin
 if auth.uid() is null or public.is_teacher() then raise exception 'Student login required'; end if;
 if not exists(select 1 from public.tests where id=p_test_id and is_published=true) then raise exception 'Test is unavailable'; end if;
 select count(*), count(*) filter (where (p_answers->>q.id::text)::integer=q.correct_index)
 into v_total,v_score from public.questions q where q.test_id=p_test_id;
 if v_total=0 then raise exception 'Test has no questions'; end if;
 insert into public.attempts(test_id,student_id,score,total,answers) values(p_test_id,auth.uid(),v_score,v_total,p_answers) returning id into v_attempt;
 return jsonb_build_object('attempt_id',v_attempt,'score',v_score,'total',v_total);
end; $$;
grant execute on function public.submit_test_attempt(uuid,jsonb) to authenticated;
-- Prevent forged scores even if a student attempts a direct insert instead of the grading RPC.
drop policy if exists "students create own attempts" on public.attempts;
create policy "students create correctly graded own attempts" on public.attempts for insert to authenticated
with check (
  student_id=auth.uid() and not public.is_teacher() and
  score=(select count(*) from public.questions q where q.test_id=attempts.test_id and (attempts.answers->>q.id::text)::integer=q.correct_index) and
  total=(select count(*) from public.questions q where q.test_id=attempts.test_id)
);
