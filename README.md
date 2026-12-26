# IsLandToken

> **Local-first AI quota monitor for the MacBook notch.**

![Version](https://img.shields.io/badge/version-v0.6.4-0E7CBA)
![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-555555?logo=apple&logoColor=white)
![Apple Silicon](https://img.shields.io/badge/architecture-Apple%20Silicon-555555?logo=apple&logoColor=white)
![Built with](https://img.shields.io/badge/built%20with-Swift%206-F05138?logo=swift&logoColor=white)
![Swift Package Manager](https://img.shields.io/badge/package%20manager-SwiftPM-F05138?logo=swift&logoColor=white)
![Tests](https://img.shields.io/badge/tests-XCTest%20%2B%20regressions-2EA44F)
![Release automation](https://img.shields.io/badge/release-GitHub%20Actions-2088FF?logo=githubactions&logoColor=white)
![Local first](https://img.shields.io/badge/data%20collection-local--first-30B7A3)
![Privacy](https://img.shields.io/badge/privacy-no%20telemetry-30B7A3)
![Security](https://img.shields.io/badge/credentials-local%20sign--in%20state-30B7A3)
![Providers](https://img.shields.io/badge/providers-120-7B61FF)

[English](README.md) · [中文](README-zh.md)

Check how much AI quota you have left and when it resets, without leaving your editor. IsLandToken displays usage beside the MacBook notch or in the macOS menu bar.

![Claude and Codex quotas beside the notch](docs/images/island-preview.png)

## Core features

- **Monitor multiple providers.** Choose from 120 entries, including Codex, Claude, Antigravity, Gemini, Grok Build (Cursor) and GitHub Copilot. Check session and weekly allowances, reset times and the last successful refresh.
- **Review usage.** Explore daily trends, export up to 30 days of local readings as CSV and review token counts and estimated costs when available.
- **Control refreshes.** Refresh manually, on a schedule, on wake or based on activity. If a request fails, the app keeps the last successful reading and flags stale data.
- **Get alerts.** Choose reminders for expired sign-ins, low quota, exhaustion, recovery and resets.

## What makes the Island different

- **Two independent sides.** Put Claude on the left and Codex on the right, or compare one provider’s five-hour and weekly quotas. Choose numbers, rings, bars, segments, trends or a dual-period view.
- **Early warnings.** For Codex and Claude, pace alerts warn if current usage could exhaust a quota before reset. Optional glass banners slide down from the Island and can be dismissed.
- **Custom animations.** Choose how details open, how the Island signals a refresh and how it responds to system audio.

## Screenshots

The following screenshots use demo data.

### Compare quotas

Click or hover over the Island to compare reset times and recent readings. Pin the panel to keep it open while you work.

![Claude and Codex session and weekly quotas in the expanded Island](docs/images/island-popup-en.png)

### Arrange the Island

Open **Settings → Island** and drag providers from the sidebar to either side of the notch. Drop on the left or right half of a provider to insert before or after it. Choose a display and adjust the top and horizontal offsets to avoid menu bar icons. The Island also works on screens without a notch.

Choose **Show details on click** or **Show details on hover**. With **Pop Out**, the panel animates into view. **Off** opens it immediately. Selecting **Do not show details** disables the popup animation control.

![Island layout with Claude on the left, Codex on the right, display offsets and hover controls](docs/images/island-settings-en.png)

### Choose animations

Scroll down in **Settings → Island**. You can show used or remaining quota and display the next reset as a countdown or a local date and time. Refresh and audio animations each have their own **Off** and **Random** options.

![Quota and reset display options, nine refresh effects and four system audio styles](docs/images/island-animations-en.png)

**Refresh Animation** plays one effect while quotas update. Native Animation flips numbers, spins a highlight around rings and sweeps across bars, segments and trends. Other effects include Meteor, Glow, Sparkle, Radar, Pixels, Waves, Data Rain or Bloom. Glow lights only the sides and bottom edge. Bloom opens three to five pastel flowers at different times, positions and sizes.

**System Audio Animation** requires macOS 14.2 or later and permission to capture system audio. Music, videos, calls and other audible output can trigger it. The animation hides during silence.

| Style | What you see |
| --- | --- |
| Audio Bars | Wide bars show bass, midrange and treble in three groups. |
| Audio Lines | Thin lines spaced one pixel apart respond independently within each band, from bass on the left to treble on the right. |
| Bouncing Notes | Musical notes bounce while audio plays. |
| Audio Polyline | A continuous line connects 30 points, ten per frequency band. |

### Configure a provider

Select Codex in the sidebar to check the data source, choose a connection method and customize the Island. Depending on your account, you may also see a Credits balance, limit reset credits and workspace spending limits.

![Codex quota bars, data sources and cookie modes](docs/images/provider-detail-en.png)

### Set alert thresholds

Enable system notifications and choose when to receive them. Set separate warning and critical levels for session and weekly quotas. You can also enable reminders before Codex reset credits expire.

![Notification timing, reminder types and thresholds for each quota window](docs/images/notifications-en.png)

## Data sources and privacy

IsLandToken uses the configured CodexBar CLI, then the bundled CLI, then an installed CLI. Codex and Claude use direct collection only when no CLI is available. Each provider requires its own configuration. Missing values appear as `—`.

- Settings use the `com.wangxinle.IsLandToken` UserDefaults domain. The app stores `readings.json` and `history.json` in `~/Library/Application Support/IsLandToken/`.
- Cached readings may include the account email. IsLandToken sends no telemetry and does not archive access tokens, raw API responses, conversations or audio.
- Direct requests use an ephemeral `URLSession` and do not follow redirects. CodexBar manages its own authentication, cache and network requests.

## Build

macOS 14+ and Swift 6.0+ Command Line Tools are sufficient. Full Xcode enables the XCTest path.

```sh
./script/build_and_run.sh              # build and launch
./script/build_and_run.sh --build-only # create a release-configuration dist/IsLandToken.app
./script/build_and_run.sh --verify     # launch and check responsiveness
./script/build_and_run.sh --demo       # launch clearly labelled demo data
./script/test.sh                       # XCTest when available, then regressions
```

To bundle an already-installed CodexBar collector into the app package, run the following command.

```sh
./script/bundle_codexbar.sh /Applications/CodexBar.app
```

Only `Contents/Helpers` is copied. User account configuration is not included. The script applies local ad-hoc signing after bundling. The build targets the current machine’s architecture by default. Intel Macs can build from source on their own machine.

## Scope and limitations

Quota percentages are not token totals. A subscription source commonly reports a percentage remaining in a period, while token totals, estimated USD cost, and credits come from separate records. Trends reflect successful samples collected while IsLandToken has been running. Login items, notification permission, multiple displays, and lock-screen behavior should be verified on the target Mac.

The app is currently ad-hoc signed. It is not Developer ID signed or notarized.

## Acknowledgements

The popup layout and interaction patterns incorporate selected, attributed reusable components from [CodexBar](https://github.com/steipete/CodexBar). IsLandToken keeps its own local-first collection flow and SwiftPM macOS application architecture. It does not claim to include all CodexBar features.

Third-party notices are available in [Licenses](Licenses). Architecture, validation notes, and the CodexBar synchronization boundary are documented in [docs](docs).

Before submitting a change, run these checks.

```sh
./script/test.sh
git diff --check
```
