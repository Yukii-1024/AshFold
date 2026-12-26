# Ashfold (灰折)

Read, annotate, and organize research papers.

Ashfold is a local-first, offline-capable research paper reader and annotation tool built for Android tablets (with stylus input) and Linux desktops.

## Project Status

Current stage: **Phase 1 — Core Reader Prototype**.

### Implemented

- **PDF Reader (`pdfrx` / PDFium)**: continuous vertical scrolling, fit-width layout, pinch/button zoom, page jump, native PDF outline tree, internal link navigation with back-history stack, and normalized reading position persistence across window/screen resizes.
- **Multi-Tab & Split View**: open multiple papers, switch tabs, enter two-paper side-by-side split view (long-press on Android / right-click on Linux) with a draggable divider, and share a bounded page-image memory cache.
- **Stylus & Touch Separation**: finger pan/pinch gestures coexist with active stylus tools and hardware eraser tails (`invertedStylus`), including synchronous palm rejection without vendor-specific SDKs.
- **Annotations**: freehand ink, word-snapping smart highlighter (`重点` / `疑问`) with multi-column isolation and hyphenated line-wrap handling, free highlighter, eraser, text comments, type filtering, and 80-step undo/redo.
- **Translation Pen**: word/phrase selection with surrounding sentence context sent to a user-configured OpenAI-compatible `/chat/completions` endpoint; no permanent mark is written.
- **Local Managed Library**: local PDF import (streaming SAF on Android, `file_selector` on Linux), SHA-256 deduplication, original PDF preservation, and SQLite (`Drift`) transaction persistence.

### Planned (Not Yet Implemented)

See [`AGENTS.md`](AGENTS.md) for the full roadmap:

- Phase 2: Full library navigation shell, metadata extraction/editing, URL/DOI import, hierarchical research fields, tags, SQLite FTS5 full-text search, and recycle bin.
- Phase 3–4: Display/crop modes, custom annotation presets, weekly reading planner, personal statistics, and vocabulary summaries.
- Phase 5: Optional self-hosted Go synchronization server with Ed25519 authentication and explicit conflict resolution.

## Repository Layout

```text
AshFold/
├── AGENTS.md                # Product specification and phased roadmap
├── RULES.md                 # Mandatory engineering and UI/UX constraints
├── CONTRIBUTING.md          # Contribution workflow and module dependency rules
├── LICENSE                  # MIT License
├── .github/workflows/ci.yml # Automated format, analyze, test, and build checks
├── lib/                     # Flutter app (Android tablet & Linux desktop)
│   ├── main.dart            # Entrypoint and third-party license registration
│   ├── app/                 # App bootstrap, theme, and multi-tab/split workspace
│   ├── common/              # Shared bilingual localization helpers
│   ├── storage/             # Drift/SQLite database schema and queries
│   └── features/
│       ├── library/         # PDF import, platform file picker, recent papers view
│       ├── reader/          # PDF pane, text geometry map, side panels, toolbars
│       ├── annotation/      # Pointer arena routing, mark models, ink painter, tools
│       └── translation/     # Credential storage, OpenAI client, popup & settings UI
├── test/                    # Unit and widget tests + ASCII PDF fixture generator
├── tool/                    # CLI script for generating local sample PDFs
├── android/                 # Android Gradle project & native streaming SAF picker
└── linux/                   # Linux GTK runner
```

## Getting Started

### Prerequisites

- Flutter SDK (stable channel, Dart 3.14+ / Flutter 3.50+)
- **Linux desktop build**: `clang`, `cmake`, `ninja-build`, `pkg-config`, `libgtk-3-dev`, `libsecret-1-dev` (plus `/usr/bin/secret-tool` at runtime for keyring credential storage)
- **Android build**: JDK 17 and Android SDK / NDK configured for Flutter

### Run & Verify

```bash
flutter pub get

# Format, static analysis, and automated tests
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test

# Generate sample test PDFs into build/fixtures/
dart run tool/generate_fixtures.dart

# Build release artifacts
flutter build linux --release
flutter build apk --release
```

## Data & Privacy

- Imported PDFs are copied into the local managed library directory; external source files are never modified or deleted.
- Annotations and reading positions are stored separately in local SQLite using PDF page-point and normalized coordinates.
- No telemetry, analytics, or account registration exists. API keys are stored locally via Android Keystore (`flutter_secure_storage`) or the system keyring (`secret-tool` on Linux), and only the selected word/phrase plus its enclosing sentence are sent when using the Translation Pen.

## License

Ashfold is licensed under the [MIT License](LICENSE). Prebuilt PDFium binaries used via `pdfrx` are governed by their respective licenses in [`assets/pdfium-notices.txt`](assets/pdfium-notices.txt) and exposed in-app under **Settings → Licenses**.
