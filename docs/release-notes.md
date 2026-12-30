## IsLandToken 0.6.6(1)

### 中文

- 新增日间、夜间与跟随系统外观皮肤，基于 macOS 26 SDK 呈现原生 Liquid Glass 窗口、悬浮胶囊工具栏与重新设计的「用量」等高玻璃卡片页面，灵动岛始终保持纯黑。
- 新增「下雪」随机飘落刷新动画，优化「数据雨」随机掉落与原生环形刷新动画节奏；倒映条形与倒映短线改为平滑过渡的提供商主题配色。
- 菜单栏图标升级为 macOS 单色模板矢量样式，精简重复设置入口并新增「关于」；弹窗「刷新」栏显示当前刷新方式，点击「关于」直达设置关于页。
- 更新提示窗口支持直接查看新版本更新内容与「稍候提醒（1 小时后再次提醒）」；新增百度/Google 网络连通性检测、供应商默认配色恢复及通用设置「恢复默认配置」。

> 支持 Apple Silicon 和 macOS 14+。此版本采用临时签名，未进行 Apple 公证。

### English

- Add Light, Dark, and System appearance modes with native macOS 26 Liquid Glass windows, capsule toolbar, and a redesigned equal-height Usage overview while keeping the Island pure black.
- Add a randomized Snow refresh animation, randomize Data Rain drops, refine the native ring refresh motion, and blend reflected audio bars/lines smoothly across Island provider colors.
- Switch the menu bar icon to a monochrome macOS template silhouette, remove the duplicate Settings menu item, add About, show the active refresh mode in the popup, and route popup About to Settings.
- Show release notes and a 1-hour Remind Later action in the update prompt; add Baidu/Google connectivity indicators, provider default color reset, and Restore Default Configuration in General settings.

> Supports Apple Silicon and macOS 14+. This build is ad hoc signed and has not been notarized by Apple.

## IsLandToken 0.6.5(1)

### 中文

- 同步 CodexBar CLI 0.88.3，扩展至 120 个提供商（新增 Google AI Ultra、Higgsfield、Lumo、Meshy 等图标与元数据），并更新应用图标与菜单栏图标。
- 优化灵动岛展开弹窗的纵向间距使其更紧凑，最近本地采样扩展显示至 6 条，并按提供商数量自适应弹窗宽度。
- 改进设置窗口交互、应用更新安装流程与 release 构建打包校验。

> 支持 Apple Silicon 和 macOS 14+。此版本采用临时签名，未进行 Apple 公证。

### English

- Sync CodexBar CLI 0.88.3 with 120 providers (adding Google AI Ultra, Higgsfield, Lumo, Meshy icons and metadata) and refresh the app and menu bar icons.
- Tighten vertical spacing in the expanded Island popup, show up to 6 recent local samples, and scale popup width with the number of Island providers.
- Refine Settings window interactions, the in-app update installer flow, and release-only DMG packaging checks.

> Supports Apple Silicon and macOS 14+. This build is ad hoc signed and has not been notarized by Apple.

## IsLandToken 0.6.4(1)

### 中文

- 灵动岛音频动画现可响应音乐、视频、通话等系统声音，无声时自动隐藏。需要 macOS 14.2 或更高版本及系统音频权限。
- 修复英文弹窗中额度标签显示为内部字段名的问题，加宽最近采样的时间列，避免上午和下午标记换行。
- 中英文 README 新增对应语言的界面截图，介绍灵动岛布局、动画、提供商配置和通知设置。

> 支持 Apple Silicon 和 macOS 14+。此版本采用临时签名，未进行 Apple 公证。

### English

- Island animations now respond to system audio from music, videos and calls and hide during silence. Requires macOS 14.2 or later and system audio permission.
- Fix untranslated quota labels in the English popup and keep AM and PM on the same line as recent sample times.
- Add matching English and Chinese screenshots and guides for Island layout, animations, providers and notifications.

> Supports Apple Silicon and macOS 14+. This build is ad hoc signed and has not been notarized by Apple.

## IsLandToken 0.6.3(1)

### 中文

