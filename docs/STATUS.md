# Status

Updated 28 December 2026. Current phase: 0, baseline. Work continues on the owner's first PC, without Android Studio.

## Phase 0

| Task | State |
|---|---|
| 0.1 Untouched first commit | Done. All 39 files match the originals by SHA-256 |
| 0.2 Build plan, status, screen map | Done. All 63 screen codes have a phase |
| 0.3 Install Flutter, Java and the Android command-line tools | In progress. Flutter 3.50.4 and Temurin 17 go in the `develop` folder of the user profile. The owner must accept the Android licences |
| 0.4 Android folder and app ID `ph.budgetmates.app` | Not started. Needs 0.3 |
| 0.5 Packages and lockfiles | Server half done: Prisma removed, ESLint 10, package-lock.json. App half not started |
| 0.6 Format, strict checks, real-theme tests | Not started |
| 0.7 CI file | Not started. The owner pushes, so CI is proven only after a push |
| 0.8 Run on the owner's phone | Not started |

The Flutter app has still never been built, analyzed or tested.

## Setting up another device

1. Install Git, Node 24 or later, Flutter 3.50.4, and either Android Studio or Java 17 with the Android command-line tools. The owner accepts the Android licences. `flutter doctor` must show no Android problems.
2. Clone with `git clone -c core.autocrlf=false <repository URL>`, so line endings stay as committed.
3. Start from `main`, on a new branch for each task.
4. Set the Git name and email for this repository. A clone does not carry them.
5. Run `npm ci --ignore-scripts`, then `npm audit`, `npm test`, and `npm test`, `npm run lint` and `npm run typecheck` with `-w @budgetmates/api`. Expect 0 warnings, 14 engine tests and 1 API test passing.
6. Read BUILD-PLAN.md, including the decisions at the end, then start 0.4.

## GitHub

- Repository: https://github.com/c0dezer000/Budgetmates-v1
- `main` once held only AI Workspace files. Pull request 3 joined that history (last commit ff28bb3) and keeps only Budgetmates files. The old files stay in history.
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
