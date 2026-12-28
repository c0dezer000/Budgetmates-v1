# Budgetmates • Personal workspace

Open design/Budgetmates.html in a modern browser for an immediate interactive design review. It opens empty. Enter synthetic amounts. Reloading clears the session. No server is needed. The three screenshots show the browser implementation with test entries. The product source is Flutter under apps/mobile. The browser version is a separate reference and should never become a second production financial engine.

## Native development

Use a new checkout. Preserve local changes if merging into an existing Budgetmates-v1. This package includes the earlier API, database drafts, contracts and planning cards. It excludes AI Workspace. The earlier README describes the starting point and is archived under docs.

- Install a compatible current Flutter stable toolchain, Git and the Android SDK. Check platform readiness with `flutter doctor -v`. Windows users can run Prepare-Android.cmd from an extracted copy. It scaffolds an Android runner in a separate folder, copies only a missing android folder and runs dependency resolution, analysis and tests. The helper has not been run here. Inspect generated runner metadata and app IDs before distribution.
- For manual setup, generate Android and iOS runners in a new folder outside the project with `flutter create --no-pub --platforms=android,ios --org local.budgetmates --project-name budgetmates <temporary-folder>`. Merge the missing android and ios platform folders into apps/mobile. Keep lib, assets, tests and pubspec.yaml. iOS builds require macOS and Xcode.
- In apps/mobile run `flutter pub get`, review the resolved dependencies and lockfile, then `dart format lib test integration_test`, `flutter analyze`, `flutter test` and `flutter run -d <device-id>`. Run `flutter test integration_test/payday_test.dart -d <device-id>` separately. The seed package identifier payday_fixture is retained for imports. Replace generated application IDs, default labels, icons and signing settings before store submission.
- Confirm platform configuration for the resolved flutter_secure_storage version, including Keychain entitlements, Android backup behavior, uninstall and reinstall, denied access and device restore. Validate saves, failures, deletion and restart on real devices. Use only test data until this is verified. The native app uses one versioned local snapshot for a small personal plan. It has no account, sync, login or recovery service.
- From the root, run `node --test packages/financial-engine/test.mjs` for the existing reference contracts. These are separate from Flutter checks.

See CLAUDE.md for implementation boundaries and next work. This is development source, not an installable release.
