# Legacy admin account access test plan

## Scope

Add `account@hkflal.com` to the legacy Firebase application's explicit admin email allowlist.

## Acceptance criteria

1. The email is present exactly once in `contexts/AuthContext.js` under `adminEmails`.
2. `getUserRole()` returns `admin` for an authenticated user whose Firebase email is exactly `account@hkflal.com`.
3. Existing admin and editor email classifications remain unchanged.
4. No Firebase production data is created, updated, or deleted.
5. The legacy project builds successfully after the change.

## Verification

- Static source assertion for the allowlist and role branch.
- `npm run build`.
- `git diff --check`.
- Browser login is NOT_RUN because no password was supplied and this change does not authorize a Firebase production login.
