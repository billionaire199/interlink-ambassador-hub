# V1.0 launch configuration — 30 November 2026

## Operator-provided details
- Public support email: shaiksameer807388@gmail.com (authorized for publication by the operator).
- Proposed routine technical log retention: 90 days.
- Branding permission: operator reports approved. No permission document has been independently reviewed; retain evidence privately, confirm asset/use scope and launch wording. Do not imply official operation or endorsement.

## Before public enrollment
1. Verify the support mailbox receives requests and assign responsibility for responding to privacy, support and account deletion requests. Review the updated privacy and terms pages and obtain appropriate legal review.
2. Record actual log retention settings and deletion verification for each provider and operator-controlled log source. Confirm the proposed 90-day target or revise it transparently. Separately approve backups, audit/security records, account data and support correspondence. No automated purge is deployed by this repository update.
3. Review Supabase Security Advisor and phase20-check.sql; complete the live A/B/admin/leader isolation tests, Auth Before User Created hook, invalid/missing CAPTCHA token tests, SMTP/rate limits, password recovery and account deletion tests, device/accessibility checks and encrypted isolated restore drill.
4. In the signed-in admin Control centre → Launch checklist, record evidence for each of the ten existing items only after completion. For privacy and branding, record non-sensitive evidence summaries; retain actual documents privately. Never put secrets, private communications, personal details or credentials in checklist notes.
5. Confirm System health displays 37/37 expected RLS tables and 10/10 launch attestations. These numbers are configuration/evidence records, not independent security certification.
6. Only after approval, open Launch controls, choose Public registration, turn maintenance off if appropriate, confirm safeguards and save. The existing database trigger rejects public mode unless all ten attestations are true. Keep the Auth hook enabled. Check registration with a disposable account.
7. Keep noindex until separate indexing approval. Review the public landing page, verify contact and access rules, and monitor support requests. If a gate fails, close registration and revoke the affected checklist item. Do not bypass the trigger or disable the Auth hook.

## This commit
Updates contact, privacy/terms draft, V1.0 labels, documentation and mocked browser checks. It does not alter live Supabase settings, checklist rows, Auth configuration, registration mode or search-indexing directives. No migration required. No claim that actual 90-day retention has been enforced.
