# Login flow regression test plan

## Scope

Diagnose and repair the legacy Firebase email/password login flow for the
explicitly authorised account `account@hkflal.com` without writing Firebase
production data.

## Observed production reproduction

- Hosted page: `https://dormitory-management-6c1a5.web.app/login/`
- Correct credentials were submitted through the browser UI.
- The page stayed on `/login/`, returned to the enabled `登入` button, and
  showed no visible error.
- The deployed `_app` bundle contains the old admin allowlist and does not
  contain `account@hkflal.com`.

## Ranked hypotheses

1. The deployed bundle does not recognise the account as an admin. A
   successful Firebase sign-in can therefore be followed by a silent return to
   `/login/`.
2. `pages/login.js` calls `getDefaultPage()` immediately after `await login()`;
   `currentUser` is still the previous React state at that point, so the
   first redirect can be computed as `/login`.
3. A valid Firebase account may be missing, disabled, or configured in another
   Firebase project. This must produce a visible authentication error, not a
   silent loop.

## Acceptance criteria

1. A successful authorised login does not calculate a redirect from stale
   `currentUser` state.
2. An authenticated but unrecognised email receives a visible access-denied
   message and is signed out; it does not silently return to the login form.
3. Modern Firebase `auth/invalid-credential` failures are displayed as an
   authentication error.
4. `account@hkflal.com` remains an exact-match admin email in the local source.
5. The local browser flow using the supplied account reaches the admin landing
   page, or shows an explicit Firebase error if the account itself is not
   valid. No successful test writes Firestore or Storage data.
6. Existing admin/editor role classifications and the production data remain
   unchanged.

## Checks

- `node scripts/qa-login-flow.cjs` before the fix (expected red) and after the
  fix (must pass).
- `npm run build`.
- `git diff --check`.
- Browser reproduction on the current hosted build (already observed red).
- Browser login on the local fixed build against Firebase Auth, followed by
  sign-out where the UI permits it.

## Out of scope

- Creating, changing, or deleting Firebase Auth users.
- Firestore or Storage writes.
- Pushing, deploying, or changing Firebase Hosting production.
