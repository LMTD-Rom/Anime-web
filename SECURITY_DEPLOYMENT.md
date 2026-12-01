# Sukinime Security Deployment Notes

## Frontend environment

Set `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` in Netlify. The second value must be the Supabase anon/publishable key; never use a service-role key in any `NEXT_PUBLIC_*` variable. Server-only scraper credentials belong only in the scraper host's private environment.

## Supabase migration

1. Review the live table names and existing policies in Supabase.
2. Run `frontend/security_migration.sql` in the Supabase SQL Editor. It hardens the profile, catalog, settings, and scraper queue policies when those tables exist.
3. Bootstrap the first admin using the SQL Editor as a trusted database operator, replacing the email:

```sql
UPDATE public.profiles AS p
SET is_admin = true
FROM auth.users AS u
WHERE p.id = u.id
  AND lower(u.email) = lower('owner@example.com');
```

4. Verify the admin can open `/sukinime_dev` and ordinary accounts cannot. Verify ordinary accounts can only edit their own display name/avatar and cannot read other profiles or write catalog/settings/queue rows.

The trigger permits role changes by Supabase trusted database operators and the service-role API only. Do not expose service-role credentials to browser code.

## Security headers and CSP

After deploying this revision, `X-Frame-Options: DENY` and the enforced `frame-ancestors 'none'` block other sites from framing the app. They do not block third-party frames inside the player. The broader CSP is `Content-Security-Policy-Report-Only` because the retained Adsterra script loads dynamic script hosts. It does not prevent XSS or restrict script execution. No reporting endpoint is configured: inspect browser-console violations and test login, ads, images, and embeds before designing and enforcing a stricter CSP.

Adsterra remains a trusted third-party script with access to the page. Retaining it leaves a third-party supply-chain risk; the report-only policy does not sandbox it. HTTP embeds remain accepted for compatibility, but browsers may block them as mixed content on HTTPS pages.

## Key hygiene

If any service-role key was ever used in a frontend build or shared outside trusted server-side systems, rotate it in Supabase and update only server-side deployment secrets. The repository does not contain local secret values in the security changes. Checking a build made with placeholder keys does not prove that past production builds never exposed a key. Verify the real Netlify environment and deployment artifacts separately.

## Scraper network boundary

Only HTTPS URLs on the exact Anoboy and Samehadaku host allowlist are accepted. Private/non-public DNS answers, userinfo, non-default ports, untrusted redirects, and redirects between the two scraper origins are rejected. DNS validation is performed before the HTTP client opens its connection; it is not transport-level IP pinning. Keep the scraper on a network that blocks egress to private, loopback, link-local and cloud metadata endpoints, since a compromised allowlisted host/DNS could otherwise exploit a DNS check/connect race. Do not broaden the allowlist to arbitrary user hosts.

## Verification commands

From `frontend`, run `node --experimental-strip-types test-security.mjs`, `npx tsc --noEmit`, `npm audit`, and `npm run build` with the public Supabase environment configured. From `scraper`, run `py -3 -m unittest test_security.py`.

For RLS regression testing, use a **disposable empty PostgreSQL database only**, connected as `postgres`. The following fixtures create roles/tables and delete fixture data. Never run them on Supabase production:

```text
psql -v ON_ERROR_STOP=1 -d disposable_test -f frontend/tests/security_rls_setup.sql
psql -v ON_ERROR_STOP=1 -d disposable_test -f frontend/security_migration.sql
psql -v ON_ERROR_STOP=1 -d disposable_test -f frontend/security_migration.sql
psql -v ON_ERROR_STOP=1 -d disposable_test -f frontend/tests/security_rls.sql
```

The fixture mocks `auth.uid()`/`auth.role()` and installs permissive legacy policies to verify restrictive guards. It does not replace testing on Supabase staging. Run both production migrations in order for a fresh install: `frontend/supabase_migration.sql`, then `frontend/security_migration.sql`. Apply the security migration to an existing database before relying on the new admin route.
