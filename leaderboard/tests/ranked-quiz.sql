create function pg_temp.assert_true(p_condition boolean, p_label text) returns void
language plpgsql as $$
begin
  if p_condition is distinct from true then raise exception 'Assertion failed: %', p_label; end if;
end;
$$;

create function pg_temp.call(action text, body jsonb, session_hash text default null,
    proof text default encode(extensions.gen_random_bytes(32), 'hex'))
returns jsonb language sql as $$
  select public.wordminer_leaderboard(action, body, session_hash, proof);
$$;

create function pg_temp.credentials(nickname text, session_hash text, credential text default repeat('c', 64))
returns jsonb language sql as $$
  select jsonb_build_object('nickname', nickname, 'credential', credential, 'newSessionHash', session_hash);
$$;

create function pg_temp.answers(attempt_id uuid, correct_count int default 10)
returns jsonb language sql as $$
  select jsonb_build_object('attemptId', a.id, 'answers',
    (select jsonb_agg(case when slot <= correct_count then answer else (answer+1)%4 end order by slot)
     from unnest(a.answer_key) with ordinality k(answer, slot)))
  from wordminer_private.attempts a where a.id = attempt_id;
$$;

do $$
declare
  role_name text;
  table_name text;
begin
  foreach role_name in array array['anon', 'authenticated', 'service_role'] loop
    perform pg_temp.assert_true(not has_schema_privilege(role_name, 'wordminer_private', 'USAGE'), role_name || ' no private schema');
    foreach table_name in array array['accounts', 'sessions', 'vocab', 'attempts', 'bests', 'rate_windows', 'app_secrets'] loop
      perform pg_temp.assert_true(not has_table_privilege(role_name, 'wordminer_private.' || table_name,
        'SELECT, INSERT, UPDATE, DELETE'), role_name || ' no private table ' || table_name);
    end loop;
    perform pg_temp.assert_true(not has_function_privilege(role_name, 'wordminer_private.purge_expired()', 'EXECUTE'),
      role_name || ' no private function');
    perform pg_temp.assert_true(has_function_privilege(role_name,
      'public.wordminer_leaderboard(text,jsonb,text,text)', 'EXECUTE') = (role_name = 'service_role'),
      role_name || ' scoped RPC permissions');
  end loop;
end;
$$;

set role anon;
do $$
begin
  begin
    perform public.wordminer_leaderboard('rank', '{"course":"en"}', null, repeat('a',64));
    raise exception 'Anonymous role reached RPC';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;

set role service_role;
select pg_temp.assert_true(public.wordminer_leaderboard('rank', '{"course":"en"}', null, repeat('a',64)) =
  '{"ok":true,"rows":[]}'::jsonb, 'service role sees empty attested rank');
reset role;

do $$
declare
  course_name text;
  course_result record;
begin
  foreach course_name in array array['en','vi','ja','zh'] loop
    perform pg_temp.assert_true((select count(*) >= 50 from wordminer_private.vocab where course = course_name),
      course_name || ' seeded');
    select * into course_result from wordminer_private.make_quiz(course_name);
    perform pg_temp.assert_true(jsonb_array_length(course_result.questions) = 10
        and cardinality(course_result.answer_key) = 10, course_name || ' ten questions');
    perform pg_temp.assert_true((
      select count(distinct q.value->>'prompt') = 10
        and bool_and((select count(distinct option) from jsonb_array_elements_text(q.value->'options') o(option)) = 4)
        and bool_and(q.value ? 'prompt' and q.value ? 'options' and (q.value - 'prompt' - 'options') = '{}'::jsonb)
        and bool_and(q.value->'options'->>course_result.answer_key[q.position::int] = v.meaning)
      from jsonb_array_elements(course_result.questions) with ordinality q(value, position)
      join wordminer_private.vocab v on v.course = course_name and v.headword = split_part(q.value->>'prompt', chr(10), 2)
    ), course_name || ' unique course prompts, four distinct options and matching key');
  end loop;
end;
$$;

do $$
declare
  alice text := repeat('1',64);
  alice_alt text := repeat('2',64);
  alice_fresh text := repeat('5',64);
  bob text := repeat('3',64);
  login_failed text := repeat('4',64);
  aid uuid;
  bid uuid;
  eid uuid;
  b_owner uuid;
  a_owner uuid;
  quiz jsonb;
  graded_id uuid;
  first_payload jsonb;
  different_payload jsonb;
  first_result jsonb;
  bob_first_payload jsonb;
  best_seq bigint;
  nextval_before_retry bigint;
  j jsonb;
  stalled text := repeat('a',64);
  i int;
