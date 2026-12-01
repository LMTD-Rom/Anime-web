-- Run after supabase_migration.sql in the Supabase SQL Editor.
-- This migration is idempotent and preserves existing admin assignments.

ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS is_admin boolean NOT NULL DEFAULT false;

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

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "profiles_owner" ON public.profiles;
DROP POLICY IF EXISTS "profiles_select_own" ON public.profiles;
DROP POLICY IF EXISTS "profiles_select_admin" ON public.profiles;
DROP POLICY IF EXISTS "profiles_insert_own" ON public.profiles;
DROP POLICY IF EXISTS "profiles_insert_admin" ON public.profiles;
DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
DROP POLICY IF EXISTS "profiles_update_admin" ON public.profiles;
DROP POLICY IF EXISTS "profiles_delete_own" ON public.profiles;
DROP POLICY IF EXISTS "profiles_delete_admin" ON public.profiles;
DROP POLICY IF EXISTS "profiles_select_guard" ON public.profiles;
DROP POLICY IF EXISTS "profiles_insert_guard" ON public.profiles;
DROP POLICY IF EXISTS "profiles_update_guard" ON public.profiles;
DROP POLICY IF EXISTS "profiles_delete_guard" ON public.profiles;

CREATE POLICY "profiles_select_own" ON public.profiles
    AS PERMISSIVE FOR SELECT TO authenticated USING (auth.uid() = id);
CREATE POLICY "profiles_select_admin" ON public.profiles
    AS PERMISSIVE FOR SELECT TO authenticated USING (public.is_admin());
CREATE POLICY "profiles_select_guard" ON public.profiles
    AS RESTRICTIVE FOR SELECT TO public
    USING (auth.uid() = id OR public.is_admin());

CREATE POLICY "profiles_insert_own" ON public.profiles
    AS PERMISSIVE FOR INSERT TO authenticated
    WITH CHECK (auth.uid() = id AND NOT is_admin);
CREATE POLICY "profiles_insert_admin" ON public.profiles
    AS PERMISSIVE FOR INSERT TO authenticated
    WITH CHECK (public.is_admin());
CREATE POLICY "profiles_insert_guard" ON public.profiles
    AS RESTRICTIVE FOR INSERT TO public
    WITH CHECK ((auth.uid() = id OR public.is_admin()) AND (NOT is_admin OR public.is_admin()));

CREATE POLICY "profiles_update_own" ON public.profiles
    AS PERMISSIVE FOR UPDATE TO authenticated
    USING (auth.uid() = id) WITH CHECK (auth.uid() = id);
CREATE POLICY "profiles_update_admin" ON public.profiles
    AS PERMISSIVE FOR UPDATE TO authenticated
    USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY "profiles_update_guard" ON public.profiles
    AS RESTRICTIVE FOR UPDATE TO public
    USING (auth.uid() = id OR public.is_admin())
    WITH CHECK (auth.uid() = id OR public.is_admin());

CREATE POLICY "profiles_delete_own" ON public.profiles
    AS PERMISSIVE FOR DELETE TO authenticated USING (auth.uid() = id);
CREATE POLICY "profiles_delete_admin" ON public.profiles
    AS PERMISSIVE FOR DELETE TO authenticated USING (public.is_admin());
CREATE POLICY "profiles_delete_guard" ON public.profiles
    AS RESTRICTIVE FOR DELETE TO public
    USING (auth.uid() = id OR public.is_admin());

DO $$
DECLARE
    table_name text;
BEGIN
    FOREACH table_name IN ARRAY ARRAY['animes', 'episodes', 'video_sources'] LOOP
        IF to_regclass(format('public.%I', table_name)) IS NOT NULL THEN
            EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', table_name);

            EXECUTE format('DROP POLICY IF EXISTS security_public_read ON public.%I', table_name);
            EXECUTE format('DROP POLICY IF EXISTS security_admin_insert ON public.%I', table_name);
            EXECUTE format('DROP POLICY IF EXISTS security_admin_update ON public.%I', table_name);
            EXECUTE format('DROP POLICY IF EXISTS security_admin_delete ON public.%I', table_name);
            EXECUTE format('DROP POLICY IF EXISTS security_insert_guard ON public.%I', table_name);
            EXECUTE format('DROP POLICY IF EXISTS security_update_guard ON public.%I', table_name);
            EXECUTE format('DROP POLICY IF EXISTS security_delete_guard ON public.%I', table_name);

            EXECUTE format('CREATE POLICY security_public_read ON public.%I AS PERMISSIVE FOR SELECT TO public USING (true)', table_name);
            EXECUTE format('CREATE POLICY security_admin_insert ON public.%I AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (public.is_admin())', table_name);
            EXECUTE format('CREATE POLICY security_insert_guard ON public.%I AS RESTRICTIVE FOR INSERT TO public WITH CHECK (public.is_admin())', table_name);
            EXECUTE format('CREATE POLICY security_admin_update ON public.%I AS PERMISSIVE FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin())', table_name);
            EXECUTE format('CREATE POLICY security_update_guard ON public.%I AS RESTRICTIVE FOR UPDATE TO public USING (public.is_admin()) WITH CHECK (public.is_admin())', table_name);
            EXECUTE format('CREATE POLICY security_admin_delete ON public.%I AS PERMISSIVE FOR DELETE TO authenticated USING (public.is_admin())', table_name);
            EXECUTE format('CREATE POLICY security_delete_guard ON public.%I AS RESTRICTIVE FOR DELETE TO public USING (public.is_admin())', table_name);
        END IF;
    END LOOP;
