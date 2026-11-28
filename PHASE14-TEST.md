# Phase 14 — Advanced learning (testing)
Run phase14.sql after previous migrations. No existing progress is reset. No official recruitment, certification, or MVP assessment is added.
- Daily challenge: admin publishes one per UTC date. Test ordinary user cannot publish; can submit only on that date (database policy), cannot submit twice. Existing Admin reviews apply. Past submitted challenges remain visible in Tasks; future/unsubmitted daily challenges are excluded from the ordinary task list. Scheduled challenges are not secret.
- Levels: Beginner 0–2, Explorer 3–4, Contributor 5–6, Community Leader 7 completed days. Practice milestone only, not a leadership evaluation.
- Academy: 3 questions per day, 21 total; all must be correct for new UI completion. Existing records preserved; direct progress writes remain self-reported and answers are client-side.
- Portfolio and readiness: test member A creates entries/checklist; B cannot read, modify or delete A's records, including through direct API. No identity information required. Account deletion cascades to both tables. Portfolio interface shows recent 100 and supports add/remove.
- Monthly reports: choose month, test against portfolio activity dates and UTC submission times. Approval and Academy completion are current snapshots. Download CSV. RPC uses caller RLS and explicit own-user filter.
- Notifications: recent announcement, task review, mentor reply, today's challenge and future events feed, refreshed manually. No push, unread tracking or scheduled notifications.
- Resources: curated official portal and internal practice guides; no external content copied. Verify current official requirements independently.
- Run role isolation and UI tests before launch. Privacy/terms remain draft; contact/retention/branding approval and production auth safeguards are still required.