begin
  perform pg_temp.assert_true(pg_temp.call('register', pg_temp.credentials('가나다A', alice)) =
    '{"ok":true,"nickname":"가나다A"}'::jsonb, 'register valid Hangul alias');
  perform pg_temp.assert_true(pg_temp.call('register', pg_temp.credentials('가나다a', login_failed))->>'error' =
    'nickname_taken', 'case-insensitive nickname uniqueness');
  perform pg_temp.assert_true(pg_temp.call('register', pg_temp.credentials('Bob', bob))->>'ok' = 'true', 'register second user');
  perform pg_temp.assert_true(pg_temp.call('login', pg_temp.credentials('BOB', login_failed, repeat('d',64)))->>'error' =
    'invalid_credentials', 'reject wrong password');
  perform pg_temp.assert_true(pg_temp.call('login', pg_temp.credentials('NotHere', login_failed))->>'error' =
    'invalid_credentials', 'same failure for missing account');
  perform pg_temp.assert_true(pg_temp.call('login', pg_temp.credentials('가나다a', alice_alt))->>'nickname' =
    '가나다A', 'login preserves registered display case');
  perform pg_temp.assert_true((select count(distinct password_hash) = 2 and every(password_hash like '$2a$12$%')
    from wordminer_private.accounts), 'unique bcrypt salts and cost 12 for same credential');
  perform pg_temp.assert_true(pg_temp.call('me', '{}', alice_alt) = '{"ok":true,"nickname":"가나다A"}'::jsonb, 'me');
  update wordminer_private.sessions set expires_at = clock_timestamp() - interval '1 second' where token_hash = alice_alt;
  perform pg_temp.assert_true(pg_temp.call('me', '{}', alice_alt)->>'error' = 'unauthorized', 'session expiry');
  perform pg_temp.assert_true(pg_temp.call('me', '{}', alice)->>'ok' = 'true', 'session expiry does not change other sessions');

  select owner_id into a_owner from wordminer_private.sessions where token_hash = alice;
  select owner_id into b_owner from wordminer_private.sessions where token_hash = bob;
  quiz := pg_temp.call('start', '{"course":"ja","score":10}', alice);
  aid := (quiz->>'attemptId')::uuid;
  perform pg_temp.assert_true(quiz = pg_temp.call('start', '{"course":"ja"}', alice), 'live attempt reused');
  perform pg_temp.assert_true((quiz - 'ok' - 'attemptId' - 'questions') = '{}', 'no answer metadata at RPC');
  perform pg_temp.assert_true(pg_temp.call('submit', pg_temp.answers(aid), bob)->>'error' = 'attempt_not_found',
    'cannot submit another account attempt even with answers');
  perform pg_temp.assert_true(pg_temp.call('submit', jsonb_build_object('attemptId', aid, 'answers',
    '["0",0,0,0,0,0,0,0,0,0]'::jsonb), alice)->>'error' = 'invalid_request', 'reject string answer');
  begin
    update wordminer_private.attempts set submission_digest = decode(repeat('aa',32), 'hex') where id = aid;
    raise exception 'An unsubmitted row accepted a receipt';
  exception when check_violation then null;
  end;
  graded_id := aid;
  first_payload := pg_temp.answers(aid, 7);
  different_payload := jsonb_set(first_payload, '{answers,0}', to_jsonb(((first_payload#>>'{answers,0}')::int+1)%4));
  first_result := pg_temp.call('submit', first_payload || '{"score":10}', alice);
  perform pg_temp.assert_true(first_result = '{"ok":true,"score":7,"total":10}'::jsonb,
    'strict server grading, ignores submitted score');
  select last_value into nextval_before_retry from wordminer_private.attainment_order;
  perform pg_temp.assert_true(pg_temp.call('submit', first_payload, alice) = first_result, 'same exact grade on response retry');
  perform pg_temp.assert_true(pg_temp.call('login', pg_temp.credentials('가나다a', alice_fresh))->>'ok' = 'true',
    'new authenticated session for the same owner');
  perform pg_temp.assert_true(pg_temp.call('submit', first_payload, alice_fresh) = first_result,
    'receipt is bound to account, not the original session');
  perform pg_temp.assert_true(pg_temp.call('submit', first_payload, bob)->>'error' = 'attempt_not_found',
    'another account cannot replay a submitted receipt');
  perform pg_temp.assert_true(pg_temp.call('submit', different_payload, alice)->>'error' = 'attempt_used',
    'different answers cannot reuse a submitted attempt');
  update wordminer_private.attempts set expires_at = clock_timestamp() - interval '1 second' where id = aid;
  perform pg_temp.assert_true(pg_temp.call('submit', first_payload, alice) = first_result,
    'identical retry still works after quiz expiry while the receipt is retained');
  perform pg_temp.assert_true((select last_value = nextval_before_retry from wordminer_private.attainment_order),
    'retries never re-enter the best-score write');
  perform pg_temp.assert_true((select answer_key is null and questions is null and submitted_score = 7
      and octet_length(submission_digest) = 32 from wordminer_private.attempts where id = aid),
    'consumed rows retain only the grade and cryptographic digest, not question or answer data');
  begin
    update wordminer_private.attempts set submitted_score = null where id = aid;
    raise exception 'A submitted row accepted a missing score';
  exception when check_violation then null;
  end;
  begin
    update wordminer_private.attempts set submission_digest = decode('ff', 'hex') where id = aid;
    raise exception 'A submitted row accepted a malformed digest';
  exception when check_violation then null;
  end;
  select attained_order into best_seq from wordminer_private.bests where course = 'ja' and owner_id = a_owner;

  bid := (pg_temp.call('start', '{"course":"ja"}', bob)->>'attemptId')::uuid;
  bob_first_payload := pg_temp.answers(bid, 7);
  perform pg_temp.assert_true(pg_temp.call('submit', bob_first_payload, bob)->>'score' = '7', 'grade another account');
  aid := (pg_temp.call('start', '{"course":"ja"}', alice)->>'attemptId')::uuid;
  perform pg_temp.assert_true(pg_temp.call('submit', pg_temp.answers(aid, 6), alice)->>'score' = '6', 'grade lower attempt');
  aid := (pg_temp.call('start', '{"course":"ja"}', alice)->>'attemptId')::uuid;
  perform pg_temp.assert_true(pg_temp.call('submit', pg_temp.answers(aid, 7), alice)->>'score' = '7', 'grade equal attempt');
  perform pg_temp.assert_true((select score = 7 and attained_order = best_seq from wordminer_private.bests
    where course = 'ja' and owner_id = a_owner), 'lower or equal retakes do not change best or attainment order');
  perform pg_temp.assert_true(pg_temp.call('rank', '{"course":"ja"}') =
    '{"ok":true,"rows":[{"nickname":"가나다A","score":7},{"nickname":"Bob","score":7}]}'::jsonb, 'tie first attained');
  perform pg_temp.assert_true(pg_temp.call('rank', '{"course":"vi"}') = '{"ok":true,"rows":[]}'::jsonb, 'isolated course ranking');
  bid := (pg_temp.call('start', '{"course":"ja"}', bob)->>'attemptId')::uuid;
  perform pg_temp.assert_true(pg_temp.call('submit', pg_temp.answers(bid, 10), bob)->>'score' = '10', 'best updated on improvement');
  perform pg_temp.assert_true(pg_temp.call('submit', bob_first_payload, bob)->>'score' = '7',
    'replay returns the attempt score, not the current best');
  perform pg_temp.assert_true(pg_temp.call('rank', '{"course":"ja"}')->'rows'->0 =
    '{"nickname":"Bob","score":10}', 'higher score ranks first');

  eid := (pg_temp.call('start', '{"course":"zh"}', alice)->>'attemptId')::uuid;
  update wordminer_private.attempts set expires_at = clock_timestamp() - interval '1 second' where id = eid;
  perform pg_temp.assert_true(pg_temp.call('submit', pg_temp.answers(eid), alice)->>'error' = 'attempt_expired',
    'expired attempt rejected');
  perform pg_temp.assert_true((pg_temp.call('start', '{"course":"zh"}', alice)->>'attemptId')::uuid <> eid, 'expired attempt is replaced');
  perform pg_temp.assert_true(pg_temp.call('start', '{"course":"vi"}', alice)->>'ok' = 'true', 'sixth fresh start allowed');
  perform pg_temp.assert_true(pg_temp.call('start', '{"course":"en"}', alice)->>'error' = 'rate_limited',
    'seventh fresh start in 10 minutes across courses blocked');
  update wordminer_private.attempts set created_at = clock_timestamp() - interval '15 minutes' where owner_id = a_owner;
  insert into wordminer_private.attempts (owner_id, course, created_at, expires_at, submitted_at, submitted_score, submission_digest)
  select a_owner, 'en', clock_timestamp() - interval '15 minutes', clock_timestamp() - interval '5 minutes',
      clock_timestamp() - interval '14 minutes', 0, decode(repeat('00',32), 'hex') from generate_series(1,14);
  perform pg_temp.assert_true(pg_temp.call('start', '{"course":"en"}', alice)->>'error' = 'rate_limited',
    'twenty-first fresh start in 24 hours blocked independently');

  -- Fresh shard, exact proof; fixed windows count failed login calls as well.
  for i in 1..8 loop
    stalled := lpad(i::text,64,to_hex(i));
    perform pg_temp.assert_true(pg_temp.call('login', pg_temp.credentials('Throttled', login_failed), null, stalled)->>'error' =
      'invalid_credentials', 'failed alias login counts');
  end loop;
  perform pg_temp.assert_true(pg_temp.call('login', pg_temp.credentials('THROTTLED', login_failed))->>'error' =
    'rate_limited', 'case variants and new proofs cannot bypass alias budget');
  perform pg_temp.assert_true(wordminer_private.take_rate('test','same',3600,2)
    and wordminer_private.take_rate('test','same',3600,2)
    and not wordminer_private.take_rate('test','same',3600,2), 'fixed DB request budget');

  update wordminer_private.attempts set expires_at = clock_timestamp() - interval '3 days' where id = graded_id;
  perform wordminer_private.purge_expired();
  perform pg_temp.assert_true(pg_temp.call('submit', first_payload, alice)->>'error' = 'attempt_not_found',
    'receipt can no longer be replayed once purged');
  perform pg_temp.assert_true(pg_temp.call('logout', '{}', alice) = '{"ok":true}', 'logout revokes session');
  perform pg_temp.assert_true(pg_temp.call('me', '{}', alice)->>'error' = 'unauthorized', 'logged out session rejected');
  perform pg_temp.assert_true(pg_temp.call('login', pg_temp.credentials('Bob', login_failed))->>'ok' = 'true', 'another Bob session');
  perform pg_temp.assert_true(pg_temp.call('delete', '{}', bob) = '{"ok":true}', 'delete account');
  perform pg_temp.assert_true(pg_temp.call('me', '{}', login_failed)->>'error' = 'unauthorized', 'delete revokes all sessions');
  perform pg_temp.assert_true(not exists (select 1 from wordminer_private.accounts where id = b_owner)
    and not exists (select 1 from wordminer_private.attempts where owner_id = b_owner)
    and not exists (select 1 from wordminer_private.bests where owner_id = b_owner)
    and not exists (select 1 from wordminer_private.rate_windows where scope = 'submit:owner' and subject = b_owner::text),
    'delete cascades to ranking and attempt history and drops account limiter');
  perform wordminer_private.purge_expired();
  perform pg_temp.assert_true(not exists (select 1 from wordminer_private.sessions where token_hash = alice_alt), 'expiry purge');

  with synthetic as (
    insert into wordminer_private.accounts (nickname, alias, password_hash)
    select 'Other' || u.i, 'other' || u.i, '$test-only$' from generate_series(1,57) u(i) returning id
  )
  insert into wordminer_private.bests (owner_id, course, score) select id, 'ja', 5 from synthetic;
  j := pg_temp.call('rank', '{"course":"ja"}');
  perform pg_temp.assert_true(jsonb_array_length(j->'rows') = 50 and j->'rows'->0->>'nickname' = '가나다A', 'rank top 50');
end;
$$;

create table wordminer_test_concurrency as
with account as (
  insert into wordminer_private.accounts (nickname, alias, password_hash)
  values ('ParallelExact', 'parallelexact', '$test-only$'),
    ('ParallelDistinct', 'paralleldistinct', '$test-only$') returning id, alias
), session as (
  insert into wordminer_private.sessions (owner_id, token_hash)
  select id, repeat(case when alias = 'parallelexact' then '9' else '7' end,64) from account returning owner_id, token_hash
), attempt as (
  insert into wordminer_private.attempts (owner_id, course, questions, answer_key)
  select s.owner_id, 'en', q.questions, q.answer_key
  from session s cross join wordminer_private.make_quiz('en') q returning id, owner_id, answer_key
)
select u.alias, a.id as attempt_id, a.owner_id, s.token_hash as session_hash,
  jsonb_build_object('attemptId', a.id, 'answers', a.answer_key) as payload,
  jsonb_build_object('attemptId', a.id, 'answers',
    array(select (k+1)%4 from unnest(a.answer_key) with ordinality t(k, n) order by n)) as wrong_payload
from session s join attempt a using (owner_id) join account u on u.id = s.owner_id;

create table wordminer_test_attempt_updates (attempt_id uuid not null);
create function wordminer_test_count_attempt_update() returns trigger language plpgsql as $$
begin
  insert into public.wordminer_test_attempt_updates values (new.id);
  return new;
end;
$$;
create trigger wordminer_test_count_attempt_update after update on wordminer_private.attempts
for each row execute function wordminer_test_count_attempt_update();
\echo 'PostgreSQL ranked quiz assertions passed'
