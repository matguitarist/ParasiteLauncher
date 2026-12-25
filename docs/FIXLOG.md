# Fix log

## 2026-12-24 The build could install an app with a broken signature

Symptom: `./build.sh` said "installed … (signed: …)", but the app's signature didn't verify.
Cause: the script took the first certificate listed, which can be listed and still not sign, and hid codesign's failure with `|| true`.
Fix: `build.sh` tries each certificate on a small file and uses the first that signs, stops when compiling, signing or verifying fails, and replaces the installed app only after that.
Rule: Never hide a signing failure. Verify the finished app before it replaces the one that works.

## 2026-12-17 Settings showed no discs and no profiles
- Cause: `.modelContainer` was on the main window only, and Settings is its own scene, so `@Query` found nothing there.
- Fix: the Settings scene gets the container too.
- Rule: a scene that uses `@Query` needs its own `.modelContainer`. Look at the Settings snapshots with seed data.
