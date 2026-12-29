# Status

Updated 28 December 2026. Current phase: 1, money core. Phase 0 is built, but its pull request is not merged. Work continues on the owner's first PC, without Android Studio.

## Phase 0

| Task | State |
|---|---|
| 0.1 Untouched first commit | Done. All 39 files match the originals by SHA-256 |
| 0.2 Build plan, status, screen map | Done. All 63 screen codes have a phase |
| 0.3 Tools | Done on this PC, without Android Studio: Flutter 3.50.4, Temurin 17, Android platforms 36 and 37, NDK 28.2. The owner accepted the main Android SDK licence only |
| 0.4 Android folder and app ID | Done. Folder added with `ph.budgetmates.app`. The first debug build succeeds. It runs on the phone |
| 0.5 Packages and lockfiles | Done. Prisma removed, ESLint 10, secure storage 11.2, material_ui, both lockfiles |
| 0.6 Format, strict checks, real-theme tests | Done. Analyzer clean and all app tests pass |
| 0.7 CI file | Done. Both jobs, server and app, passed on GitHub in pull request 4. Its steps catch deliberate mistakes locally |
| 0.8 Run on the owner's phone | Main check passed on a POCO X6 Pro, Android 16, dark mode. A new install opens empty, the test plan shows ₱2,800, and the plan survives closing and reopening the app. The owner saw ₱2,450 after a ₱350 expense. The checks skipped here passed later, in 1.5 |

First test run: 7 of 8 failed. Six found a real bug, where Save used the amount from the last drawn frame instead of the one in the box. That is fixed. One used a wide test window that hid the welcome button, so the test now uses a phone size.

## Phase 1

The owner put the v3 handoff first and the Codex review of Phase 0 later. Release 1 stays offline, as decided.

