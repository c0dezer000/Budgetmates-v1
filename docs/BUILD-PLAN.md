# Budgetmates build plan

This is the owner's approved prompt, saved word for word on 28 December 2026. Decisions made after it are listed at the end and win where they differ.

---

You are the lead engineer for Budgetmates, a Philippine money-planning app. Take this project from Codex's early version to production quality. You build. Codex reviews. I approve. I am the owner: explain things to me in short, plain words, and end every reply with my next steps.

READ FIRST
CLAUDE.md, README.md, Budgetmates-Context.md (the full brief), GOAL.md, docs/cards, all source, and design/ (Budgetmates.html and Budgetmates-Screens.png).
If they disagree, follow this order: this prompt, Budgetmates-Context.md, CLAUDE.md, then the rest. GOAL.md still says violet; the approved colour is teal. Skip section 10 of the brief (AI Workspace): we are not using that tool now.

THE DESIGN IS APPROVED
Match design/Budgetmates-Screens.png: balloon landscape card, overlapping B logo, teal and mint, white cards, four coloured quick actions, five tabs (Home, Activity, Planner, Goals, Assistant). Do not restyle it. New screens must look like the same product. Light mode is the reference; dark mode must also work. The Flutter lists on Activity, Planner and Goals still need the white cards the design shows. Compare real app screenshots with the design before you call a screen done.

KNOWN PROBLEMS (confirm each one yourself)
1. No Git, no android/ios folders, no lockfiles, no CI. The Flutter app has never been proven to build.
2. The purchase check stops at payday, so it misses later gaps.
3. Only one payday and one-time bills. No repeating income, bills or installments, and no partial payments.
4. Reversing flips a flag. The brief needs a linked reversing entry, with both kept in history.
5. Bill payments link by list position. They need permanent IDs.
6. The whole plan is one JSON value in secure storage, with no backup, export or recovery from damaged data.
7. Opening cash cannot be corrected.
8. Money rules exist in budget.dart, ledger.mjs and Budgetmates.html.
9. The API returns one hardcoded demo answer. No login, database or permissions.
10. Widget tests use a plain theme, not the real app theme.
11. npm audit shows high-severity warnings through Prisma 6.19. flutter_secure_storage is pinned to an old major version. Check current versions and their upgrade notes; do not guess.

ARCHITECTURE
- Release 1 is the personal app, working fully offline on the phone. No account and no server.
- Put all money rules in one pure Dart package with no Flutter imports. Screens only show results and collect input.
- Whole centavos only, never decimals. Manila calendar dates only. Bills count before pay on the same day.
- Store records in an encrypted local database with versioned migrations. Keep only the key in secure storage. Migrate the current v1 plan safely.
- Keep the expected answers in shared JSON test cases, so the later server must give the same results.
- Release 2 adds accounts, backup, sync and couple sharing through NestJS and PostgreSQL, with permissions enforced on the server. Do not build it early.

ANSWERS THAT MUST ALWAYS BE RIGHT (sample data in section 5 of the brief)
- Jan 2, 2027: 2,800 pesos available until Jan 15. Lowest cash 3,800 on Jan 12.
- Spend 350: 2,450. Undo: 2,800, with both entries in history. A double tap saves once.
- A 4,000 purchase on Jan 2: cash is -200 and 1,200 below the buffer on Jan 12, then 700 below on Jan 26. Earliest safe date: Feb 2.
- Laptop, 45,000 cash or 12 payments of 4,200, plus 500 a month to run: earliest safe date is Jan 26 on installments, Aug 2 in cash.
- Checking a purchase never changes a record. Missing data is named, never shown as zero. A buffer gap is never called a cash deficit.
- A new install is always empty. Sample data lives only in tests.

