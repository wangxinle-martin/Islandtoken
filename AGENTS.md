# Repository Guidelines

## Project Structure & Module Organization

This is a SwiftPM macOS 14+ application. Run commands from `IsLandToken/`. Reusable models, quota parsing, and version logic belong in `Sources/IslandCore/`; application code is split across `Sources/IsLandToken/{App,Services,Stores,Views,Window,CodexBarPopup}/`. Provider SVGs live in `Sources/IsLandToken/Resources/`, while app icons are in `Assets/AppIcon/`.

Tests are grouped under `Tests/IslandCoreTests/` and the `StoreRegression`, `LocalizationRegression`, `PopupRegression`, and `UpdateInstallerRegression` directories. Supporting documentation and automation live in `docs/` and `script/`. Treat `Vendor/` as pinned upstream code: change it only during an intentional dependency sync. Do not commit generated `.build/` or `dist/` content.

## Build, Test, and Development Commands

- `./script/build_and_run.sh` builds, assembles, ad-hoc signs, and launches the app. Launch modes use debug builds for faster iteration.
- `./script/build_and_run.sh --build-only` creates a release-configuration `dist/IsLandToken.app` without launching it.
- `./script/build_and_run.sh --verify` launches the bundle and checks main-loop responsiveness.
- `./script/test.sh` checks localization keys and bilingual release notes, runs XCTest when Xcode is available, otherwise the portable core runner, followed by store, localization, popup, and updater regressions.
- `./script/package_release.sh` validates the built app and creates a versioned DMG plus SHA-256 sidecar. Rebuild with `--build-only` for the current `VERSION` and `BUILD_NUMBER` first; debug bundles are rejected.

Swift 6+ Command Line Tools are sufficient; full Xcode enables the XCTest path.

## Coding Style & Naming Conventions

Follow the existing Swift style: two-space indentation, opening braces on the declaration line, `UpperCamelCase` for types/files, and `lowerCamelCase` for properties and functions. Keep SwiftUI presentation in `Views`, AppKit window behavior in `Window`, and reusable non-UI logic in `IslandCore`. No SwiftLint or SwiftFormat configuration is checked in; use nearby code as the standard and run `git diff --check` before review.

## Testing Guidelines

Name XCTest methods `test...` and place focused parser/model tests in `UsageParserTests.swift`. Add executable regression coverage beside the affected subsystem for store, localization, popup, or installer bugs. There is no fixed coverage threshold. Run `./script/test.sh` for every change; use `--verify` for lifecycle or UI work.

## Commit & Pull Request Guidelines

Recent history uses scoped Conventional Commits, for example `fix(islandtoken): handle cancelled update`. Keep commits limited to IsLandToken paths. Pull requests should describe behavior and risk, list verification commands, link relevant issues, and include screenshots for visible UI changes.

For releases, update `VERSION`, `BUILD_NUMBER` (restart at 1 for a new version), `docs/release-notes.md`, and the `Sources/IsLandToken/Resources/current-release-notes-{zh,en}.md` About-page resources; tags must be `islandtoken-v$(cat VERSION)`. Updater-visible releases are published to `wangxinle-martin/Islandtoken` as described in `docs/releases.md`; the monorepo workflow `../.github/workflows/islandtoken-release.yml` does not publish there. Never commit credentials, tokens, raw provider responses, or local `.codex/config.toml`.