| Task | State |
|---|---|
| 1.1 Money engine | Done in `packages/money` |
| 1.2 Encrypted database and safe move of the v1 plan | Done in `apps/mobile/lib/data`. The database runs on the phone, and its file does not start with readable text. The move itself is tested on the PC only |
| 1.3 Connect the app to the engine and database | Done, version 0.2.0. Every screen uses the engine and the encrypted records. budget.dart is now data/old_plan.dart and only reads old plans. vault.dart is gone. Runs on the phone as part of 0.3.0 |
| 1.4 Repeating pay and bills, part payments and cash correction on screen | Done, version 0.3.0. These new features are tested on the PC, not on a phone |
| 1.5 Repeat the skipped phone checks | Done on 28 December 2026 with version 0.3.0 on the POCO X6 Pro. A new install opened empty. ₱15,000 cash, a ₱1,000 buffer and three bills gave ₱2,800. Undo restored the cash and kept both entries. A ₱4,000 price gave a ₱1,200 buffer gap on Jan 7 and lowest cash of −₱200, and Home still said ₱2,800 after. Light and dark mode both work. The owner entered the ₱350 expense, but ₱2,450 was not seen in a screenshot |
| 1.6 Codex review of Phases 0 and 1 | Reviewed at 45983d0. All six findings were real and are fixed, each with a test that failed first. Codex could not run the Dart and Flutter checks, so it has not confirmed them |
| 1.7 Twice-a-month pay in setup | Done, version 0.4.0. Tested on the PC, not on a phone |
| 2.1 Design fixes | Done, version 0.5.1. The app icon is the logo on white, chosen by the owner. Every tab, sheet and the welcome screen follow the approved picture in light and dark. Drawn on the PC and checked at 320, 390 and 430 with large text. Not checked on a phone |
| 2.2 Cash by date on Home (H01 in part, H02) | Done, version 0.6.0. Home draws cash by date. The breakdown switches between today, until payday and the month, lists every date with what is due and left, and names the first bill that breaks the buffer. Each row opens its bill or pay. Not checked on a phone |
| 2.3 Activity search and correction (T01, T02, T05 in part) | Done, version 0.7.0. Search by name, amount or date, filters by kind and date, entries grouped by day, and a way to correct an entry. Not checked on a phone |
| 2.4 Planner calendar (P01 in part) | Done, version 0.8.0. Planner switches between the list and a month calendar. Each day shows bills, pay and days below the buffer. Tapping a day shows cash before and after, what is due, what was recorded, and a button to add a bill on that date. Not checked on a phone |
| 2.5 Bill reminders and app lock (A03, H07 and X09 in part) | Done, version 0.9.0. Both start off and are under Plan settings. Real notifications and the real fingerprint prompt have not been tried on a phone |
| 2.6 Encrypted backup, restore and full delete | Done, version 0.10.0. Backups are saved and opened through the phone's own file chooser. Tested on the PC with real encrypted files and on one phone in 4.3. No backup has moved between two real phones |
| 2.7 Receipt photos (T02, C01 to C04 and C10 in part) | Done, version 0.11.0. Photos are added, viewed and deleted from an entry in Activity. The real camera and gallery have not been tried on a phone |
| 2.8 Edit a saved bill or pay, and skip one date (T07 in part) | Done, version 0.12.0. Tested on the PC, not on a phone |
| 2.9 Category, note, date and photos while adding an entry (T03) | Done, version 0.13.0. Splitting one entry over several categories waits for the budgets in Phase 6. Tested on the PC, not on a phone |
| 2.10 Accounts, opening balances, transfers and net worth (A05, H03, H04, T04, P05) | Done, version 0.14.0. The main cash account keeps the balance from setup. Tested on the PC, not on a phone |
| 2.11 Income by month, alerts inbox and refunds (A06, H05, H07, T05) | Done, version 0.15.0. Quiet hours are not needed, because reminders come at one chosen time. Disputes and lender credits are in Phase 6. Tested on the PC, not on a phone |
| 2.12 Setup checklist, full settings and history of changes (A04, A07, A08, R05, R06) | Done, version 0.16.0. Category rules wait for budgets in Phase 6, and reserve targets for Phase 3. The history starts when this version is installed. Tested on the PC, not on a phone |
| 2.13 Yearly and quarterly bills, pausing, kept photo drafts (T07, C04, V02, V03, V07, E07, K04) | Done, version 0.17.0. Tested on the PC, not on a phone |
| 3.1 Compare cash, installments and save first, and record a real purchase once (G03, G04, G05, G08, K02) | Done, version 0.18.0. Saving a comparison for later, cheaper alternatives and resale value are not built. Tested on the PC, not on a phone |
| 3.2 Goals that hold money: set aside, take back, plan together, emergency fund, buy with it (G01, G02, G06, G07, X01, X07) | Done, version 0.19.0. Pausing a goal and automatic set-aside on payday are not built. Tested on the PC, not on a phone |
| 3.3 Installment plans: total owed, needs per month, early payoff, late fees, last payment date (P02, P03, P04, P05, P06, X05) | Done, version 0.20.0. Matches the five plans of the brief (₱50,200). Tested on the PC, not on a phone |
| 3.4 Look ahead and what-ifs, ways to recover, saving for big bills, keeping an item as a goal (P07, P08, T08, X06) | Done, version 0.21.0. Tested on the PC, not on a phone |
| 3.5 Good times to buy, proof that all totals agree, and faster opening (K01, K06, Phase 8 stress tests) | Done, version 0.22.0. 300 made-up plans agree on every total. 10,000 entries load in under 0.3 seconds on the PC. Not built in Phase 3: saved comparisons, pausing a goal, resale value. Tested on the PC, not on a phone |
| 4.1 Accessibility and speed: labels, button size and contrast on every tested screen in light and dark at 320, 390 and 430 with large text; ten years of entries (K05) | Done in tests, version 0.23.0. A real screen reader and a real phone are still to do |
| 4.2 Release setup: privacy policy in the app, store text, release steps, tester tasks, signing setup (D05, D07, D11, D12, K08) | Prepared. The release build passes with every check on since Java 21 was installed (4.5). It is unsigned. Key, store account, closed test and store text need the owner |
| 4.3 Phone check of 0.23.0 with a backup and restore | Done on 29 December 2026 on the POCO X6 Pro, dark mode, test data. Updating from 0.3.0 kept the plan at ₱2,800. A backup was saved to Download and is not readable. A ₱100 expense gave ₱2,700, and restoring gave ₱2,800 with a newly encrypted records file. Ways to buy gave the right sums for ₱4,000 cash or 4 payments of ₱1,100. No app errors in the log. Not seen on the phone: Activity after the restore, a backup with photos, a second phone, goals, installment plans, What if?, reminders, app lock, camera and light mode |
| 4.4 Fixes from the phone check | Done, version 0.23.1. Ways to buy and What if? say why pay is needed and have an Add pay button. What was typed stays, and the answer uses the new pay. The due day starts empty and is asked for when there is an installment offer or a monthly cost. Tested on the PC, not on a phone |
| 4.5 Java 21 | Done on 29 December 2026. Temurin 21.0.13.1+2 is in `C:\Users\jedfernandez\develop`, checked against its official checksum. `flutter build appbundle --release` gives a 59.5 MB unsigned bundle with lint on and no internet permission. CI uses Java 21 too, which GitHub has not run yet. The release bundle has never run on a phone. Java 17 is still installed and no longer needed |
| 4.6 Codex review of Phases 2 and 3 | Reviewed at be2ae2b. Nine of ten findings were real and are fixed in version 0.24.0, each with a test. One was rejected, with the reason below. Codex has not reviewed the fixes |

