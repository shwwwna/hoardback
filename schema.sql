-- Hopescroll initial schema. Target: Supabase Postgres.
-- Every user table has RLS on. Server jobs use the secret key and bypass RLS.

create extension if not exists vector;

create type save_status  as enum ('queued', 'ready', 'needs_content', 'failed', 'archived');
create type save_kind    as enum ('cook', 'buy', 'visit', 'make', 'move', 'learn', 'read', 'watch', 'habit', 'use', 'other');
create type capture_via  as enum ('paste', 'upload', 'ios_shortcut', 'android_share', 'import');
create type item_status  as enum ('proposed', 'accepted', 'done', 'skipped');
create type book_status  as enum ('draft', 'generating', 'ready', 'failed');
create type job_status   as enum ('queued', 'running', 'done', 'failed');

create table profiles (
  id                 uuid primary key references auth.users (id) on delete cascade,
  timezone           text not null default 'UTC',
  plan               text not null default 'free' check (plan in ('free', 'plus')),
  stripe_customer_id text unique,
  digest_paused_at   timestamptz,     -- set after 4 ignored plans or on unsubscribe; null = sending
  digest_weekday     smallint not null default 0 check (digest_weekday between 0 and 6), -- 0 = Sunday
  digest_hour        smallint not null default 17 check (digest_hour between 0 and 23),
  weekly_minutes     integer not null default 180 check (weekly_minutes > 0),
  keep_screenshots   boolean not null default false,
  created_at         timestamptz not null default now()
);

create table capture_tokens (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references profiles (id) on delete cascade,
  token_hash   text not null unique,  -- sha256 of the token, never the token
  label        text not null default 'iPhone Shortcut',
  last_used_at timestamptz,
  revoked_at   timestamptz,
  created_at   timestamptz not null default now()
);

create table topics (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references profiles (id) on delete cascade,
  name       text not null,
  created_at timestamptz not null default now(),
  unique (id, user_id)
);
create unique index topics_user_name on topics (user_id, lower(name));

create table saves (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references profiles (id) on delete cascade,
  topic_id       uuid,
  status         save_status not null default 'queued',
  via            capture_via not null,
  source_url     text,
  canonical_url  text,
  platform       text,
  creator_handle text,
  raw_text       text,            -- page text, or caption transcribed from the screenshot; feeds the copy check, never printed
  title          text,
  summary        text,            -- our own words
  key_points     jsonb not null default '[]'::jsonb,
  links          jsonb not null default '[]'::jsonb,  -- [{url, label}] named in the post, http(s) only
  kind           save_kind,
  minutes        integer check (minutes > 0),
  cost_hint      text,
  place          text,
  expires_on     date,
  user_note      text,
  embedding      vector(384),
  saved_at       timestamptz not null default now(),
  created_at     timestamptz not null default now(),
  unique (id, user_id),
  foreign key (topic_id, user_id) references topics (id, user_id) on delete set null (topic_id)
);
create unique index saves_user_url on saves (user_id, canonical_url) where canonical_url is not null;
create index saves_user_status on saves (user_id, status, saved_at desc);
create index saves_user_topic on saves (user_id, topic_id);
create index saves_embedding on saves using hnsw (embedding vector_cosine_ops);

-- Up to 10 screenshots per save. Rows go when the files are deleted after a successful read.
create table save_images (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references profiles (id) on delete cascade,
  save_id    uuid not null,
  path       text not null unique check (starts_with(path, user_id::text || '/') and path not like '%..%'),
  position   smallint not null check (position between 0 and 9),
  created_at timestamptz not null default now(),
  unique (save_id, position),
  foreign key (save_id, user_id) references saves (id, user_id) on delete cascade
);

create table plans (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references profiles (id) on delete cascade,
  week_start date not null,
  sent_at    timestamptz,
  created_at timestamptz not null default now(),
  unique (user_id, week_start),
  unique (id, user_id)
);

create table plan_items (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references profiles (id) on delete cascade,
  plan_id    uuid not null,
  save_id    uuid not null,
  status     item_status not null default 'proposed',
  day        date,
  reason     text not null,       -- one line: why this, why now
  unique (plan_id, save_id),
  unique (id, user_id),
  foreign key (plan_id, user_id) references plans (id, user_id) on delete cascade,
  foreign key (save_id, user_id) references saves (id, user_id) on delete cascade
);
create index plan_items_save on plan_items (user_id, save_id);

-- One row each time the user does a save, with or without a plan. Survives deleting the save.
create table completions (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references profiles (id) on delete cascade,
  save_id      uuid,
  plan_item_id uuid,
  done_on      date not null default current_date,  -- the app sends the user's local date
  note         text,
  photo_path   text check (starts_with(photo_path, user_id::text || '/') and photo_path not like '%..%'),
  created_at   timestamptz not null default now(),
  foreign key (save_id, user_id) references saves (id, user_id) on delete set null (save_id),
  foreign key (plan_item_id, user_id) references plan_items (id, user_id) on delete set null (plan_item_id)
);
create index completions_save on completions (user_id, save_id);
create unique index completions_plan_item on completions (plan_item_id) where plan_item_id is not null;

create table books (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references profiles (id) on delete cascade,
  topic_id   uuid,
  title      text not null,
  subtitle   text,
  intro      text,
  status     book_status not null default 'draft',
  pdf_path   text check (starts_with(pdf_path, user_id::text || '/') and pdf_path not like '%..%'),
  page_count integer,
  created_at timestamptz not null default now(),
  unique (id, user_id),
  foreign key (topic_id, user_id) references topics (id, user_id) on delete set null (topic_id)
);

