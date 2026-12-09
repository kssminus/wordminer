begin;

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create schema wordminer_private;
revoke all on schema wordminer_private from public, anon, authenticated, service_role;

create table wordminer_private.accounts (
  id uuid primary key default gen_random_uuid(),
  nickname text not null check (nickname collate "C" ~ '^[A-Za-z0-9_가-힣]{2,20}$'),
  alias text collate "C" unique not null check (alias = translate(nickname, 'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz')),
  password_hash text not null
);

create table wordminer_private.sessions (
  token_hash text primary key check (token_hash ~ '^[a-f0-9]{64}$'),
  owner_id uuid not null references wordminer_private.accounts on delete cascade,
  created_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null default (clock_timestamp() + interval '30 days')
);
create index sessions_owner_recent on wordminer_private.sessions (owner_id, created_at desc, token_hash);
create index sessions_expiry on wordminer_private.sessions (expires_at);

create table wordminer_private.vocab (
  course text not null check (course in ('en', 'vi', 'ja', 'zh')),
  headword text not null check (char_length(headword) between 1 and 160),
  meaning text not null check (char_length(meaning) between 1 and 200),
  primary key (course, headword)
);

create table wordminer_private.attempts (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references wordminer_private.accounts on delete cascade,
  course text not null check (course in ('en', 'vi', 'ja', 'zh')),
  created_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null default (clock_timestamp() + interval '10 minutes'),
  submitted_at timestamptz,
  submitted_score smallint,
  submission_digest bytea,
  questions jsonb,
  answer_key smallint[],
  check ((submitted_at is null and questions is not null and answer_key is not null
            and submitted_score is null and submission_digest is null
            and jsonb_array_length(questions) = 10 and cardinality(answer_key) = 10)
      or (submitted_at is not null and questions is null and answer_key is null
            and submitted_score is not null and submitted_score between 0 and 10
            and submission_digest is not null and octet_length(submission_digest) = 32))
);
create index attempts_owner_recent on wordminer_private.attempts (owner_id, created_at desc);
create index attempts_expiry on wordminer_private.attempts (expires_at);

create sequence wordminer_private.attainment_order;
create table wordminer_private.bests (
  course text not null check (course in ('en', 'vi', 'ja', 'zh')),
  owner_id uuid not null references wordminer_private.accounts on delete cascade,
  score smallint not null check (score between 0 and 10),
  attained_order bigint not null default nextval('wordminer_private.attainment_order'::regclass),
  primary key (course, owner_id)
);
create index bests_rank on wordminer_private.bests (course, score desc, attained_order, owner_id);
create index bests_owner on wordminer_private.bests (owner_id);

create table wordminer_private.rate_windows (
  scope text not null,
  subject text not null,
  window_start timestamptz not null,
  hits integer not null check (hits > 0),
  primary key (scope, subject, window_start)
);
create index rate_windows_age on wordminer_private.rate_windows (window_start);

create table wordminer_private.app_secrets (
  only_row boolean primary key default true check (only_row),
  dummy_hash text not null,
  submit_hmac_key bytea not null check (octet_length(submit_hmac_key) = 32)
);
insert into wordminer_private.app_secrets (dummy_hash, submit_hmac_key)
values (extensions.crypt(encode(extensions.gen_random_bytes(32), 'hex'), extensions.gen_salt('bf', 12)),
  extensions.gen_random_bytes(32));

alter table wordminer_private.accounts enable row level security;
alter table wordminer_private.sessions enable row level security;
alter table wordminer_private.vocab enable row level security;
alter table wordminer_private.attempts enable row level security;
alter table wordminer_private.bests enable row level security;
alter table wordminer_private.rate_windows enable row level security;
alter table wordminer_private.app_secrets enable row level security;
revoke all on all tables in schema wordminer_private from public, anon, authenticated, service_role;
revoke all on all sequences in schema wordminer_private from public, anon, authenticated, service_role;