What the engine does: permanent IDs, balanced entries, linked undo, cash correction, repeating pay and bills, part payments, installments, a dated forecast past payday, purchase checks and the earliest safe day. Every answer in BUILD-PLAN.md is in `packages/money/cases` as JSON, so a later server can be held to the same results.

How records are kept:

- `sqlite3` 3.9 with its SQLite3MultipleCiphers build, chosen in pubspec.yaml. The app checks at start that encryption is really there. drift was not needed.
- The random key is in secure storage. A missing key or file is reported. The app never makes a new one over existing records.
- Every save is complete or changes nothing. The database itself refuses edits to saved history.
- To change the tables, add a new step to `_versions` in records.dart. Never edit a released step.
- The v1 plan is checked against its old totals, saved, then read back. The old copy leaves secure storage only on a later start. Its full text stays in the database.
- v1 never stored when an entry was undone, so moved undo entries use the original day.
- v1 has a payday but no pay amount. Until payday still works, and purchase checks past payday name the missing pay amount.

What changed on screen in 1.3:

- Bills due on payday now lower the amount.
- An undo is its own line in Activity. The first entry stays, crossed out.
- Removing a bill keeps its record in the database, but no screen shows removed bills yet.
- On payday itself, Home asks for the next payday when no regular pay was entered.
- Damaged records show the reason and Retry. Nothing is overwritten.

What changed on screen in 1.4:

- Planner has Add pay: weekly, every 2 weeks, twice a month or monthly. Regular pay replaces the payday entered at setup.
- Bills can repeat the same way, with an optional number of payments. Stop repeating ends later dates and keeps history.
- Bills and pay can be recorded in part. The rest stays due under the same date.
- Home asks "Has your pay arrived?" on payday and after, until it is recorded.
- Activity has Correct cash. It adds an entry that can be undone.
- With regular pay entered, the purchase check looks a year ahead and shows the earliest safe day. Without it, the check still stops at payday.

Limits left for Phase 2: a single date cannot be skipped, a saved bill or pay cannot be edited, and pay that never comes stays listed until that pay is stopped.

What the Codex review changed in 1.6:

- Pay counts only once it is recorded. From payday on, or after any part of it arrives, the rest is not counted anywhere. Safe to spend then looks to the next payday.
- Forms change the latest records, not the copy they were opened with. A save that finishes late closes only its own form.
- A file that held a plan but lost its settings is reported as damaged, not shown as a new install.
- The purchase check shows the lowest cash of the whole check, with its date.
- A delete that stops halfway blocks saving and finishes on the next start.
- CI fails on any npm advisory, not only high ones.