- 灵动岛新增折线音频和花开刷新效果，优化短线音频，并支持分别选择弹窗动画关闭或弹出。
- 新增通知设置页，可配置会话和每周额度阈值、用量节奏、登录过期、额度重置及 Codex 重置卡到期提醒。屏幕文字提醒从灵动岛下方浮出，可手动关闭。
- Codex 卡片和提供商详情显示 Credits 余额、附加额度周期和工作区个人支出限额。支持显示 CodexBar 返回的预付余额。
- 改善 Qoder 浏览器授权的进度和失败反馈，刷新失败时保留上次采集的额度。
- 调整设置分组、方框选项和开关布局。在关于页底部开启调试后，可从侧栏预览文字提醒或使用演示数据。

> 支持 Apple Silicon 和 macOS 14+。此版本采用临时签名，未进行 Apple 公证。

### English

- Add a polyline music visualizer, a flower bloom refresh effect, smoother short-line audio, and a setting to turn popup animation on or off.
- Add a Notifications page with separate session and weekly thresholds, pace and sign-in alerts, quota reset notifications, and Codex reset credit expiry reminders. On-screen alerts slide down from the Island and can be dismissed.
- Show Codex credit balances, additional quota windows, and workspace personal spending limits in popup and provider views. Display prepaid balances when reported by CodexBar.
- Show progress and errors during Qoder browser authorization and keep the last successful quota reading when a refresh fails.
- Refine settings groups, option tiles, and switch alignment. Enable Debug at the bottom of About to preview on-screen alerts or use demo data from the sidebar.

> Supports Apple Silicon and macOS 14+. This build is ad hoc signed and has not been notarized by Apple.

## IsLandToken 0.6.2(1)

### 中文

- 同步 CodexBar 0.86.0 的 116 个提供商，新增 Morse，并更新图标和默认强调色。
- 在 IsLandToken 内配置提供商数据源、API Key 和 Cookie。每个提供商可单独控制弹窗卡片的显示。
- Codex 弹窗显示限额重置卡的可用次数和到期时间。Qoder 弹窗显示已用和总 Credits。
- 通用设置新增八档刷新间隔、打开详情时刷新和低功耗模式。低额度告警会直接改变对应额度图表或数字的颜色。
- 改善设置侧栏点击、提供商详情布局和关于页，当前版本更新内容直接展开。

> 支持 Apple Silicon 和 macOS 14+。此版本采用临时签名，未进行 Apple 公证。

### English

- Sync all 116 providers from CodexBar 0.86.0, including the new Morse provider, with updated icons and default accent colors.
- Configure provider sources, API keys, and cookies inside IsLandToken. Control popup card visibility for each provider.
- The Codex popup shows available limit reset credits and expiration times. The Qoder popup shows used and total credits.
- General settings now include eight refresh modes, refresh on open, and Low Power Mode. Low quota alerts tint the affected gauge or number.
- Improve Settings sidebar clicks, provider detail layout, and the About page. Current release notes are shown in full.

> Supports Apple Silicon and macOS 14+. This build is ad hoc signed and has not been notarized by Apple.

## IsLandToken 0.6.1(1)

### 中文

- 修复 Qoder 因缺少浏览器钥匙串权限而无法刷新额度的问题。可在 Qoder 连接状态中授权，授权后自动重试。

> 支持 Apple Silicon 和 macOS 14+。此版本采用临时签名，未进行 Apple 公证。

### English

- Fixed Qoder quota refresh when browser Keychain permission is required. Authorize from Qoder’s connection status to retry automatically.

> Supports Apple Silicon and macOS 14+. This build is ad hoc signed and has not been notarized by Apple.

## IsLandToken 0.6.0(1)

### 中文

- 灵动岛新增音乐动效，可选择柱形、短线、音符、随机或关闭。
- 设置页的预览横跨两列，默认收起，可通过更多菜单控制演示。
- 额度趋势支持查看近 1 小时、24 小时、7 天、30 天或自定义时间范围。
- 灵动岛会在额度使用超出当前周期的预期进度时提示，同时保留剩余额度阈值告警。

> 支持 Apple Silicon 和 macOS 14+。此版本采用临时签名，未进行 Apple 公证。

### English

- The Island now offers music visualizers with bars, short lines, notes, random, and off options.
- The Settings preview spans both columns, starts collapsed, and keeps demo controls in the More menu.
- View quota trends for the last hour, 24 hours, 7 days, 30 days, or a custom date range.
- The Island flags quota usage that exceeds the expected pace for the current window and continues to show remaining-quota threshold alerts.

> Supports Apple Silicon and macOS 14+. This build is ad hoc signed and has not been notarized by Apple.
