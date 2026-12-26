# Contributing to Ashfold

Before proposing changes, read:

- [`AGENTS.md`](AGENTS.md) — product scope, target platforms, and phased roadmap.
- [`RULES.md`](RULES.md) — mandatory engineering, modularity, privacy, and UI constraints.

## Module Boundaries (`lib/`)

Dependencies flow strictly downward:

1. `main.dart` → `app/`
2. `app/` (application shell, theme, multi-tab & split-view session) → `features/`, `storage/`, `common/`
3. `features/` (`reader/`, `annotation/`, `library/`, `translation/`) → `storage/`, `common/` (never import `app/`)
4. `storage/` → value models only
5. `common/` → framework primitives only (do not dump unrelated helpers here)

## Verification Before Submitting

Run from the repository root:

```bash
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test
flutter build linux --release
flutter build apk --release
```

- Never commit API keys, keystores, build outputs, or copyrighted PDF papers.
- Use `test/fixtures/papers.dart` for self-contained PDF test fixtures.
- Clearly mark Android stylus interactions that have not yet been verified on physical tablet hardware.