Setup asks how the person is paid. Twice a month on 15 and 30 is chosen first, with an amount for each. Empty amounts keep only the next date. Pay moved earlier by a weekend or holiday, and 13th month pay, come in Phase 2.

Rules to know:

- Bills due on payday count before that pay. Overdue bills count today.
- Late or uncertain pay is never counted. It is listed as missed. If pay arrives in part, payday moves on and the rest is not counted.
- Missing cash, buffer or payday gives no amount and names what is missing.
- To change a repeating bill, end it and start a new one. Editing it would break links to its payments.
- A safe day looks up to a year ahead and covers every installment, or 12 months, plus at least a month. It assumes pay arrives on time.

How cash by date works:

- The month runs to the end of the month the next payday is in, and counts reliable pay on its date. Safe to spend never does.
- A payday without an amount cannot show the month. The app asks for the regular pay instead.
- Longer ranges and what-if checks are in Planner, under What if. Dragging along the chart is not built. Accounts, reservations and goal progress on Home come with their own tasks.

How corrections work:

- Correcting an entry adds its undo, dated today, and a new entry with the ID `fix:` plus the old ID. Both are saved together. The database did not change.
- A payment keeps its bill, name and direction, and cannot go above what was due. A cash correction can only be reversed.
- Searching for an amount is off while amounts are hidden.
- Activity shows 100 entries at a time. Filters by account, category and payment method come once those records exist. Receipt photos, notes and transfers are separate Phase 2 tasks. New entries are still dated today.

How the calendar works:

- Past days use recorded entries, from the first entry on. Later days use the forecast, with bills before pay.
- Overdue bills count today. Late pay stays on its own day and is not in the cash until recorded.
- Cash is left blank after the last date it can be known, and the screen says which pay is missing.
- It goes back to the month of the first entry and 24 months ahead. Contributions come in Phase 5 and deliveries in Phase 6.

How reminders and the lock work:

- Packages: flutter_local_notifications 23.2.0 and local_auth 3.0.4. The first needs compileSdk 37 and desugaring. The second needs FlutterFragmentActivity and an AppCompat theme.
- The app hands the phone the next 60 reminders and replaces them after every save, on opening and when the date changes. They are set again after a restart. They are inexact on purpose, so no exact alarm permission is needed.
- Reminders never hold amounts. With app lock on they also leave out bill names. Overdue bills have no reminder.
- The lock uses the phone's own fingerprint, face or screen lock. Budgetmates has no PIN. It locks each time the app goes to the back, and covers open forms without losing what was typed.
- If the phone's screen lock is removed while app lock is on, the app stays locked until one is set again.
- With app lock on, the recent apps view is hidden. Below Android 13 this also blocks screenshots.
- The database is now version 2. An older app version refuses to open it, and changes nothing.
- Still to do: the inbox (H07) with unread, snooze and review.

How backup and restore work:

- A backup is one SQLCipher file (PBKDF2-SHA512, 256,000 rounds) opened by a password of at least 10 characters. It is read back and compared before the phone saves it. A forgotten password cannot be recovered.
- A restore is written to new files first and checked. Only then do they replace the old ones, and an interrupted restore finishes on the next start.
- Restore is also offered on a new install and when the records cannot be opened. Reminders and app lock keep this phone's settings.
- Delete removes the records, photos, keys and temporary files. Backups saved elsewhere stay.
- A backup was restored on a real phone on 29 December 2026 (4.3), which was the condition for using real amounts.

How receipt photos work:

