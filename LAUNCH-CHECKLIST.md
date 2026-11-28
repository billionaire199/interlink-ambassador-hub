# Phase 10 — prelaunch verification
Status: private testing. Passing diagnostics do not establish production security.
1. Run phase10-check.sql in SQL Editor; investigate any CHECK. No data is changed.
2. Use three accounts: administrator A and normal accounts B/C, with unique passwords. Use dummy submissions only.
3. Confirm email verification, redirect, logout, and recovery settings. Configure SMTP, rate limits and CAPTCHA before opening registration; verify delivery with independent email addresses. Enable MFA for owner accounts on GitHub/Supabase.
4. B completes a lesson; C must not see or modify B's progress. B submits a task; C must not see B's text or review. A reviews B's submission; B sees feedback.
5. B must not publish tasks/announcements, change Telegram settings, add admins, call admin metrics or approve submissions. Test database API permissions as well as UI. No production credentials in logs.
6. Check opted-out profiles are excluded from leaderboard; opt in then out. Use dummy invitation links; count one acceptance per user, no self-referrals. Counts are not verified new signups. Progress is self-reported and must not be used as official qualification.
7. A publishes and removes a dummy announcement, exports aggregate CSV and page CSV; ensure no private submission body or member email. Verify on mobile.
8. Review all RLS policies and Supabase Security Advisor, including RPC authorization. Resolve issues; review CDN dependencies and auth/session behavior. Take a backup/export before changes and confirm recovery process.
9. Publish a truthful privacy notice with an operator contact and account/data deletion procedure; define retention and moderation procedures. Do not invite real users until these exist.
10. Obtain written branding permission before using official assets; make independent status prominent. All official applications and KYC must use official channels. No guaranteed rewards or selection.
Launch only after all checks pass; document date, tester, evidence and unresolved issues. The repository has no automated browser or integration test evidence yet.