create function wordminer_private.take_rate(p_scope text, p_subject text, p_seconds int, p_limit int)
returns boolean language sql volatile set search_path = '' as $$
  with taken as (
    insert into wordminer_private.rate_windows as w (scope, subject, window_start, hits)
    values (p_scope, p_subject, to_timestamp(floor(extract(epoch from clock_timestamp()) / p_seconds) * p_seconds), 1)
    on conflict (scope, subject, window_start) do update set hits = w.hits + 1 where w.hits < p_limit
    returning 1
  )
  select exists (select 1 from taken);
$$;

create function wordminer_private.purge_expired()
returns void language plpgsql set search_path = '' as $$
begin
  delete from wordminer_private.rate_windows where window_start < clock_timestamp() - interval '2 days';
  delete from wordminer_private.attempts where expires_at < clock_timestamp() - interval '2 days';
  delete from wordminer_private.sessions where expires_at <= clock_timestamp();
end;
$$;

create function wordminer_private.make_quiz(p_course text, out questions jsonb, out answer_key smallint[])
language sql volatile set search_path = '' as $$
  with picked as materialized (
    select v.headword, v.meaning, random() as question_order
    from wordminer_private.vocab v where v.course = p_course
    order by question_order limit 10
  ), questions_with_keys as (
    select p.question_order, jsonb_build_object(
      'prompt', '다음 단어의 한국어 뜻은 무엇인가요?' || chr(10) || p.headword,
      'options', o.options
    ) as question, o.correct
    from picked p cross join lateral (
      select jsonb_agg(t.meaning order by t.position) as options,
        (min(t.position) filter (where t.correct) - 1)::smallint as correct
      from (
        select c.*, row_number() over (order by random()) as position
        from (
          select p.meaning, true as correct
          union all
          select d.meaning, false
          from (
            select unique_distractors.meaning
            from (
              select distinct v.meaning
              from wordminer_private.vocab v where v.course = p_course and v.meaning <> p.meaning
            ) unique_distractors order by random() limit 3
          ) d
        ) c
      ) t
      having count(*) = 4
    ) o
  )
  select jsonb_agg(question order by question_order), array_agg(correct order by question_order)
  from questions_with_keys;
$$;

revoke all on all functions in schema wordminer_private from public, anon, authenticated, service_role;