- Photos are in their own encrypted file, records.db.photos, with the same key. Damage there cannot stop the money records from opening.
- They are resized to at most 2,000 pixels a side. The app sets no limit on how many. A full phone is reported and the entry is kept.
- The phone's camera and photo chooser do the work, so the app asks for no camera or storage permission. Copies they leave in the app's cache are deleted after each use and on every start.
- A corrected entry still shows the photos of the entry it replaced. Photos are not shown while amounts are hidden.
- If Android closes the app while the camera is open, the photo is recovered on the next start as an unfinished entry. This uses the camera package's own recovery and still needs a real phone to prove it.
- With app lock on, coming back from the camera, gallery or file chooser asks to unlock again.

How editing bills and pay works:

- "Only this date" changes the amount or day of one date, or skips it. A date can move between the date before it and the one after it. Skipped dates are listed in Planner for a month and can be brought back.
- "This and later dates" stops the old schedule and starts a new one, so earlier dates and payments keep their links. When the dates stay the same, later dates that were moved, skipped or given their own amount keep that. When they change, those single changes are dropped.
- Once a payment is recorded for a date or a later one, that date can only change by itself. It cannot go below what was paid, and it cannot be skipped.
- Two dates that share a short month's last day cannot be split into separate series.
- The database is now version 3. Earlier plans and backups upgrade when opened.
- One older test depended on the calendar date and failed on 29 December. It is fixed. The app tests also pass as if on 2 and 31 January, 28 February and 30 April 2027.

Still to do in Phase 2: the private Android pilot on the owner's phone (D04) and the Codex review. Everything else is built.

- A pause skips dates for up to a year. Dates with a recorded payment stay due.
- Photos of an entry that was closed without saving now wait on Home as "Unfinished entry". Before 0.17.0 they were deleted. Typed text is not kept, only photos.

The database is now version 8. Refunds, accounts, alert choices and the history of changes travel in backups. Version 0.16.0 adds one row, "Finish your plan", and a bell to Home. The brief asks for both, but the approved picture does not show them.

## Design differences that remain

- Field names sit on the field border, not above it as in the picture.
- The background behind a sheet is dimmed but not blurred.
- With large text, amounts go under the name so both stay readable.
- Icons are Flutter's built-in set, so small shapes differ from the picture.

## Setting up another device

1. Install Git, Node 24 or later, Flutter 3.50.4, and either Android Studio or Java 21 with the Android command-line tools. The owner accepts the Android licences. `flutter doctor` must show no Android problems.
2. Clone with `git clone -c core.autocrlf=false <repository URL>`, so line endings stay as committed.
3. Start from `main`, on a new branch for each task.
4. Set the Git name and email for this repository. A clone does not carry them.
5. Run `npm ci --ignore-scripts`, then `npm audit`, `npm test`, and `npm test`, `npm run lint` and `npm run typecheck` with `-w @budgetmates/api`. Expect 0 warnings, 14 engine tests and 1 API test passing.
6. Read BUILD-PLAN.md, including the decisions at the end, then continue from the table above.

## GitHub

- Repository: https://github.com/c0dezer000/Budgetmates-v1
- `main` once held only AI Workspace files. Pull request 3 joined that history (last commit ff28bb3) and keeps only Budgetmates files. The old files stay in history.
- Pull request 5 merged Phases 0 and 1 into `main` on December 28, 2026.
- The rule on `main` requires a pull request and the checks server and app. The owner approved replacing the four old AI Workspace checks.

What the Codex review changed in 4.6:

- Undoing an installment purchase undoes all of it: the down payment, the debt, its coming payments and its running cost. Payments recorded for it must be undone first. The amount owed on it can no longer be corrected alone.
- Undoing a late fee also takes it off its payment. The link is in the entry ID (`fee:<due date ID>:<id>`). Fees saved before 0.24.0 have no link, so undoing one leaves the payment as it was.
- Save first no longer counts a payday whose pay was partly recorded.
- Without any pay to come, checks past payday say "next payday" is missing. Pay that ends on a known date still counts as known.
- Installments and the monthly cost each ask for their own due day.
- A plan saved before 0.4.0 is marked when it is first opened, so losing its settings later never looks like a new install. If the settings were already lost before that first opening, the two cannot be told apart.
- The app empties its whole cache folder at start, after adding photos and on delete, whatever type a photo copy has.
- Long field labels move above the field when they do not fit. Every screen test now checks for cut-off labels with the phone's font, runs at 320 x 640 too, and fails on a missed tap.
- Two restores cannot run at once.
- CI also makes the unsigned release build and checks its final manifest. That build must not use `--no-pub` after a debug build.

