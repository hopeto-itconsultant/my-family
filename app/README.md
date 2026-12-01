# Our Family Home — Next.js app

Next.js 16 (App Router) + TypeScript + Tailwind v4 + Supabase (Auth, Postgres with RLS).

Production: https://my-family-hws2.vercel.app — still in active development. Database: Supabase project `sfkekgvgzxxdeetonriz`. Apply `../supabase/migrations/` yourself after deploy; this repo does not push them.

Run: `npm install && npm run dev` → http://localhost:3000

Without env vars the app shows a guided **/setup** screen instead of crashing. `/setup` is public. It only lists the setup steps and does not contain member data or keys.

Env (copy `.env.example` → `.env.local`, git-ignored):

- `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY` (browser-safe)
- `SUPABASE_SERVICE_ROLE_KEY` — server-only. Never prefix it `NEXT_PUBLIC_`. It bypasses RLS. Server code uses it to look up the auth email for a registered mobile number during phone sign-in, and to open a read-only admin "view as" preview (magic-link session, sealed in an httpOnly cookie). The same key creates auth users when an admin adds a member or imports a roster, and only after that action has checked the admin role.

Supabase setup: apply `../supabase/migrations/` in order (`supabase db push` or the SQL editor) and disable public sign-up. The first account becomes Admin via a database trigger. Members sign in with the mobile number an admin registered.

Checks: `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`.
