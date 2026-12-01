\set ON_ERROR_STOP on

-- Deterministic users.
DELETE FROM public.scraper_queue;
DELETE FROM public.video_sources;
DELETE FROM public.episodes;
DELETE FROM public.animes;
DELETE FROM public.site_settings;
DELETE FROM public.profiles;
DELETE FROM auth.users;

INSERT INTO auth.users (id, email) VALUES
    ('11111111-1111-4111-8111-111111111111', 'admin@example.com'),
    ('22222222-2222-4222-8222-222222222222', 'user@example.com');

INSERT INTO public.profiles (id, display_name) VALUES
    ('11111111-1111-4111-8111-111111111111', 'Admin'),
    ('22222222-2222-4222-8222-222222222222', 'User');

-- Trusted SQL-editor style bootstrap (session_user is postgres).
UPDATE public.profiles SET is_admin = true
WHERE id = '11111111-1111-4111-8111-111111111111';

INSERT INTO public.site_settings (key, value) VALUES
    ('maintenance_mode', 'false'),
    ('system_notification', 'hi'),
    ('private_secret', 'do-not-expose');

INSERT INTO public.animes (slug) VALUES ('existing-anime');
INSERT INTO public.scraper_queue (url, title, status)
VALUES ('https://anoboy7.com/queue-item', 'Fixture', 'pending');

DO $$
DECLARE n int;
BEGIN
    SELECT count(*) INTO n FROM public.profiles WHERE is_admin;
    IF n <> 1 THEN RAISE EXCEPTION 'FAIL: bootstrap admin not set (n=%)', n; END IF;
END $$;

-- ── Non-admin authenticated user ────────────────────────────────────
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '22222222-2222-4222-8222-222222222222', false);
SELECT set_config('request.jwt.claim.role', 'authenticated', false);

DO $$
DECLARE n int; rows int;
BEGIN
    -- Own profile visible, admin profile hidden.
    SELECT count(*) INTO n FROM public.profiles;
    IF n <> 1 THEN RAISE EXCEPTION 'FAIL: non-admin sees % profile rows', n; END IF;

    -- Catalog is public read.
    SELECT count(*) INTO n FROM public.animes;
    IF n <> 1 THEN RAISE EXCEPTION 'FAIL: catalog not readable (n=%)', n; END IF;

    -- Only the two public settings keys are visible.
    SELECT count(*) INTO n FROM public.site_settings;
    IF n <> 2 THEN RAISE EXCEPTION 'FAIL: settings visible % rows', n; END IF;
    SELECT count(*) INTO n FROM public.site_settings WHERE key = 'private_secret';
    IF n <> 0 THEN RAISE EXCEPTION 'FAIL: private setting leaked'; END IF;

    -- Queue is hidden and cannot be tampered with.
    SELECT count(*) INTO n FROM public.scraper_queue;
    IF n <> 0 THEN RAISE EXCEPTION 'FAIL: queue visible to non-admin'; END IF;
    UPDATE public.scraper_queue SET status = 'forged';
    GET DIAGNOSTICS rows = ROW_COUNT;
    IF rows <> 0 THEN RAISE EXCEPTION 'FAIL: non-admin updated queue'; END IF;
    DELETE FROM public.scraper_queue;
    GET DIAGNOSTICS rows = ROW_COUNT;
    IF rows <> 0 THEN RAISE EXCEPTION 'FAIL: non-admin deleted queue'; END IF;

    -- Own display name update works.
    UPDATE public.profiles SET display_name = 'User2'
    WHERE id = '22222222-2222-4222-8222-222222222222';
    GET DIAGNOSTICS rows = ROW_COUNT;
    IF rows <> 1 THEN RAISE EXCEPTION 'FAIL: own profile update blocked'; END IF;
END $$;

DO $$
DECLARE failed boolean := false;
BEGIN
    BEGIN
        UPDATE public.profiles SET is_admin = true
        WHERE id = '22222222-2222-4222-8222-222222222222';
    EXCEPTION WHEN others THEN
        IF SQLSTATE NOT IN ('42501', 'P0001') THEN RAISE; END IF;
        failed := true;
    END;
    IF NOT failed THEN RAISE EXCEPTION 'FAIL: non-admin escalated is_admin'; END IF;
END $$;

DO $$
DECLARE failed boolean := false;
BEGIN
    BEGIN
        INSERT INTO public.animes (slug) VALUES ('user-inserted');
    EXCEPTION WHEN others THEN
        IF SQLSTATE NOT IN ('42501', 'P0001') THEN RAISE; END IF;
        failed := true;
    END;
    IF NOT failed THEN RAISE EXCEPTION 'FAIL: non-admin wrote catalog'; END IF;