END;
$$;

DO $$
BEGIN
    IF to_regclass('public.site_settings') IS NOT NULL THEN
        ALTER TABLE public.site_settings ENABLE ROW LEVEL SECURITY;
        DROP POLICY IF EXISTS security_settings_public_read ON public.site_settings;
        DROP POLICY IF EXISTS security_settings_admin_read ON public.site_settings;
        DROP POLICY IF EXISTS security_settings_admin_insert ON public.site_settings;
        DROP POLICY IF EXISTS security_settings_admin_update ON public.site_settings;
        DROP POLICY IF EXISTS security_settings_admin_delete ON public.site_settings;
        DROP POLICY IF EXISTS security_settings_read_guard ON public.site_settings;
        DROP POLICY IF EXISTS security_settings_insert_guard ON public.site_settings;
        DROP POLICY IF EXISTS security_settings_update_guard ON public.site_settings;
        DROP POLICY IF EXISTS security_settings_delete_guard ON public.site_settings;

        CREATE POLICY security_settings_public_read ON public.site_settings
            AS PERMISSIVE FOR SELECT TO public
            USING (key IN ('maintenance_mode', 'system_notification'));
        CREATE POLICY security_settings_read_guard ON public.site_settings
            AS RESTRICTIVE FOR SELECT TO public
            USING (key IN ('maintenance_mode', 'system_notification') OR public.is_admin());
        CREATE POLICY security_settings_admin_read ON public.site_settings
            AS PERMISSIVE FOR SELECT TO authenticated USING (public.is_admin());
        CREATE POLICY security_settings_admin_insert ON public.site_settings
            AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (public.is_admin());
        CREATE POLICY security_settings_insert_guard ON public.site_settings
            AS RESTRICTIVE FOR INSERT TO public WITH CHECK (public.is_admin());
        CREATE POLICY security_settings_admin_update ON public.site_settings
            AS PERMISSIVE FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
        CREATE POLICY security_settings_update_guard ON public.site_settings
            AS RESTRICTIVE FOR UPDATE TO public USING (public.is_admin()) WITH CHECK (public.is_admin());
        CREATE POLICY security_settings_admin_delete ON public.site_settings
            AS PERMISSIVE FOR DELETE TO authenticated USING (public.is_admin());
        CREATE POLICY security_settings_delete_guard ON public.site_settings
            AS RESTRICTIVE FOR DELETE TO public USING (public.is_admin());
    END IF;
END;
$$;

DO $$
BEGIN
    IF to_regclass('public.scraper_queue') IS NOT NULL THEN
        ALTER TABLE public.scraper_queue ENABLE ROW LEVEL SECURITY;
        DROP POLICY IF EXISTS security_queue_admin_read ON public.scraper_queue;
        DROP POLICY IF EXISTS security_queue_read_guard ON public.scraper_queue;
        DROP POLICY IF EXISTS security_queue_admin_insert ON public.scraper_queue;
        DROP POLICY IF EXISTS security_queue_insert_guard ON public.scraper_queue;
        DROP POLICY IF EXISTS security_queue_admin_update ON public.scraper_queue;
        DROP POLICY IF EXISTS security_queue_update_guard ON public.scraper_queue;
        DROP POLICY IF EXISTS security_queue_admin_delete ON public.scraper_queue;
        DROP POLICY IF EXISTS security_queue_delete_guard ON public.scraper_queue;

        CREATE POLICY security_queue_admin_read ON public.scraper_queue
            AS PERMISSIVE FOR SELECT TO authenticated USING (public.is_admin());
        CREATE POLICY security_queue_read_guard ON public.scraper_queue
            AS RESTRICTIVE FOR SELECT TO public USING (public.is_admin());
        CREATE POLICY security_queue_admin_insert ON public.scraper_queue
            AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (public.is_admin());
        CREATE POLICY security_queue_insert_guard ON public.scraper_queue
            AS RESTRICTIVE FOR INSERT TO public WITH CHECK (public.is_admin());
        CREATE POLICY security_queue_admin_update ON public.scraper_queue
            AS PERMISSIVE FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
        CREATE POLICY security_queue_update_guard ON public.scraper_queue
            AS RESTRICTIVE FOR UPDATE TO public USING (public.is_admin()) WITH CHECK (public.is_admin());
        CREATE POLICY security_queue_admin_delete ON public.scraper_queue
            AS PERMISSIVE FOR DELETE TO authenticated USING (public.is_admin());
        CREATE POLICY security_queue_delete_guard ON public.scraper_queue
            AS RESTRICTIVE FOR DELETE TO public USING (public.is_admin());
    END IF;
END;
$$;
