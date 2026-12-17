# Fix log

## 2026-12-17 Settings showed no discs and no profiles
- Cause: `.modelContainer` was on the main window only, and Settings is its own scene, so `@Query` found nothing there.
- Fix: the Settings scene gets the container too.
- Rule: a scene that uses `@Query` needs its own `.modelContainer`. Look at the Settings snapshots with seed data.
