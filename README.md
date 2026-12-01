# Our Family Home

Private family community web app for 50–150 relatives across multiple branches — family tree, events, prayer requests, history, and a transparent **Mission Fund** with treasurer verification, expense approvals and an audit trail.

📖 **Read [`PLAN.md`](./PLAN.md)** for the implementation plan, Supabase schema outline, security/RLS requirements and phased roadmap.

## Current state

The Next.js app in [`app/`](./app) is deployed at [https://my-family-hws2.vercel.app](https://my-family-hws2.vercel.app). It is still in active development. The database is Supabase project `sfkekgvgzxxdeetonriz`. New SQL lives in [`supabase/migrations/`](./supabase/migrations) and is applied to that project by hand after a deploy (`supabase db push` or the SQL editor).

[`mission-fund-prototype/`](./mission-fund-prototype) is the earlier mobile-first dashboard prototype. Its sample data is illustrative and must never be seeded into the real database.

## Service-role key

`SUPABASE_SERVICE_ROLE_KEY` is server-only. It bypasses row level security, so it must never be prefixed `NEXT_PUBLIC_` or imported from a Client Component. The app uses it for:

- **Phone login lookup.** Sign-in maps a registered mobile number (`profiles.phone_normalized`) to `auth.users.email` — a real address or an `OFH-…@phone.invalid` shadow — and then calls `signInWithPassword`. That address stays on the server.
- **View as.** An admin preview asks GoTrue for a magic-link session for that member and seals the tokens in an httpOnly cookie encrypted with this key. The admin's own session stays in place. The preview is read-only.
- **Creating accounts.** Adding a member or importing a roster calls the Auth admin API. Those server actions check that the caller is an admin before they use the key.

## Run the prototype

```bash
cd mission-fund-prototype
npm install
npm run dev        # http://localhost:5173 — open in a mobile viewport
npm run build      # type-check + production bundle
```

## Run the app

```bash
cd app
npm install
npm run dev        # http://localhost:3000
npm run lint && npm run typecheck && npm test && npm run build
```

Put URL and keys in `app/.env.local`. Never commit `.env*` files, the service-role key, or `supabase/seed_roster.sql` (that filename is gitignored because a local copy can hold real names and phone numbers).
