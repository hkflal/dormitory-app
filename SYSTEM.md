# Dormitory Management System — Legacy and v2 handoff

## Authoritative scope

- Legacy source: `/Users/kazaf/Documents/港舍系統-update`, GitHub `hkflal/dormitory-app`, branch `codex/updated-version`.
- v2 source: `/Users/kazaf/Documents/港舍系統-update-v2`, branch `codex/v2-data-structure`.
- The legacy checkout is a read-only reference baseline for v2 work. Local access-list changes are tracked here only when explicitly requested; they are not a production release.

## Current legacy checkpoint — 2026-10-23

- `git fetch origin --prune` completed successfully.
- Local `HEAD`, local `main`, and `origin/main` all resolve to `fb386563d0302ac0f8f924db09096ff7ba569cf4`.
- Local untracked `AGENTS.md` and `config.md` were preserved.
- `account@hkflal.com` is included in the legacy `adminEmails` allowlist in `contexts/AuthContext.js`.
- The login repair was committed as `942de4a` and pushed to `origin/codex/updated-version`.
- Firebase Hosting was deployed with `firebase deploy --only hosting --project dormitory-management-6c1a5`; Functions, Firestore rules, and Storage rules were not deployed.
- The deployed bundle now contains `account@hkflal.com` and `auth/unauthorized-account`. A clean-browser production smoke test reached `/` and showed the account with admin navigation links.
- `node scripts/qa-login-flow.cjs`, `npm run build`, and `git diff --check` passed. No Firestore/Storage write, Auth-user creation, migration, or seed was performed.

## Authentication boundary

Legacy uses a frontend email allowlist in `contexts/AuthContext.js`; the local login repair also rejects authenticated but unauthorised accounts and maps Firebase errors to visible messages. This change does not create a Firebase Auth user, change a password, or change Firestore/Storage data. v2 uses Supabase `profiles.role` and is a separate authorization system; this legacy allowlist change does not make the email a v2 admin.

## Safety and release rules

- Never write, seed, migrate, or delete production Firebase data during local development.
- Do not merge or push to `main` without a passed test plan and explicit release approval.
- Treat `config.md`, service-account files, and credentials as local-only. Do not commit secrets.
- Read the dated QA report and `docs/qa/index.html` before treating this checkpoint as released.