PHASES (finish one before starting the next)
0. Baseline: Git with Codex's files as the untouched first commit, tools installed, Android folder, lockfiles, formatting, checks, CI, and the app running on my Android phone.
1. Money core: the Dart package, permanent IDs, reversing entries, repeating income and bills, a dated forecast beyond payday, encrypted database, migration.
2. Daily use: complete setup, Home with cash by date and a full explanation, Activity with search and correction, Planner with calendar and partial payments, bill reminders, app lock, and encrypted backup, restore and delete.
3. Buying decisions: Cash now, Save first and Installments side by side, running costs, goals that reserve money, and turning a plan into a real purchase exactly once.
4. Release 1: accessibility, 320/390/430 widths, large text, dark mode, speed, damaged-data recovery, privacy policy, store listing, signed build, closed testing.
5. Release 2: accounts, sync, shared spaces, partner privacy.
6. PayLater imports with review, budgets, reports, fuller Assistant.
7. iOS. This needs a Mac or a cloud Mac.
Give every screen code in the brief a phase, so nothing is lost.

HOW WE WORK
- Use one branch per small task. Write the test first for every money rule.
- A task is done only when formatting, analysis, tests and an Android build pass, and you show me real output and screenshots. Say plainly what you did not or could not test. Never weaken or skip a check to make it pass.
- At the end of each task, stop and ask me to run the Codex review. Check each finding yourself, fix the real ones, and tell me which you rejected and why. Only one of you edits files at a time.
- Keep docs/STATUS.md current: what works, what is next, open problems and decisions, so a new session can continue.
- Ask me before you install programs, create or publish a repository, add a paid service, delete data, change the design, or merge to main.
- Never put real financial data, passwords or keys in code, tests, logs or prompts. The app never moves money and never asks for bank or shopping passwords.

START NOW
Change nothing yet. Reply with:
1. What works, what is partial and what is missing, with file names as proof.
2. Anything in this prompt you disagree with, and why.
3. What this PC still needs, with the official download for each.
4. Phase 0 as small tasks, each with a clear check.
5. Only the questions you cannot answer yourself, at most 4, each with your suggested answer.
Then wait for my approval. After I approve, first save this prompt as docs/BUILD-PLAN.md and update CLAUDE.md to point to it.

---

## Decisions after the prompt (28 December 2026)

Approved by the owner:

1. The untouched baseline commit came before this file.
2. A bill due on payday counts before that day's pay, so it lowers the amount available until payday. The old app, test and design text excluded it.
3. The permanent Android app ID is `ph.budgetmates.app`.
4. Prisma leaves package.json until Release 2. The draft schema stays.
5. Go straight to flutter_secure_storage 11, with reset-on-error turned off, because a reset could erase the database key.
6. Use test data only until backup and restore work in Phase 2.
7. Safe dates say that they assume future pay arrives on time.
8. Flutter and Android Studio may be installed.

Changed by the owner:

9. The owner already has a GitHub repository and pushes to it by hand. Do not create a repository, add a remote or push.
10. Replace the AI Workspace files on the GitHub `main` branch with Budgetmates and keep the old history. No force push.
11. Use VS Code with the Android command-line tools and Java, without Android Studio. This replaces the Android Studio part of decision 8.
12. The v3 handoff (28 December 2026) is a feature list, not a new order of work. This plan still wins where they differ. Release 1 stays offline, with no account or server, and the money rules stay in the Dart package on the phone. Every new v3 item has a phase in SCREEN-MAP.md.
13. Phase 2 adds receipt photos that stay on the phone:
    - Take a photo or pick one from the gallery, retake it, add several, attach them to an entry, view and delete them.
    - The app sets no limit on the number of photos. When the phone's storage is full, it says so and keeps the entry.
    - Photos are encrypted, never uploaded, left out of Android's system backup and included in the app's own encrypted backup.
    - A photo never creates or changes an entry. Deleting a photo keeps the entry.
    - If camera permission is refused, the gallery and manual entry still work.
    - Reading text from photos, matching duplicates and batch import stay in Phase 6.
14. From payday until pay is recorded, "Safe to spend" looks ahead to the next payday and does not count pay that has not arrived. Bills due on that next payday count before its pay. Without a later payday, the app names the missing date.
15. Setup asks for regular pay, with twice a month on 15 and 30 chosen first and an amount for each payday.
16. The app icon is the approved logo on white.
