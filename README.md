# InterLink Ambassador Hub — Phase 2
Independent prototype, not official. Official logo pending permission.
1. Create a Supabase project at https://supabase.com/dashboard.
2. Run schema.sql once in SQL Editor. Keep email confirmation enabled and configure authentication redirect URLs for your hosting domain.
3. Set project URL and public publishable (or anon) key in config.js. NEVER use service_role or secret key.
4. Serve this directory over HTTP (e.g. python -m http.server 8000) or deploy to static hosting. Register, confirm email, sign in.
5. In Supabase Authentication find your verified user UUID and run the commented admin insert in schema.sql with that UUID. Sign out and in again.
6. Test with two separate users: private progress and submissions, ordinary user cannot publish or add admins, administrator can publish and read submissions. Verify email confirmation and redirect behavior before launch. Configure rate limits and production email delivery; add privacy notice and deletion process before inviting users.
The offline demo is retained separately. Supabase project URL and publishable key are configured. Live connectivity is unverified; official assets are pending. No integration or browser tests have been run. JavaScript uses a pinned CDN dependency; review and bundle dependencies for production. Leaderboard, multilingual support, Telegram and password reset UI remain future work.

## Academy upgrade
The planned seven-day academy requires expanding the progress lesson constraint from 0–3 to 0–6 before deployment. Existing progress must be preserved.
