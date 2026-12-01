\set ON_ERROR_STOP on
-- TEST DATABASE ONLY. Run as postgres in a disposable empty PostgreSQL database.
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'anon') THEN CREATE ROLE anon NOLOGIN; END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'service_role') THEN CREATE ROLE service_role NOLOGIN BYPASSRLS; END IF;
END $$;
CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY, email text);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
    SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;
CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$
    SELECT NULLIF(current_setting('request.jwt.claim.role', true), '');
$$;
CREATE TABLE public.profiles (
    id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    display_name text,
    avatar_url text,
    is_admin boolean NOT NULL DEFAULT false,
    updated_at timestamptz DEFAULT now()
);
CREATE TABLE public.animes (id bigserial PRIMARY KEY, slug text UNIQUE);
CREATE TABLE public.episodes (id bigserial PRIMARY KEY, anime_id bigint, episode_no int, title text);
CREATE TABLE public.video_sources (id bigserial PRIMARY KEY, episode_id bigint, video_url text);
CREATE TABLE public.site_settings (key text PRIMARY KEY, value text);
CREATE TABLE public.scraper_queue (
    id bigserial PRIMARY KEY, url text, title text, status text,
    error_message text, created_at timestamptz DEFAULT now(), updated_at timestamptz
);
GRANT USAGE ON SCHEMA public, auth TO anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO anon, authenticated, service_role;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated, service_role;
-- These intentionally unsafe legacy policies must not bypass restrictive guards.
DO $$ DECLARE t text; BEGIN
    FOREACH t IN ARRAY ARRAY['profiles','animes','episodes','video_sources','site_settings','scraper_queue'] LOOP
        EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
        EXECUTE format('CREATE POLICY legacy_open ON public.%I FOR ALL TO public USING (true) WITH CHECK (true)', t);
    END LOOP;
END $$;