create table book_entries (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references profiles (id) on delete cascade,
  book_id       uuid not null,
  save_id       uuid,
  chapter_title text not null,
  chapter_order integer not null,
  entry_order   integer not null,
  heading       text not null,
  body          jsonb not null,   -- {lede, steps[], tips[]}
  credit_line   text not null,
  credit_url    text,            -- null when the save came from a screenshot with no link
  done_on       date,            -- copied from completions, so the book survives deleting the save
  done_note     text,
  photo_path    text check (starts_with(photo_path, user_id::text || '/') and photo_path not like '%..%'),
  unique (book_id, chapter_order, entry_order) deferrable initially immediate,  -- allows reordering
  foreign key (book_id, user_id) references books (id, user_id) on delete cascade,
  foreign key (save_id, user_id) references saves (id, user_id) on delete set null (save_id)
);

create table jobs (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references profiles (id) on delete cascade,
  type       text not null check (type in ('enrich_save', 'weekly_plan', 'build_book', 'render_pdf')),
  payload    jsonb not null default '{}'::jsonb,
  status     job_status not null default 'queued',
  attempts   smallint not null default 0,
  run_after  timestamptz not null default now(),
  locked_at  timestamptz,
  last_error text,
  created_at timestamptz not null default now()
);
create index jobs_ready on jobs (run_after) where status = 'queued';

create table ai_usage (
  id            bigint generated always as identity primary key,
  user_id       uuid not null references profiles (id) on delete cascade,
  job_type      text not null,
  model         text not null,
  input_tokens  integer not null,
  output_tokens integer not null,
  cost_usd      numeric(10, 6) not null,
  created_at    timestamptz not null default now()
);
create index ai_usage_user_month on ai_usage (user_id, created_at);

-- Insert the event id in the same transaction as the change it causes; a conflict means already handled.
create table stripe_events (
  id          text primary key,
  type        text not null,
  received_at timestamptz not null default now()
);

-- Workers claim jobs here. SKIP LOCKED stops two workers taking the same job.
-- A job locked for over 10 minutes is treated as crashed and retried, up to 4 attempts
-- (the first try, then retries after 1, 5 and 25 minutes).
create function claim_jobs(batch integer default 5) returns setof jobs
language sql security definer set search_path = public as $$
  update jobs set status = 'running', locked_at = now(), attempts = attempts + 1
  where id in (
    select id from jobs
    where attempts < 4
      and ((status = 'queued' and run_after <= now())
        or (status = 'running' and locked_at < now() - interval '10 minutes'))
    order by run_after
    limit batch
    for update skip locked
  )
  returning *;
$$;
revoke execute on function claim_jobs(integer) from public, anon, authenticated;
grant execute on function claim_jobs(integer) to service_role;

create function match_saves(query vector(384), max_results integer default 20)
returns table (id uuid, title text, similarity double precision)
language sql stable security invoker set search_path = public as $$
  select s.id, s.title, 1 - (s.embedding <=> query)
  from saves s
  where s.user_id = auth.uid() and s.status = 'ready' and s.embedding is not null
  order by s.embedding <=> query
  limit max_results;
$$;

create function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id) values (new.id);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

-- Row level security
alter table profiles       enable row level security;
alter table capture_tokens enable row level security;
alter table topics         enable row level security;
alter table saves          enable row level security;
alter table save_images    enable row level security;
alter table plans          enable row level security;
alter table plan_items     enable row level security;
alter table completions    enable row level security;
alter table books          enable row level security;
alter table book_entries   enable row level security;
alter table jobs           enable row level security;  -- no policy: server only
alter table ai_usage       enable row level security;  -- no policy: server only
alter table stripe_events  enable row level security;  -- no policy: server only

create policy own_profile_read   on profiles for select to authenticated using (id = (select auth.uid()));
create policy own_profile_update on profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy own_rows on topics       for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy own_rows on saves        for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy own_rows on save_images  for select to authenticated using (user_id = (select auth.uid()));
create policy own_rows on plans        for select to authenticated using (user_id = (select auth.uid()));
create policy own_rows on plan_items   for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy own_rows on completions  for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy own_rows on books        for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy own_rows on book_entries for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Explicit grants. The browser can edit only the columns listed here. Creating saves, plans and
-- books, attaching files and changing status go through server routes, which enforce plan limits.
revoke all on profiles, capture_tokens, topics, saves, save_images, plans, plan_items, completions,
              books, book_entries, jobs, ai_usage, stripe_events from anon, authenticated;
grant select on profiles, topics, saves, save_images, plans, plan_items, completions, books, book_entries
  to authenticated;
grant update (timezone, digest_weekday, digest_hour, digest_paused_at, weekly_minutes, keep_screenshots)
  on profiles to authenticated;
grant insert, update, delete on topics to authenticated;
grant update (topic_id, title, summary, key_points, links, kind, minutes, cost_hint, place, expires_on, user_note)
  on saves to authenticated;
grant update (status, day) on plan_items to authenticated;
grant insert (user_id, save_id, plan_item_id, done_on, note), update (done_on, note)
  on completions to authenticated;
grant update (title, subtitle, intro) on books to authenticated;
grant update (chapter_title, chapter_order, entry_order, heading, body, done_note), delete
  on book_entries to authenticated;
-- Deleting saves, completions and books is also a server route, because their files must be deleted too.
grant all on profiles, capture_tokens, topics, saves, save_images, plans, plan_items, completions,
             books, book_entries, jobs, ai_usage, stripe_events to service_role;
