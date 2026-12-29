# Release steps for Android

Rules were checked on December 29, 2026. Check them again in Play Console before sending.

## Before the first release

1. **Java 21.** Installed on the build PC. Set `JAVA_HOME` to it. `flutter build appbundle --release` stops in Android's lint tool with Java 17 (`List.removeLast` is missing). Debug builds are fine. Do not switch the check off.
2. **Signing key.** The owner makes it and keeps it. Keep two copies away from this computer. Never put it in Git, a chat or a test. Create `apps/mobile/android/key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. Git ignores that file. Without it the build is unsigned and cannot be installed.
3. **Developer account.** Google charges a one-time fee. A new personal account must run a closed test with at least 12 people who stay for 14 days in a row before it can publish.
4. **Forms in Play Console.**
   - Privacy policy: needed even though nothing is collected.
   - Data safety: no data collected, no data shared. True while the app has no internet permission.
   - Financial features: required for every app. Read the current list. Budgetmates offers no loans, payments, trading or advice.
   - Content rating, target audience (adults) and ads (none).

## For every release

1. All checks in CI are green, and the Codex review has no open blocker.
2. Raise `version` in `pubspec.yaml` and `appVersion` in `settings.dart`. A test compares them.
3. Run `flutter build appbundle --release` without `--no-pub`.
4. Check the release permissions. There must be no `INTERNET`.
5. Install the signed version **over the previous one** on a real phone. Check that the plan is still there, then try a reminder, app lock, a photo, and a backup with a restore.
6. Go or hold. Hold for a wrong amount, lost data, a crash on start, a failed update or a failed restore.

## After a release

- The app sends nothing, so problems arrive through Play Console (crashes that users agreed to share), reviews and email. Look every day in the first week.
- Start with a small share of users, then widen it.
- A bad release cannot be taken back from phones. Stop the rollout and publish a fixed, higher version. An older version refuses a newer database and changes nothing.
- Never ask a user for their backup, password or screenshots with real amounts.

## Ask people in the Philippines (K08)

During the closed test, ask 5 to 8 testers to do these with made-up amounts, without help:

1. Set up a plan with pay on the 15th and 30th.
2. Say what "Safe to spend" means in their own words.
3. Find out if a phone of ₱12,000 is safe to buy today.
4. Add a PayLater plan with 4 payments left.
5. Fix an expense that was typed wrong.

Write down where they stop, what they misread and what they expected. Do not collect their real amounts.
