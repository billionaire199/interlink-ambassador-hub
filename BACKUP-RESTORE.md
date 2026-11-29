# Backup and recovery runbook
Keep backups outside this public GitHub repository, encrypted and access-controlled. Never commit database dumps, database passwords, connection URLs, recovery links or service-role keys. A public publishable key is not a backup credential.
## Before migrations and periodically
Use the official Supabase CLI backup/restore procedure: https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore and https://supabase.com/docs/guides/platform/backups. Free projects should maintain their own logical exports; do not assume downloadable managed backups or point-in-time recovery.
1. Record project reference, migration version, date and Auth settings (redirect URLs, hooks, email confirmation, rate limits). Store settings securely; never record secret values in GitHub.
2. On a trusted local machine install Supabase CLI and Docker if required. Obtain the session pooler connection string from the project Connect dialog. Supply it locally as a protected environment variable DB_URL, never paste it in chat or commit it. Use an encrypted directory outside the repository.
3. In that directory run the official roles, schema and data dump commands (see docs for current exclusions):
   supabase db dump --db-url "$DB_URL" -f roles.sql --role-only
   supabase db dump --db-url "$DB_URL" -f schema.sql
   supabase db dump --db-url "$DB_URL" -f data.sql --use-copy --data-only -x "storage.buckets_vectors" -x "storage.vector_indexes"
4. Check exit status, nonempty output and checksums; encrypt and keep separate copies. Dumps contain private data and potentially auth records. Confirm coverage of Auth, Storage if later used, and settings; backup storage objects separately if applicable. Define retention, deletion handling and access ownership before launch.
5. Restore ONLY into a separate disposable test project using current official instructions, not the live database. Confirm roles, schema, users, data, RLS, indexes, hooks, sequences and sign-in on isolated dummy accounts. Record restore date, errors and verified recovery point. Do not expose restored personal data to the public.
6. Set a recurring backup schedule (suggest weekly and before each migration) and assign an owner. No backup has been performed or scheduled by this repository update.
## Incident
Close Auth registration; enable maintenance if appropriate; preserve logs and investigate. If credentials leak, rotate affected secrets via provider settings. Restore to a separate environment; validate before any production cutover. Keep the old project intact until recovery is approved.

## V1.0 retention proposal
The operator proposes 90 days for routine technical logs under their control. This is not an automatic cleanup job and does not set provider retention. Inventory GitHub, Supabase Auth/database/hosting logs and Cloudflare signals; document available settings, actual retention, owner, deletion verification and exceptions. Separately approve periods for encrypted backups, security/audit records, support correspondence and account data. Do not purge records or backups just to meet the proposed target without an approved schedule and verified restore capability. After account deletion, prevent restoration of deleted accounts into a live environment without reconciling deletion requests. Keep incident evidence when needed under an approved exception.
