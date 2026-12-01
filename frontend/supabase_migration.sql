-- Run this in Supabase SQL Editor (Dashboard > SQL Editor > New Query)
-- Script ini aman dijalankan berulang kali (idempotent)

-- ═══════════════════════════════════════════════
-- TABLE: user_watchlist
-- ═══════════════════════════════════════════════
CREATE TABLE IF NOT EXISTS user_watchlist (
    id            uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id       uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    slug          text NOT NULL,
    title         text NOT NULL,
    cover_url     text,
    genres        text[] DEFAULT '{}',
    episode_count integer DEFAULT 0,
    added_at      timestamptz DEFAULT now(),
    UNIQUE (user_id, slug)
);
ALTER TABLE user_watchlist ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "watchlist_owner" ON user_watchlist;
CREATE POLICY "watchlist_owner" ON user_watchlist
    FOR ALL USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);


-- ═══════════════════════════════════════════════
-- TABLE: watch_history
-- ═══════════════════════════════════════════════
CREATE TABLE IF NOT EXISTS watch_history (
    id          uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id     uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    episode_id  uuid NOT NULL,
    anime_slug  text NOT NULL,
    anime_title text NOT NULL,
    cover_url   text,
    episode_no  integer NOT NULL,
    watched_at  timestamptz DEFAULT now(),
    UNIQUE (user_id, episode_id)
);
ALTER TABLE watch_history ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "history_owner" ON watch_history;
CREATE POLICY "history_owner" ON watch_history
    FOR ALL USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);


-- ═══════════════════════════════════════════════
-- TABLE: profiles
-- ═══════════════════════════════════════════════
CREATE TABLE IF NOT EXISTS profiles (
    id           uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    display_name text,
    avatar_url   text,
    is_admin     boolean NOT NULL DEFAULT false,
    updated_at   timestamptz DEFAULT now()
);
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS is_admin boolean NOT NULL DEFAULT false;
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT COALESCE(
        (SELECT is_admin FROM public.profiles WHERE id = auth.uid()),
        false
    );
$$;
REVOKE ALL ON FUNCTION public.is_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated, anon;

CREATE OR REPLACE FUNCTION public.prevent_profile_admin_escalation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF COALESCE(auth.role(), '') = 'service_role'
       OR (auth.role() IS NULL AND session_user IN ('postgres', 'supabase_admin')) THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.is_admin THEN
            RAISE EXCEPTION 'Only a trusted administrator can create an admin profile';
        END IF;
    ELSIF NEW.is_admin IS DISTINCT FROM OLD.is_admin
       AND (auth.uid() IS NULL OR NOT public.is_admin()) THEN
        RAISE EXCEPTION 'Only admins can change is_admin';
    END IF;

    RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS prevent_profile_admin_escalation ON public.profiles;
CREATE TRIGGER prevent_profile_admin_escalation
BEFORE INSERT OR UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.prevent_profile_admin_escalation();

DROP POLICY IF EXISTS "profiles_owner" ON profiles;
DROP POLICY IF EXISTS "profiles_select_own" ON profiles;
DROP POLICY IF EXISTS "profiles_select_admin" ON profiles;
DROP POLICY IF EXISTS "profiles_select_guard" ON profiles;
DROP POLICY IF EXISTS "profiles_insert_own" ON profiles;
DROP POLICY IF EXISTS "profiles_insert_admin" ON profiles;
DROP POLICY IF EXISTS "profiles_insert_guard" ON profiles;
DROP POLICY IF EXISTS "profiles_update_own" ON profiles;
DROP POLICY IF EXISTS "profiles_update_admin" ON profiles;
DROP POLICY IF EXISTS "profiles_update_guard" ON profiles;
DROP POLICY IF EXISTS "profiles_delete_own" ON profiles;
DROP POLICY IF EXISTS "profiles_delete_admin" ON profiles;
DROP POLICY IF EXISTS "profiles_delete_guard" ON profiles;

CREATE POLICY "profiles_select_own" ON profiles
    AS PERMISSIVE FOR SELECT TO authenticated USING (auth.uid() = id);
CREATE POLICY "profiles_select_admin" ON profiles
    AS PERMISSIVE FOR SELECT TO authenticated USING (public.is_admin());
CREATE POLICY "profiles_select_guard" ON profiles
    AS RESTRICTIVE FOR SELECT TO public USING (auth.uid() = id OR public.is_admin());
CREATE POLICY "profiles_insert_own" ON profiles
    AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (auth.uid() = id AND NOT is_admin);
CREATE POLICY "profiles_insert_admin" ON profiles
    AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (public.is_admin());
CREATE POLICY "profiles_insert_guard" ON profiles
    AS RESTRICTIVE FOR INSERT TO public WITH CHECK ((auth.uid() = id OR public.is_admin()) AND (NOT is_admin OR public.is_admin()));
CREATE POLICY "profiles_update_own" ON profiles
    AS PERMISSIVE FOR UPDATE TO authenticated USING (auth.uid() = id) WITH CHECK (auth.uid() = id);
CREATE POLICY "profiles_update_admin" ON profiles
    AS PERMISSIVE FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY "profiles_update_guard" ON profiles
    AS RESTRICTIVE FOR UPDATE TO public USING (auth.uid() = id OR public.is_admin()) WITH CHECK (auth.uid() = id OR public.is_admin());
CREATE POLICY "profiles_delete_own" ON profiles
    AS PERMISSIVE FOR DELETE TO authenticated USING (auth.uid() = id);
CREATE POLICY "profiles_delete_admin" ON profiles
    AS PERMISSIVE FOR DELETE TO authenticated USING (public.is_admin());
CREATE POLICY "profiles_delete_guard" ON profiles
    AS RESTRICTIVE FOR DELETE TO public USING (auth.uid() = id OR public.is_admin());

-- Auto-create profile row saat user baru sign up
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger AS $$
BEGIN
    INSERT INTO public.profiles (id, display_name, avatar_url)
    VALUES (
        new.id,
        new.raw_user_meta_data->>'full_name',
        new.raw_user_meta_data->>'avatar_url'
    )
    ON CONFLICT (id) DO NOTHING;
    RETURN new;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();


-- ═══════════════════════════════════════════════
-- STORAGE: avatars bucket
-- ═══════════════════════════════════════════════
INSERT INTO storage.buckets (id, name, public)
VALUES ('avatars', 'avatars', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "avatar_upload" ON storage.objects;
CREATE POLICY "avatar_upload" ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "avatar_update" ON storage.objects;
CREATE POLICY "avatar_update" ON storage.objects
    FOR UPDATE TO authenticated
    USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "avatar_delete" ON storage.objects;
CREATE POLICY "avatar_delete" ON storage.objects
    FOR DELETE TO authenticated
    USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "avatar_public_read" ON storage.objects;
CREATE POLICY "avatar_public_read" ON storage.objects
    FOR SELECT USING (bucket_id = 'avatars');