-- Public is the PostgREST-exposed schema. This is the only WordMiner object there.
-- Only the Edge Function's server role can execute it. All protected data resides elsewhere.
create function public.wordminer_leaderboard(p_action text, p_data jsonb, p_session_hash text, p_proof text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_account wordminer_private.accounts%rowtype;
  v_attempt wordminer_private.attempts%rowtype;
  v_owner uuid;
  v_display text;
  v_alias text;
  v_credential text;
  v_hash text;
  v_new_session text;
  v_course text;
  v_attempt_id text;
  v_questions jsonb;
  v_key smallint[];
  v_answers smallint[];
  v_submission_digest bytea;
  v_rows jsonb;
  v_score int;
  v_proof_limit int;
  v_shard_limit int;
  v_window int := 60;
  v_invalid constant jsonb := '{"ok":false,"error":"invalid_request"}';
  v_unauthorized constant jsonb := '{"ok":false,"error":"unauthorized"}';
  v_limited constant jsonb := '{"ok":false,"error":"rate_limited"}';
begin
  if p_action is null or p_proof is null or p_proof !~ '^[a-f0-9]{64}$'
      or jsonb_typeof(p_data) is distinct from 'object' then
    return v_invalid;
  end if;

  case p_action
    when 'register' then v_shard_limit := 4; v_proof_limit := 4; v_window := 900;
    when 'login' then v_shard_limit := 8; v_proof_limit := 12;
    when 'rank' then v_shard_limit := 90; v_proof_limit := 60;
    when 'start' then v_shard_limit := 30; v_proof_limit := 30;
    when 'submit' then v_shard_limit := 30; v_proof_limit := 30;
    when 'me' then v_shard_limit := 60; v_proof_limit := 60;
    when 'logout', 'delete' then v_shard_limit := 30; v_proof_limit := 30;
    else return v_invalid;
  end case;
  if not wordminer_private.take_rate(p_action || ':shard', left(p_proof, 1), 60, v_shard_limit) then
    return v_limited;
  end if;
  if not wordminer_private.take_rate(p_action || ':proof', p_proof, v_window, v_proof_limit) then
    return v_limited;
  end if;

  if p_action in ('register', 'login') then
    v_display := p_data->>'nickname';
    v_credential := p_data->>'credential';
    v_new_session := p_data->>'newSessionHash';
    if v_display is null or v_display collate "C" !~ '^[A-Za-z0-9_가-힣]{2,20}$'
        or v_credential is null or v_credential !~ '^[a-f0-9]{64}$'
        or v_new_session is null or v_new_session !~ '^[a-f0-9]{64}$' then
      return v_invalid;
    end if;
    v_alias := translate(v_display, 'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz');
    if p_action = 'register' then
      insert into wordminer_private.accounts (nickname, alias, password_hash)
      values (v_display, v_alias, extensions.crypt(v_credential, extensions.gen_salt('bf', 12)))
      on conflict (alias) do nothing returning * into v_account;
      if not found then return '{"ok":false,"error":"nickname_taken"}'; end if;
    else
      if not wordminer_private.take_rate('login:alias', encode(extensions.digest(v_alias, 'sha256'), 'hex'), 900, 8) then
        return v_limited;
      end if;
      select a.* into v_account from wordminer_private.accounts a where a.alias = v_alias for update;
      v_hash := coalesce(v_account.password_hash, (select dummy_hash from wordminer_private.app_secrets));
      if extensions.crypt(v_credential, v_hash) is distinct from v_hash or v_account.id is null then
        return '{"ok":false,"error":"invalid_credentials"}';
      end if;
    end if;
    insert into wordminer_private.sessions (token_hash, owner_id) values (v_new_session, v_account.id);
    delete from wordminer_private.sessions as s where s.owner_id = v_account.id and s.token_hash in (
      select old.token_hash from wordminer_private.sessions old where old.owner_id = v_account.id
      order by old.created_at desc, old.token_hash offset 5
    );
    return jsonb_build_object('ok', true, 'nickname', v_account.nickname);
  end if;

  if p_action in ('rank', 'start') then
    v_course := p_data->>'course';
    if v_course is null or v_course not in ('en', 'vi', 'ja', 'zh') then return v_invalid; end if;
  end if;
  if p_action = 'rank' then
    select coalesce(jsonb_agg(jsonb_build_object('nickname', r.nickname, 'score', r.score)
        order by r.score desc, r.attained_order, r.owner_id), '[]'::jsonb)
    into v_rows
    from (
      select a.nickname, b.score, b.attained_order, b.owner_id
      from wordminer_private.bests b join wordminer_private.accounts a on a.id = b.owner_id
      where b.course = v_course order by b.score desc, b.attained_order, b.owner_id limit 50
    ) r;
    return jsonb_build_object('ok', true, 'rows', v_rows);
  end if;

  if p_session_hash is null or p_session_hash !~ '^[a-f0-9]{64}$' then return v_unauthorized; end if;
  select s.owner_id into v_owner from wordminer_private.sessions s
  where s.token_hash = p_session_hash and s.expires_at > clock_timestamp();
  if not found then return v_unauthorized; end if;

  -- Serialize protected actions per account across sessions and Edge instances.
  select a.* into v_account from wordminer_private.accounts a where a.id = v_owner for update;
  if not found or not exists (
    select 1 from wordminer_private.sessions s
    where s.token_hash = p_session_hash and s.owner_id = v_owner and s.expires_at > clock_timestamp()
  ) then return v_unauthorized; end if;

  if p_action = 'me' then
    return jsonb_build_object('ok', true, 'nickname', v_account.nickname);
  elsif p_action = 'logout' then
    delete from wordminer_private.sessions where token_hash = p_session_hash;
    return '{"ok":true}';
  elsif p_action = 'delete' then
    delete from wordminer_private.rate_windows where scope = 'submit:owner' and subject = v_owner::text;
    delete from wordminer_private.accounts where id = v_owner;
    return '{"ok":true}';
  elsif p_action = 'start' then
    select a.* into v_attempt from wordminer_private.attempts a
    where a.owner_id = v_owner and a.course = v_course and a.submitted_at is null and a.expires_at > clock_timestamp()
    order by a.created_at desc limit 1;
    if not found then
      if (select count(*) from wordminer_private.attempts a
          where a.owner_id = v_owner and a.created_at > clock_timestamp() - interval '10 minutes') >= 6
          or (select count(*) from wordminer_private.attempts a
              where a.owner_id = v_owner and a.created_at > clock_timestamp() - interval '24 hours') >= 20 then
        return v_limited;
      end if;
      select q.questions, q.answer_key into v_questions, v_key from wordminer_private.make_quiz(v_course) q;
      if coalesce(cardinality(v_key), 0) <> 10 then
        return '{"ok":false,"error":"quiz_unavailable"}';
      end if;
      insert into wordminer_private.attempts (owner_id, course, questions, answer_key)
      values (v_owner, v_course, v_questions, v_key) returning * into v_attempt;
    end if;
    return jsonb_build_object('ok', true, 'attemptId', v_attempt.id, 'questions', v_attempt.questions);
  elsif p_action = 'submit' then
    v_attempt_id := p_data->>'attemptId';
    if v_attempt_id is null or v_attempt_id !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
        or jsonb_typeof(p_data->'answers') is distinct from 'array' then return v_invalid; end if;
    if jsonb_array_length(p_data->'answers') <> 10 or exists (
      select 1 from jsonb_array_elements(p_data->'answers') as a(answer)
      where jsonb_typeof(a.answer) <> 'number' or a.answer::text !~ '^[0-3]$'
    ) then return v_invalid; end if;
    if not wordminer_private.take_rate('submit:owner', v_owner::text, 60, 30) then return v_limited; end if;

    select a.* into v_attempt from wordminer_private.attempts a
    where a.id = v_attempt_id::uuid and a.owner_id = v_owner for update;
    if not found then return '{"ok":false,"error":"attempt_not_found"}'; end if;
    if v_attempt.submitted_at is null and v_attempt.expires_at <= clock_timestamp() then
      return '{"ok":false,"error":"attempt_expired"}';
    end if;

    select array_agg((a.answer::text)::smallint order by a.position) into v_answers
    from jsonb_array_elements(p_data->'answers') with ordinality as a(answer, position);
    -- Ten single-digit indices have an unambiguous encoding. Key the digest
    -- because the answer space is too small for a plain hash, and bind the
    -- receipt to this account and attempt so digests cannot be compared across attempts.
    select extensions.hmac(
      convert_to('wordminer/submit/v1:' || v_owner::text || ':' || v_attempt.id::text || ':' ||
        array_to_string(v_answers, ''), 'UTF8'),
      s.submit_hmac_key, 'sha256'
    ) into strict v_submission_digest from wordminer_private.app_secrets s;
    if v_attempt.submitted_at is not null then
      if v_attempt.submission_digest = v_submission_digest then
        return jsonb_build_object('ok', true, 'score', v_attempt.submitted_score, 'total', 10);
      end if;
      return '{"ok":false,"error":"attempt_used"}';
    end if;

    select count(*)::int into v_score
    from unnest(v_answers, v_attempt.answer_key) as a(answer, correct)
    where a.answer = a.correct;
    update wordminer_private.attempts
    set submitted_at = clock_timestamp(), submitted_score = v_score, submission_digest = v_submission_digest,
        questions = null, answer_key = null where id = v_attempt.id;
    insert into wordminer_private.bests as b (course, owner_id, score)
    values (v_attempt.course, v_owner, v_score)
    on conflict (course, owner_id) do update set score = excluded.score, attained_order = excluded.attained_order
    where excluded.score > b.score;
    return jsonb_build_object('ok', true, 'score', v_score, 'total', 10);
  end if;
  return v_invalid;
end;
$$;

revoke all on function public.wordminer_leaderboard(text, jsonb, text, text) from public, anon, authenticated, service_role;
grant execute on function public.wordminer_leaderboard(text, jsonb, text, text) to service_role;

commit;
