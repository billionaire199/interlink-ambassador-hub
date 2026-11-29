# InterLink Ambassador Hub — V1.0 release candidate

Independent ambassador-led education and community platform. Not operated by InterLink, not an official recruitment service or certification provider. The operator reports that branding permission has been received; the scope and evidence must be retained privately and confirmed before public release. No official status or financial rewards are implied.

Live site: https://billionaire199.github.io/interlink-ambassador-hub/

Public support: shaiksameer807388@gmail.com

## Release status

Phases 1–20 implemented. V1.0 is a release candidate; actual enrollment is controlled by Supabase launch controls and the ten-item launch checklist. Keep public registration closed until all gates are satisfied. The site retains noindex. The GitHub deployment and mocked browser tests do not prove live Auth, permissions or recovery.

The proposed retention target is 90 days for routine technical logs under operator control, pending confirmation of actual retention/deletion settings. No automatic log purge, provider retention change, or backup schedule is installed by this update.

## Existing project

Do not reinitialize or rerun historical migrations against the existing project indiscriminately. Use phase20-check.sql for the configuration snapshot and PHASE20-TEST.md for live test requirements. See V1-LAUNCH.md and BACKUP-RESTORE.md before enabling enrollment. Never commit database dumps or privileged keys.

## New deployments

Review migration files in their documented order and test in a disposable project before deploying. Configure only the public publishable key in config.js. Configure Auth redirects, email confirmation, CAPTCHA, rate limits and the Before User Created hook. Provision an administrator securely using the existing schema instructions. Check every launch gate independently.

## Local tests

Install dependencies according to package.json and run npm test, npm run performance and npm run test:browser. Browser tests use mocked services, not the production database. Serve via HTTP rather than opening the HTML file directly.