END $$;

DO $$
DECLARE failed boolean := false;
BEGIN
    BEGIN
        INSERT INTO public.scraper_queue (url, title, status) VALUES ('https://anoboy7.com/x', 'x', 'pending');
    EXCEPTION WHEN others THEN
        IF SQLSTATE NOT IN ('42501', 'P0001') THEN RAISE; END IF;
        failed := true;
    END;
    IF NOT failed THEN RAISE EXCEPTION 'FAIL: non-admin wrote queue'; END IF;
END $$;

DO $$
DECLARE failed boolean := false; rows int;
BEGIN
    UPDATE public.profiles SET display_name = 'pwned'
    WHERE id = '11111111-1111-4111-8111-111111111111';
    GET DIAGNOSTICS rows = ROW_COUNT;
    IF rows <> 0 THEN RAISE EXCEPTION 'FAIL: non-admin updated another profile'; END IF;
END $$;

RESET ROLE;

-- ── Anonymous ───────────────────────────────────────────────────────
SET ROLE anon;
SELECT set_config('request.jwt.claim.sub', '', false);
SELECT set_config('request.jwt.claim.role', 'anon', false);

DO $$
DECLARE n int;
BEGIN
    SELECT count(*) INTO n FROM public.animes;
    IF n <> 1 THEN RAISE EXCEPTION 'FAIL: anon cannot read catalog'; END IF;
    SELECT count(*) INTO n FROM public.site_settings;
    IF n <> 2 THEN RAISE EXCEPTION 'FAIL: anon settings rows=%', n; END IF;
END $$;

DO $$
DECLARE n int; rows int;
BEGIN
    SELECT count(*) INTO n FROM public.profiles;
    IF n <> 0 THEN RAISE EXCEPTION 'FAIL: anon read profiles'; END IF;
    UPDATE public.scraper_queue SET status = 'forged';
    GET DIAGNOSTICS rows = ROW_COUNT;
    IF rows <> 0 THEN RAISE EXCEPTION 'FAIL: anon updated queue'; END IF;
    DELETE FROM public.scraper_queue;
    GET DIAGNOSTICS rows = ROW_COUNT;
    IF rows <> 0 THEN RAISE EXCEPTION 'FAIL: anon deleted queue'; END IF;
END $$;

RESET ROLE;

-- ── Admin user ──────────────────────────────────────────────────────
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);
SELECT set_config('request.jwt.claim.role', 'authenticated', false);

DO $$
DECLARE n int; rows int;
BEGIN
    SELECT count(*) INTO n FROM public.profiles;
    IF n <> 2 THEN RAISE EXCEPTION 'FAIL: admin sees % profiles', n; END IF;
    SELECT count(*) INTO n FROM public.site_settings;
    IF n <> 3 THEN RAISE EXCEPTION 'FAIL: admin settings rows=%', n; END IF;

    INSERT INTO public.animes (slug) VALUES ('admin-inserted');
    INSERT INTO public.scraper_queue (url, title, status) VALUES ('https://anoboy7.com/y', 'y', 'pending');

    UPDATE public.scraper_queue SET status = 'processing'
    WHERE title = 'Fixture';
    GET DIAGNOSTICS rows = ROW_COUNT;
    IF rows <> 1 THEN RAISE EXCEPTION 'FAIL: admin could not update queue'; END IF;

    -- Admin may demote their own account; service-role bootstrap may re-grant.
    UPDATE public.profiles SET is_admin = false
    WHERE id = '11111111-1111-4111-8111-111111111111';
    GET DIAGNOSTICS rows = ROW_COUNT;
    IF rows <> 1 THEN RAISE EXCEPTION 'FAIL: admin self-demotion blocked'; END IF;
END $$;

RESET ROLE;

-- ── Service role ────────────────────────────────────────────────────
SET ROLE service_role;
SELECT set_config('request.jwt.claim.role', 'service_role', false);

DO $$
BEGIN
    INSERT INTO public.animes (slug) VALUES ('service-inserted');
    UPDATE public.profiles SET is_admin = true
    WHERE id IN ('11111111-1111-4111-8111-111111111111',
                 '22222222-2222-4222-8222-222222222222');
END $$;

RESET ROLE;

DO $$
DECLARE n int;
BEGIN
    SELECT count(*) INTO n FROM public.profiles WHERE is_admin;
    IF n <> 2 THEN RAISE EXCEPTION 'FAIL: service role could not grant admin'; END IF;
    SELECT count(*) INTO n FROM public.animes;
    IF n <> 3 THEN RAISE EXCEPTION 'FAIL: expected 3 animes, got %', n; END IF;
END $$;

\echo 'ALL SQL SECURITY TESTS PASSED'
