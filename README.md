<div align="center">

<img src="Branding/AgentHub/AppIcon_1024x1024.png" width="96" alt="AgentHub icon">

# AgentHub

**All your Claude Code, Codex and Antigravity sessions in one native Mac app, with attention badges, long-session comfort and a build that needs no Xcode.**

A personal build of [JustSessions](https://github.com/yangzichao/JustSessions) 1.3.4.

[![Based on JustSessions 1.3.4](https://img.shields.io/badge/based%20on-JustSessions%201.3.4-0969da)](https://github.com/yangzichao/JustSessions/tree/b09d7880bf3e)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-1f2328?logo=apple&logoColor=white)](#build-and-install)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-6e7781)](#build-and-install)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](Package.swift)
[![License: MIT](https://img.shields.io/badge/license-MIT-2da44e)](LICENSE)

**English** · [简体中文](README_zh.md)

[At a glance](#at-a-glance) · [What changed](#what-changed) · [Build and install](#build-and-install) · [Upstream](#relationship-to-upstream)

</div>

---

[JustSessions](https://github.com/yangzichao/JustSessions) is a native macOS app that finds, reads and resumes the sessions of command-line coding agents, with embedded terminals, tmux and SSH. **AgentHub** is JustSessions 1.3.4 plus 20 changes made for daily use with several agents at once. It has its own name, icon and bundle identifier, so it runs beside JustSessions and never updates itself to it.

Everything else (supported CLIs, tabs, split view, SSH, search, settings) works as in JustSessions 1.3.4. See the [original README](https://github.com/yangzichao/JustSessions/blob/b09d7880bf3e/README.md) and the guides in [`docs/`](docs/README.md).

## At a glance

| Area | JustSessions 1.3.4 | AgentHub |
| :-- | :-- | :-- |
| Seeing what needs you | Notifications and unread marks | Also a Dock badge counting the sessions that need you, and **Mark as Read** |
| Codex history | Plain `.jsonl` threads | Also threads Codex compressed to `.jsonl.zst`, with their subagents; Guardian review threads are hidden |
| Claude Code titles | Titles from the transcript | Also Claude Code's AI titles, updated live, with a fallback to the first prompt |
| Sub-agents run by agent-bridge | Listed as separate sessions | Nested under the Claude Code session that started them |
| Long runs | The Mac may go to sleep while an agent works | Optional: keep the Mac awake while a session is working |
| Reading comfort | Built-in themes | **Soft Slate** theme, tab bar colour, centred maximum terminal width |
| Building | Needs Xcode | Builds with only the Command Line Tools |

## What changed

### Attention: see which session needs you

- **Dock badge.** While AgentHub is in the background, its Dock icon counts the sessions that called for your attention: a finished turn or a request for input. The count clears when you switch back. It has its own switch, *Settings → General → Show a Dock badge*, separate from notifications.
- **Mark as Read.** *Mark as Read* in the session and tab menus clears a session's unread mark without opening it.
- **Event-driven updates.** Badges update when sessions change or the app gains focus, instead of on a one-second timer. Background CPU use stayed at the same level ([measurements](docs/development/performance.md)).
- **Dock click.** Clicking the Dock icon reopens or restores the workspace window.

### Sessions: find more of them, with better titles

- **Compressed Codex threads.** Codex compresses older threads to `.jsonl.zst`. AgentHub lists them, with their subagents, through a bundled zstd decompressor. It also reads the later segments of a compressed thread and limits memory while decompressing.
- **Codex Guardian reviews hidden.** Threads that Codex's Guardian runs to review another thread's approval request are not listed as sessions.
- **Antigravity.** Sessions stay listed while the CLI is writing to them. Idle conversations whose WAL-mode database has no `-shm` file are now read, by opening them as immutable.
- **Claude Code titles.** AgentHub picks up the titles Claude Code generates and follows them as they change, falling back to the first prompt.
- **Renames.** A newer rename, whether made in the CLI or in the app, replaces an older one.
- **agent-bridge.** agent-bridge, a Claude Code plugin, runs Codex and Antigravity as sub-agents in their own sessions. Those sessions now appear under the chevron of the Claude Code session that dispatched them. They keep full session rows: they can be resumed, renamed, pinned, archived and deleted.
- **Past week first.** A new window opens on the past week's sessions; the filter menu still shows all of them.

### Comfort: long sessions and long days

- **Prevent idle sleep.** *Settings → General → Prevent idle sleep while a session is working* keeps the Mac awake while any session is actively working, including background tmux sessions. The display still sleeps as usual, and the Mac sleeps normally once every session is idle, waiting for input or closed, or when you close the lid.
- **Soft Slate theme.** A low-contrast grey theme, with matching terminal colours and a darker bright-black for prompt bars in dark ANSI schemes.
- **Tab bar colour.** The tab bar colour can be customised, and the app's text colour is applied to the terminals.
- **Terminal width.** *Settings → Appearance → Terminal width* limits how wide terminal text grows and centres it with equal margins. Narrow windows and split views still fill their space; drag the slider all the way right for full width.

### Identity and build

- **AgentHub identity.** The app is named AgentHub, with its own app and sidebar icons and the bundle identifier `local.agent-platform`. Update checks are off, so it is never replaced by JustSessions. The executable inside the app is still called `JustSessions`.
- **No Xcode needed.** The app builds with only the Command Line Tools. Compiled resources that need Xcode (a Metal shader and Ghostty's translations) and the tmux runtime are taken from the official 1.3.4 app and kept in [`build-support/`](build-support).

## Build and install

**Requirements:** an Apple Silicon Mac with macOS 14 or later, and the Command Line Tools (`xcode-select --install`). A full Xcode is not needed.

```sh
git clone https://github.com/jerrymaxxx8/AgentHub.git
cd AgentHub

# 1. Fetch the Swift packages (the build cache in .build/ takes several GB)
swift package resolve

# 2. Patch two packages so they build without Xcode
git -C .build/checkouts/libghostty-spm apply "$PWD/build-support/dependency-patches/libghostty-spm.patch"
git -C .build/checkouts/SwiftTerm apply "$PWD/build-support/dependency-patches/SwiftTerm.patch"

# 3. Build the app
./Scripts/build-app-local.sh "$PWD/dist/AgentHub.app"
```

Then quit AgentHub, replace `/Applications/AgentHub.app` with `dist/AgentHub.app`, and open it again. Your tmux tabs keep running while the app is closed and reconnect when it reopens. Preferences carry over because the bundle identifier stays the same.

<details>
<summary><b>Build notes</b></summary>

- The build script signs the app ad hoc and shows the commit it was built from as the version, for example `1.3.4-20-g0500f20f`.
- With only the Command Line Tools, the script builds against the macOS 26 SDK that they also install. In the macOS 27 SDK, SwiftUI's `@State` is a macro, and the Command Line Tools have no SwiftUI macro plugins, so the build would otherwise fail with `plugin for module 'SwiftUIMacros' not found`. Set `SDKROOT` to choose an SDK yourself.
- `AGENT_PLATFORM_OFFICIAL_RESOURCES` points the script at another copy of the official resources.
- The upstream `make` targets build JustSessions, not AgentHub, and need Xcode.

</details>

## Relationship to upstream

- **Base.** AgentHub starts from JustSessions [v1.3.4](https://github.com/yangzichao/JustSessions/tree/b09d7880bf3e) (commit `b09d7880`, 11 November 2026).
- **Newer JustSessions releases.** Changes after 1.3.4 are not included. JustSessions is actively developed, so check its [release notes](https://yangzichao.github.io/JustSessions/release-notes.html) for features that may be worth merging.
- **Branches.**
  - `agent-platform` is the default branch and holds AgentHub.
  - `main` mirrors upstream JustSessions and is not modified.
- **Bug reports.** AgentHub is unofficial. Please report problems with these changes here, not to JustSessions.

## License and credits

JustSessions is developed by [Zichao Yang](https://github.com/yangzichao) and released under the [MIT License](LICENSE). AgentHub keeps that license and its copyright notice. The changes listed above were made by jerrymaxxx8 in November and December 2026.

`build-support/` contains files from the official JustSessions 1.3.4 app: the tmux runtime, with the licenses of tmux, libevent, ncurses and utf8proc in `build-support/official-resources/Tmux/licenses/`, a compiled SwiftTerm shader (MIT), and Ghostty's translations (MIT). The bundled zstd decompressor in `Sources/CZstd` is BSD-licensed. For the third-party licenses the app ships, see the License section of the [original README](https://github.com/yangzichao/JustSessions/blob/b09d7880bf3e/README.md#license).
