# Status

Updated 28 December 2026. Current phase: 0, baseline. Work is moving to the owner's other device.

## Phase 0

| Task | State |
|---|---|
| 0.1 Untouched first commit | Done. All 39 files match the originals by SHA-256 |
| 0.2 Build plan, status, screen map | Done. All 63 screen codes have a phase |
| 0.3 Install Flutter and Android Studio | Not done. Do it on the new device |
| 0.4 Android folder and app ID `ph.budgetmates.app` | Not started. Needs 0.3 |
| 0.5 Packages and lockfiles | Server half done: Prisma removed, ESLint 10, package-lock.json. App half not started |
| 0.6 Format, strict checks, real-theme tests | Not started |
| 0.7 CI file | Not started. The owner pushes, so CI is proven only after a push |
| 0.8 Run on the owner's phone | Not started |

The Flutter app has still never been built, analyzed or tested.

## Continue on a new device

1. Install Git, Node 24 or later, Flutter (3.50.4 was the current stable version) and Android Studio. The owner accepts the Android licences. `flutter doctor` must show no Android problems.
2. Clone with `git clone -c core.autocrlf=false <repository URL>`, so line endings stay as committed.
3. Switch to `phase0/join-history`. It contains all work so far.
4. Set the Git name and email for this repository. A clone does not carry them.
5. Run `npm ci --ignore-scripts`, then `npm audit`, `npm test`, and `npm test`, `npm run lint` and `npm run typecheck` with `-w @budgetmates/api`. Expect 0 warnings, 14 engine tests and 1 API test passing.
6. Read BUILD-PLAN.md, including the decisions at the end, then start 0.4.

## GitHub

- Repository: https://github.com/c0dezer000/Budgetmates-v1
- Its old `main` held only AI Workspace files. `phase0/join-history` joins that history (last commit ff28bb3) and keeps only Budgetmates files. The old files stay in history.
- The rule on `main` requires a pull request and four checks named check, gitleaks, gate/card-and-class and gate/reviews. The workflows behind them belonged to AI Workspace and are gone, so those checks cannot pass. The owner can bypass the rule when merging.
- In task 0.7, add the new CI, then ask the owner to change the required checks to match it. Until then every pull request into `main` stays blocked without a bypass.

## Notes for the next tasks

- Change the due-on-payday rule in Phase 1 with a test first. The current app test expects such bills to be excluded.
- White cards on Activity, Planner and Goals come at the start of Phase 2.
- For the encrypted database, sqlcipher_flutter_libs is obsolete. The sqlite3 3.x package can bundle SQLite3MultipleCiphers. Check the current drift encryption page first.
- An independent calculation reproduced every answer in BUILD-PLAN.md that must always be right. It was a throwaway script, so Phase 1 still needs the shared JSON cases.

## Open problems

The 11 known problems in BUILD-PLAN.md were all confirmed. Fixed so far: Git, the server lockfile and the npm audit warnings.

Not tested: database/rehearsal.sql, which needs PostgreSQL (Release 2).

## Decisions

See the end of BUILD-PLAN.md. The owner pushes to GitHub by hand.

The owner wants the project completed without unnecessary stops. The lead engineer proposed one Codex review at the end of Phase 0 instead of one per task. The owner has not confirmed this.
