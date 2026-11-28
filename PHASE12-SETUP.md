# Phase 12 — recruitment and community growth (testing only)

## Activation
Run phase12.sql after the previous migrations in Supabase SQL Editor. Refresh the Hub. Recruitment is accessible while signed out; all mentorship, calendar and invitation QR functionality requires an account. No public enrollment until earlier launch gates are complete.

## Test
- Visit ?page=recruit&utm_source=x while signed out in a fresh private window. Decline optional statistics; no hub_growth_record call should occur. Opt in, reload and click the CTA; verify best-effort session deduplication. Register a disposable test account, confirm email, then inspect Growth analytics for the relevant UTC month. Metadata is client supplied, and anonymous counters are spoofable; do not use these indicative ratios as audited or payout metrics. Add provider-side abuse/rate limits before enabling public counting. No per-visitor identity or IP is stored in the growth table.
- Create a test community profile; generate its invitation QR, download it, scan it and verify that it opens the same exact Hub link and preserves the invitation code. QR generation uses pinned qrcode@1.5.4 from esm.sh locally in the browser (no QR API); dependency availability and browser support must be tested.
- Ordinary member B submits a dummy mentor request; C must not read it, reply or close it. Verify one pending request per member. Admin answers B; B sees the response. This is an administrator-managed guidance queue, not a live chat or a mentor matching marketplace.
- Admin schedules a dummy event with local start/end times, checks the calendar on another time zone/device and cancels it. Ordinary members must not publish or cancel events. Meeting links are limited to supported HTTPS providers. No calendar sync, RSVP, or automatic notifications in this release.
- Verify non-admin users cannot call hub_growth_report or hub_mentor_reply. Check anonymous users cannot read the three tables. Review the updated privacy draft and all launch gates, including retention, deletion, branding and operator contact.
