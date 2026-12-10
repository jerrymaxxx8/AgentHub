<div align="center">

<img src="Branding/AgentHub/AppIcon_1024x1024.png" width="96" alt="AgentHub 图标">

# AgentHub

**在一个原生 Mac App 里管理 Claude Code、Codex 和 Antigravity 的所有会话：带提醒角标、适合长时间使用，而且不需要 Xcode 就能编译。**

基于 [JustSessions](https://github.com/yangzichao/JustSessions) 1.3.4 的个人版本。

[![基于 JustSessions 1.3.4](https://img.shields.io/badge/based%20on-JustSessions%201.3.4-0969da)](https://github.com/yangzichao/JustSessions/tree/b09d7880bf3e)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-1f2328?logo=apple&logoColor=white)](#编译与安装)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-6e7781)](#编译与安装)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](Package.swift)
[![许可证：MIT](https://img.shields.io/badge/license-MIT-2da44e)](LICENSE)

[English](README.md) · **简体中文**

[一览](#一览) · [修改内容](#修改内容) · [编译与安装](#编译与安装) · [与官方项目的关系](#与官方项目的关系)

</div>

---

[JustSessions](https://github.com/yangzichao/JustSessions) 是一个原生 macOS App，用来查找、阅读和继续命令行编程助手的会话，内置终端，支持 tmux 和 SSH。**AgentHub** 是在 JustSessions 1.3.4 的基础上，为同时使用多个 AI 助手的日常工作做的 20 项改动。它有自己的名称、图标和 Bundle ID，可以和 JustSessions 同时安装，也不会被自动更新成 JustSessions。

其余功能（支持的 CLI、标签页、分屏、SSH、搜索、设置）都与 JustSessions 1.3.4 相同，参见[官方原 README](https://github.com/yangzichao/JustSessions/blob/b09d7880bf3e/README.md)（英文）和 [`docs/`](docs/README.md) 里的使用指南。

## 一览

| 方面 | JustSessions 1.3.4 | AgentHub |
| :-- | :-- | :-- |
| 知道哪个会话在等你 | 通知和未读标记 | 另有 Dock 红点统计需要你处理的会话，以及**标为已读** |
| Codex 历史 | 普通的 `.jsonl` 会话 | 另外支持 Codex 压缩成 `.jsonl.zst` 的会话及其子代理；隐藏 Guardian 审查会话 |
| Claude Code 标题 | 从对话记录中提取 | 另外支持 Claude Code 自动生成的标题，实时更新，没有时退回到第一条提问 |
| agent-bridge 派出的子代理 | 作为独立会话列出 | 嵌套在派出它的 Claude Code 会话下面 |
| 长时间运行 | AI 助手工作时 Mac 可能进入睡眠 | 可选：会话运行期间保持 Mac 唤醒 |
| 阅读舒适度 | 内置主题 | **护眼柔灰**主题、标签栏颜色、终端最大宽度居中 |
| 编译 | 需要 Xcode | 只需命令行工具 |

## 修改内容

### 提醒：一眼看到哪个会话需要你

- **Dock 红点：** AgentHub 在后台时，Dock 图标会统计"需要你注意"的会话数，也就是完成了一轮或在等你输入的会话。切回 App 后清零。它有独立的开关：「设置 → 通用 → 显示 Dock 红点」，与通知设置分开。
- **标为已读：** 会话右键菜单和标签页菜单里的「标为已读」，可以不打开会话就清除它的未读标记。
- **按事件更新：** 红点在会话变化或 App 获得焦点时更新，不再依靠每秒一次的定时器。后台 CPU 占用保持在原来的水平（[测量数据](docs/development/performance.md)）。
- **点击 Dock 图标：** 会重新打开或恢复工作区窗口。

### 会话：找到更多会话，标题更准确

- **Codex 压缩会话：** Codex 会把较早的会话压缩成 `.jsonl.zst`。AgentHub 通过内置的 zstd 解压器把它们连同子代理一起列出，也能读取压缩会话的后续分段，并在解压时限制内存占用。
- **隐藏 Codex Guardian 审查：** Codex 的 Guardian 为审查其他会话的权限请求而运行的会话，不再出现在会话列表里。
- **Antigravity：** CLI 正在写入的会话会继续显示在列表中。WAL 模式下没有 `-shm` 文件的空闲对话，现在也能读取（以不可变方式打开）。
- **Claude Code 标题：** AgentHub 会读取 Claude Code 自动生成的标题，并跟随其变化实时更新；没有标题时退回到第一条提问。
- **重命名：** 无论是在 CLI 里还是在 App 里改的名，较新的改名会覆盖较旧的。
- **agent-bridge：** agent-bridge 是一个 Claude Code 插件，它把 Codex 和 Antigravity 作为子代理，在各自的会话中运行。这些会话现在会显示在派出它们的 Claude Code 会话的展开箭头下，并保留完整的会话行：可以继续、重命名、置顶、归档和删除。
- **默认显示近一周：** 新窗口默认显示过去一周的会话，筛选菜单中仍可切换到全部会话。

### 舒适：适合长时间运行和全天使用

- **阻止空闲休眠：** 「设置 → 通用 → 会话运行期间阻止系统空闲休眠」打开后，只要有会话正在执行任务（包括后台 tmux 会话），Mac 就保持唤醒。屏幕仍会照常息屏；所有会话变为空闲、等待输入或已关闭，或者合上屏幕时，Mac 会照常睡眠。
- **护眼柔灰主题：** 一套低对比度的灰色主题，配有相应的终端配色；在深色 ANSI 配色下，提示栏使用更深的亮黑色。
- **标签栏颜色：** 标签栏颜色可以自定义，App 的文字颜色也会同步到终端。
- **终端宽度：** 「设置 → 外观 → 终端宽度」限制终端正文的最大宽度，并居中显示、两侧留出对称的空白。窗口较窄或分屏时仍会铺满可用空间；把滑块拖到最右侧即恢复铺满。

### 身份与编译

- **AgentHub 身份：** App 名为 AgentHub，有自己的 App 图标和侧边栏图标，Bundle ID 为 `local.agent-platform`。更新检查已关闭，因此不会被 JustSessions 替换。App 内的可执行文件仍叫 `JustSessions`。
- **无需 Xcode：** 只装命令行工具就能编译。需要 Xcode 才能编译的资源（一个 Metal 着色器和 Ghostty 的翻译）以及 tmux 运行时，取自官方 1.3.4 App，保存在 [`build-support/`](build-support) 中。

## 编译与安装

**前提条件：** 搭载 Apple 芯片、macOS 14 或更新版本的 Mac，以及命令行工具（`xcode-select --install`）。不需要完整的 Xcode。

```sh
git clone https://github.com/jerrymaxxx8/AgentHub.git
cd AgentHub

# 1. 下载 Swift 依赖包（.build/ 中的编译缓存会占用数 GB）
swift package resolve

# 2. 给两个依赖包打补丁，使它们不需要 Xcode 也能编译
git -C .build/checkouts/libghostty-spm apply "$PWD/build-support/dependency-patches/libghostty-spm.patch"
git -C .build/checkouts/SwiftTerm apply "$PWD/build-support/dependency-patches/SwiftTerm.patch"

# 3. 编译 App
./Scripts/build-app-local.sh "$PWD/dist/AgentHub.app"
```

然后退出 AgentHub，用 `dist/AgentHub.app` 替换 `/Applications/AgentHub.app`，再重新打开。App 关闭期间 tmux 标签页会继续运行，重新打开后自动接上。由于 Bundle ID 不变，偏好设置也会保留。

<details>
<summary><b>编译说明</b></summary>

- 编译脚本对 App 做临时（ad-hoc）签名，版本号显示为编译时所在的提交，例如 `1.3.4-20-g0500f20f`。
- 只有命令行工具时，脚本会改用命令行工具一并安装的 macOS 26 SDK 编译。在 macOS 27 SDK 中，SwiftUI 的 `@State` 是一个宏，而命令行工具没有 SwiftUI 的宏插件，否则编译会报 `plugin for module 'SwiftUIMacros' not found`。也可以通过设置 `SDKROOT` 自行指定 SDK。
- 用 `AGENT_PLATFORM_OFFICIAL_RESOURCES` 可以让脚本使用另一份官方资源。
- 官方的 `make` 命令编译的是 JustSessions 而不是 AgentHub，并且需要 Xcode。

</details>

## 与官方项目的关系

- **基准：** AgentHub 基于 JustSessions [v1.3.4](https://github.com/yangzichao/JustSessions/tree/b09d7880bf3e)（提交 `b09d7880`，2026 年 11 月 11 日）。
- **JustSessions 的新版本：** 1.3.4 之后的改动没有包含进来。JustSessions 仍在活跃开发，可以查看它的[更新说明](https://yangzichao.github.io/JustSessions/release-notes.html)，看看有哪些功能值得合并。
- **分支：**
  - `agent-platform` 是默认分支，就是 AgentHub；
  - `main` 与官方 JustSessions 保持一致，不做修改。
- **问题反馈：** AgentHub 不是官方版本。如果遇到与这些改动有关的问题，请在本仓库反馈，不要提交到 JustSessions。

## 许可证与致谢

JustSessions 由 [Zichao Yang](https://github.com/yangzichao) 开发，采用 [MIT 许可证](LICENSE)。AgentHub 沿用该许可证并保留其版权声明。上述改动由 jerrymaxxx8 于 2026 年 11 月至 12 月完成。

`build-support/` 中包含取自官方 JustSessions 1.3.4 App 的文件：tmux 运行时（tmux、libevent、ncurses、utf8proc 的许可证位于 `build-support/official-resources/Tmux/licenses/`）、编译好的 SwiftTerm 着色器（MIT），以及 Ghostty 的翻译（MIT）。`Sources/CZstd` 中内置的 zstd 解压器采用 BSD 许可证。App 附带的第三方许可证，参见[官方原 README](https://github.com/yangzichao/JustSessions/blob/b09d7880bf3e/README.md#license) 的 License 一节。
