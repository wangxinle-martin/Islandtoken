# IsLandToken

> **面向 MacBook 刘海的本地优先 AI 额度监控工具。**

![版本](https://img.shields.io/badge/%E7%89%88%E6%9C%AC-v0.6.4-0E7CBA)
![平台](https://img.shields.io/badge/%E5%B9%B3%E5%8F%B0-macOS%2014%2B-555555?logo=apple&logoColor=white)
![Apple Silicon](https://img.shields.io/badge/%E6%9E%B6%E6%9E%84-Apple%20Silicon-555555?logo=apple&logoColor=white)
![构建技术](https://img.shields.io/badge/%E6%9E%84%E5%BB%BA%E6%8A%80%E6%9C%AF-Swift%206-F05138?logo=swift&logoColor=white)
![包管理器](https://img.shields.io/badge/%E5%8C%85%E7%AE%A1%E7%90%86%E5%99%A8-SwiftPM-F05138?logo=swift&logoColor=white)
![测试](https://img.shields.io/badge/%E6%B5%8B%E8%AF%95-XCTest%20%2B%20%E5%9B%9E%E5%BD%92-2EA44F)
![发布自动化](https://img.shields.io/badge/%E5%8F%91%E5%B8%83-GitHub%20Actions-2088FF?logo=githubactions&logoColor=white)
![本地优先](https://img.shields.io/badge/%E6%95%B0%E6%8D%AE%E9%87%87%E9%9B%86-%E6%9C%AC%E5%9C%B0%E4%BC%98%E5%85%88-30B7A3)
![隐私](https://img.shields.io/badge/%E9%9A%90%E7%A7%81-%E6%97%A0%E9%81%A5%E6%B5%8B-30B7A3)
![凭据](https://img.shields.io/badge/%E5%87%AD%E6%8D%AE-%E6%9C%AC%E6%9C%BA%E7%99%BB%E5%BD%95%E7%8A%B6%E6%80%81-30B7A3)
![平台适配](https://img.shields.io/badge/%E5%B9%B3%E5%8F%B0%E9%80%82%E9%85%8D-120%20%E4%B8%AA-7B61FF)

[English](README.md) · [中文](README-zh.md)

不用离开编辑器，就能看到 AI 额度还剩多少、什么时候重置。IsLandToken 将用量显示在 MacBook 刘海两侧或 macOS 菜单栏中。

![刘海两侧的 Claude 和 Codex 额度](docs/images/island-preview.png)

## 主要功能

- **多平台额度监控**。可从 120 个提供商条目中选择 Codex、Claude、Antigravity、Gemini、Grok Build（Cursor）、GitHub Copilot 等，查看会话和每周剩余额度、重置时间及最近一次成功刷新时间。
- **用量回顾**。查看每日趋势，将本地保存的近 30 天记录导出为 CSV。数据源提供相关信息时，还能查看 Token 数量和预估费用。
- **刷新控制**。支持手动、定时、唤醒后刷新和按活动情况刷新。请求失败时保留上次成功读取的数值，并标记过期数据。
- **通知提醒**。可按需开启登录过期、低额度、额度耗尽、恢复和重置提醒。

## 灵动岛特色功能

- **左右独立配置**。左侧看 Claude，右侧看 Codex，也可以对比同一提供商的 5 小时和每周额度。支持数字、圆环、条形、分段、趋势和双周期显示。
- **提前预警**。当 Codex 或 Claude 的使用节奏可能导致额度在重置前耗尽时，可提前收到提醒。开启屏幕文字提醒后，半透明玻璃通知条会从灵动岛下方滑出，可手动关闭。
- **自定义动画**。可分别设置详情弹窗的展开方式、额度刷新效果和跟随系统声音变化的动画。

## 界面截图

以下截图均使用演示数据。

### 对比额度

点击灵动岛或将鼠标悬停在上方，可对比重置时间和最近采样记录。点击「固定」后，工作时也能持续查看面板。

![灵动岛展开后并排显示 Claude 和 Codex 的会话与每周额度](docs/images/island-popup-zh.png)

### 设置灵动岛布局与交互

打开「设置 → 灵动岛」，从侧栏拖动提供商到刘海左侧或右侧。拖到已有项目的左半边或右半边，即可插入到它的前面或后面。选择显示器后，可调整顶部和水平偏移，避开菜单栏图标。没有刘海的屏幕也能使用。

选择「点击时显示详情」或「悬停时显示详情」后，将弹窗动画设为「弹出」，详情面板就会动态展开。选择「关闭」时，面板会直接显示。选择「不显示详情」后，弹窗动画选项会停用。

![灵动岛布局中左侧为 Claude，右侧为 Codex，下方可调整屏幕偏移和悬停交互](docs/images/island-settings-zh.png)

### 选择动画效果

在「设置 → 灵动岛」中向下滚动，可选择显示已用或剩余额度，并将重置时间设为倒计时或本地日期与时间。刷新动画和系统音频动画都可单独选择「关闭」或「随机」。

![额度与重置时间设置、九种刷新效果和四种系统音频动画](docs/images/island-animations-zh.png)

**刷新动画**在更新额度时播放，每次显示一种效果。「原生样式动画」会让数字翻页、圆环旋转，并在进度条、分段和趋势图上从左向右显示加载动效。其他效果包括流星划过、发光闪烁、呼吸闪点、雷达扫描、像素汇聚、能量波纹、数据雨和花开。「发光闪烁」只点亮两侧和底部边框。「花开」会在岛内随机绽放 3～5 朵浅色小花，每朵花的开放时间、位置和大小各不相同。

**系统音频动画**需要 macOS 14.2 或更高版本，并需授权采集系统音频。音乐、视频、通话等有声音输出时都会触发动画，无声时自动隐藏。

| 样式 | 显示效果 |
| --- | --- |
| 条形音频 | 三组宽条分别显示低音、中音和高音的强弱。 |
| 短线音频 | 从左到右由低音过渡到高音，线条间隔 1 像素，同一频段内的短线相对独立地跳动。 |
| 音符跳动 | 系统播放声音时，音符上下跳动。 |
| 折线音频 | 每个频段取 10 个点，共 30 个点连成一条连续起伏的折线。 |

### 配置提供商

在侧栏选择 Codex，查看采集来源、选择连接方式并自定义灵动岛显示。根据账户提供的数据，还可查看 Credits 余额、限额重置卡和工作区支出上限。

![Codex 额度条、数据源和 Cookie 模式](docs/images/provider-detail-zh.png)

### 设置预警阈值

开启系统通知后，选择通知时机，分别设置会话和每周额度的警告与严重阈值。还可开启 Codex 重置卡到期提醒。

![通知时机、提醒类型和各额度周期的预警阈值](docs/images/notifications-zh.png)

## 数据来源与隐私

IsLandToken 按自定义路径、应用内置、本机安装的顺序选择 CodexBar 采集器。仅在没有可用采集器时，Codex 和 Claude 使用直连。各提供商需分别配置，缺失的数值显示为 `—`。

- 设置保存在 `com.wangxinle.IsLandToken` 的 UserDefaults 中。应用将 `readings.json` 和 `history.json` 保存在 `~/Library/Application Support/IsLandToken/`。
- 缓存记录可能包含账户邮箱。IsLandToken 不发送遥测数据，也不归档访问令牌、原始 API 响应、对话或音频。
- 直连请求使用临时 `URLSession`，不跟随重定向。CodexBar 自行管理认证、缓存和网络请求。

## 构建

应用面向 macOS 14+。使用 Swift 6.0+ Command Line Tools 即可构建，安装完整 Xcode 后会启用 XCTest 路径。

```sh
./script/build_and_run.sh              # 构建并启动
./script/build_and_run.sh --build-only # 生成 release 配置的 dist/IsLandToken.app
./script/build_and_run.sh --verify     # 启动并检查响应
./script/build_and_run.sh --demo       # 启动明确标注的演示数据
./script/test.sh                       # 有 Xcode 时运行 XCTest，随后运行回归检查
```

若需将已安装的 CodexBar 采集组件装入交付包，请运行以下命令。

```sh
./script/bundle_codexbar.sh /Applications/CodexBar.app
```

脚本只复制 `Contents/Helpers`，不会复制用户账户配置。捆绑完成后会对本地包进行 ad-hoc 签名。默认按当前机器架构构建，Apple Silicon 为常见目标。Intel Mac 可在本机从源码构建。

## 边界说明

额度百分比不是 Token 总量。订阅类服务通常只报告某个周期内的剩余比例。Token、美元费用估算和积分来自不同记录。趋势仅代表 IsLandToken 运行期间采集成功的本地样本。登录启动、通知授权、多显示器和锁屏行为请在目标 Mac 上验证。

当前产物为 ad-hoc 签名，尚未进行 Apple Developer ID 签名或公证。

## 致谢

弹窗布局和交互中复用了 [CodexBar](https://github.com/steipete/CodexBar) 的部分具名可复用组件。IsLandToken 保持独立的本地优先采集流程和 SwiftPM macOS 应用架构，并不包含 CodexBar 的全部功能。

第三方声明见 [Licenses](Licenses)。架构、验证记录与 CodexBar 同步边界见 [docs](docs)。

提交改动前，请运行以下检查。

```sh
./script/test.sh
git diff --check
```