Rejected: "undo changes the cash shown for past days". An undo means the entry never happened, so past days leave it out, the same as a correction. History keeps both lines. Money that really came back is a refund, which counts on its own day. Planner now says that past days leave out reversed entries. A test holds this rule.

A running cost that was split with "This and later dates" has a new ID, so undoing its purchase does not stop the later part.

## Notes for the next tasks

- Dart packages now live in `C:\Users\jedfernandez\develop\pub-cache` (set `PUB_CACHE` to it). The usual folder under AppData is only visible inside the Claude app, which is why Codex could not run the Dart and Flutter tests before.
- The phone blocks installs over USB, so the owner installs the app file from the Download folder. The integration test has not run on the phone for the same reason.
- Home and the breakdown name a real cash shortfall "Cash short", apart from "Buffer gap". The purchase check keeps the approved "Buffer gap" with the lowest cash below it, and says "Cash short" when there is no buffer.
- A damaged plan now shows Retry and is never overwritten. Since 0.10.0 a backup can be restored from that screen.
- Release builds are unsigned until a real signing key exists. They are never signed with the debug key. The key stays outside the repository.
- The first phone test used ₱14,000 cash and a ₱0 buffer. The 0.3.0 test used the ₱15,000 and ₱1,000 of the plan.
- The old app was uninstalled before 0.3.0 was installed, so its test plan was lost and the move from the first version could not be tried on the phone.
- An independent calculation reproduced every answer in BUILD-PLAN.md that must always be right. The same answers are now shared JSON cases in `packages/money/cases`.

## Open problems

In the Claude app on this PC, Java fails with "Unable to establish loopback connection" unless JAVA_TOOL_OPTIONS sets `-Djdk.net.unixdomain.tmpdir` to a short folder. Builds started here need it.

The 11 known problems in BUILD-PLAN.md were all confirmed. Fixed so far: 10 (tests now use the real theme), 11 (npm audit and secure storage), and the Git, Android folder and lockfile parts of 1. There is no ios folder until Phase 7.

Not tested: database/rehearsal.sql, which needs PostgreSQL (Release 2).

## Decisions

See the end of BUILD-PLAN.md. The owner pushes to GitHub by hand. The latest decision keeps Release 1 offline and adds receipt photos to Phase 2.

The owner wants the project completed without unnecessary stops. The lead engineer proposed one Codex review at the end of Phase 0 instead of one per task. The owner has not confirmed this.

How buying, goals and installments work:

- Buying records the whole cost as spent once. What is paid later is owed to its own debt account, and each installment only pays that down. A repeated save changes nothing.
- A goal's money is in its own account (`saved:goal-` plus the goal ID). It is out of the spending limit and still in the net worth. It moves only through the goal. Buying for a goal frees its money first and closes the goal.
- The order of goals is saved (`goals.place`, database version 9). Planning them together saves nothing else.
- Paying a plan off early is one entry (`payoff:` plus the debt). While it counts, later dates have nothing left to pay. Undoing it brings them back. Paying less than owed is not income, and paying more is a fee.
- A plan whose dates do not add up to what is owed is pointed out, and no last payment date is claimed.
- What-ifs never change the plan. Installments stay the same when bills are higher. Only the next pay is late.
- The app has no internet permission. A test fails if that changes in our own manifest or code. Check the merged release manifest before every release.

Gates that need the owner:

- Phases 2 and 3 are built and reviewed, but not merged into main. Only part of them was checked on the phone (4.3).
- Phase 4 needs a signing key, a Play Console account and a closed test.
- Phase 5 (accounts and couple sharing) must not start before Release 1, by the approved plan. It also needs a choice of server and a budget.
