import IslandCore
import ServiceManagement
import SwiftUI
import UserNotifications

private let settingsTileColumns = Array(
  repeating: GridItem(.flexible(minimum: 105), spacing: 6), count: 5)

struct IslandSettingsView: View {
  @ObservedObject var store: AppStore

  var body: some View {
    LazyVStack(spacing: 22) {
      IslandLayoutSettings(store: store)
      SettingsSection(title: T("位置与屏幕")) {
        Toggle(T("显示灵动岛"), isOn: $store.preferences.showIsland)
        Text(T("最小状态按所选样式显示圆环、进度条、分段、数字或趋势；鼠标移入时显示数值、百分号及已启用的图标和名称。开启系统减少动态效果时不播放弹动。")).font(
          .caption
        ).foregroundStyle(.secondary)
        Divider()
        SettingsOptionGroup(title: T("显示器")) {
          let screens = NSScreen.screens
          let screenID = store.preferences.screenID
          TileChoice(selection: $store.preferences.screenID, value: "auto") {
            Text(T("自动 · 优先刘海屏"))
          }
          ForEach(screens, id: \.displayID) { screen in
            TileChoice(selection: $store.preferences.screenID, value: String(screen.displayID)) {
              Text(screen.localizedName)
            }
          }
          if screenID != "auto" && !screens.contains(where: { String($0.displayID) == screenID }) {
            TileChoice(selection: $store.preferences.screenID, value: screenID) {
              Text(T("已断开 · 自动回退"))
            }
          }
        }
        Divider()
        SettingsRulerControl(title: "顶部偏移", value: $store.preferences.verticalOffset, range: 0...80)
        SettingsRulerControl(title: "水平偏移", value: $store.preferences.horizontalOffset, range: -1000...1000)
        Text(T("水平偏移负值向左、正值向右，靠近屏幕边缘时自动限位。"))
          .font(.caption).foregroundStyle(.secondary)
        Text(T("无刘海屏也可使用。若与菜单栏内容重叠，可增加顶部偏移；拔出指定显示器后会自动回退。")).font(.caption).foregroundStyle(
          .secondary)
      }
      SettingsSection(title: T("点击与悬停")) {
        SettingsOptionGroup(title: T("详情显示方式")) {
          ForEach(DetailInteraction.allCases) { option in
            TileChoice(selection: $store.preferences.detailInteraction, value: option) {
              Text(T(option.title))
            }
          }
        }
        Text(T("详情显示方式三选一。选择不显示详情时仍可悬停查看图标和百分号。菜单栏入口可在通用设置中配置。")).font(.caption).foregroundStyle(
          .secondary)
        Divider()
        SettingsOptionGroup(title: T("弹窗动画")) {
          ForEach(PopupAnimationStyle.allCases) { style in
            TileChoice(selection: $store.preferences.popupAnimation, value: style) {
              Text(T(style.rawValue))
            }
          }
        }
        .disabled(store.preferences.detailInteraction == .none)
      }
      SettingsSection(title: T("额度与重置时间")) {
        SettingsOptionGroup(title: T("额度显示方式")) {
          TileChoice(selection: $store.preferences.remaining, value: false) {
            Text(T("使用额度"))
          }
          TileChoice(selection: $store.preferences.remaining, value: true) {
            Text(T("剩余额度"))
          }
        }
        Divider()
        SettingsOptionGroup(title: T("重置时间显示方式")) {
          TileChoice(selection: $store.preferences.absoluteResetTime, value: false) {
            Text(T("倒计时"))
          }
          TileChoice(selection: $store.preferences.absoluteResetTime, value: true) {
            Text(T("日期与时间"))
          }
        }
        Text(T("完整时间按 Mac 当前时区显示，例如 重置于 09月09日 18:30。未提供重置时间的平台仍显示原提示。")).font(.caption)
          .foregroundStyle(.secondary)
      }
      SettingsSection(title: T("刷新动画")) {
        LazyVGrid(columns: settingsTileColumns, spacing: 6) {
          ForEach(RefreshAnimationStyle.allCases) { style in
            refreshAnimationChoice(style)
          }
        }
        Text(T("刷新时只能启用一种动画；发光闪烁只作用于灵动岛下方和两侧边框。")).font(.caption).foregroundStyle(.secondary)
      }
      SettingsSection(title: T("系统音频动画")) {
        LazyVGrid(columns: settingsTileColumns, spacing: 6) {
          ForEach(MusicWaveStyle.allCases) { style in
            TileChoice(selection: $store.preferences.musicWaveStyle, value: style) {
              Text(T(style.displayName))
            }
          }
        }
        Text(T("授权系统音频后，音乐、视频、通话等输出声音都会触发动画。静音时自动隐藏。此功能需要 macOS 14.2 或更新版本。")).font(.caption).foregroundStyle(.secondary)
      }
    }
  }

  private func refreshAnimationChoice(_ style: RefreshAnimationStyle) -> some View {
    TileChoice(
      selection: Binding(
        get: { store.preferences.refreshAnimation },
        set: {
          store.preferences.refreshAnimation = $0
          store.previewRefreshAnimation()
        }),
      value: style
    ) {
      Text(T(style.rawValue))
    }
  }
}

private struct IslandLayoutSettings: View {
  @ObservedObject var store: AppStore
  var body: some View {
    SettingsSection(title: T("布局")) {
      HStack(spacing: 8) {
        IslandLayoutZone(store: store, side: .left, title: T("左侧"),
          providers: store.preferences.islandLeftProviders)
        Text(T("刘海区域"))
          .font(.caption.weight(.semibold))
          .foregroundStyle(.white)
          .frame(width: 84, height: 32)
          .background(.black, in: UnevenRoundedRectangle(
            bottomLeadingRadius: 10, bottomTrailingRadius: 10))
        IslandLayoutZone(store: store, side: .right, title: T("右侧"),
          providers: store.preferences.islandRightProviders)
      }
      Text(T("从左侧列表拖入提供商，拖到现有项的左半或右半可插到它前面或后面。"))
        .font(.caption).foregroundStyle(.secondary)
    }
  }
}

private struct IslandLayoutZone: View {
  @ObservedObject var store: AppStore
  let side: IslandSideVisibility
  let title: String
  let providers: [Provider]
  @State private var frames: [Provider: CGRect] = [:]
  @State private var preview: DropPreview?
  @State private var draggedProvider: Provider?

  private struct DropPreview: Equatable {
    let provider: Provider
    let index: Int
  }

  var body: some View {
    GeometryReader { geometry in
      ScrollView(.horizontal) {
        HStack(spacing: 6) {
          if providers.isEmpty {
            Text(T("拖拽到此处"))
              .font(.caption)
              .foregroundStyle(.secondary)
              .padding(.horizontal, 8)
          }
          ForEach(Array(providers.enumerated()), id: \.element) { index, provider in
            let color = store.preferences.providerColor(provider)
            IslandProviderChip(provider: provider, color: color)
              .opacity(draggedProvider == provider ? 0.35 : 1)
              .background {
                GeometryReader { chip in
                  Color.clear.preference(
                    key: ChipFrames.self, value: [provider: chip.frame(in: .named(side))])
                }
              }
              .contentShape(Rectangle())
              .background {
                IslandProviderLayoutRegion(role: .source(provider, click: {}, dragging: { active in
                  draggedProvider = active ? provider : nil
                }, previewColor: color))
              }
              .overlay(alignment: .topTrailing) {
                Button {
                  store.preferences.placeIslandProvider(provider, on: nil)
                } label: {
                  Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .settingsPointingHand()
                .background {
                  IslandProviderLayoutRegion(role: .source(provider, click: {
                    store.preferences.placeIslandProvider(provider, on: nil)
                  }, previewColor: color))
                }
                .offset(x: 4, y: -4)
                .help(T("从布局移除"))
              }
              .contextMenu {
                if index > 0 {
                  Button(T("向前移动")) {
                    store.preferences.placeIslandProvider(provider, on: side, before: providers[index - 1])
                  }
                }
                if index + 1 < providers.count {
                  Button(T("向后移动")) {
                    let target = providers.dropFirst(index + 2).first
                    store.preferences.placeIslandProvider(provider, on: side, before: target)
                  }
                }
                Button(T("从布局移除")) { store.preferences.placeIslandProvider(provider, on: nil) }
                Button(T(side == .left ? "移到右侧" : "移到左侧")) {
                  store.preferences.placeIslandProvider(provider, on: side == .left ? .right : .left)
                }
              }
          }
        }
        .padding(.horizontal, 6)
        .fixedSize(horizontal: true, vertical: false)
        .frame(
          minWidth: geometry.size.width, minHeight: 40,
          alignment: providers.isEmpty ? .center : (side == .left ? .trailing : .leading))
        // Keep the measured drop positions stable while showing the proposed order.
        .opacity(preview == nil ? 1 : 0)
        .overlay(alignment: side == .left ? .trailing : .leading) {
          if let preview { previewRow(preview) }
        }
      }
      .defaultScrollAnchor(side == .left ? .trailing : .leading)
      .scrollBounceBehavior(.basedOnSize)
      .scrollIndicators(.hidden)
    }
    .frame(height: 40)
    .background(
      Color.accentColor.opacity(preview == nil ? 0.03 : 0.10),
      in: RoundedRectangle(cornerRadius: 8))
    .overlay {
      RoundedRectangle(cornerRadius: 8)
        .strokeBorder(
          preview == nil ? .primary.opacity(0.24) : Color.accentColor,
          lineWidth: preview == nil ? 1 : 1.5)
        .allowsHitTesting(false)
    }
    .coordinateSpace(name: side)
    .onPreferenceChange(ChipFrames.self) { frames = $0 }
    .clipped()
    .background {
      IslandProviderLayoutRegion(role: .destination(
        hover: { provider, x in
          let next = provider.map { DropPreview(provider: $0, index: index(at: x)) }
          if preview != next { preview = next }
        },
        drop: { provider, x in
          let target = providers.dropFirst(index(at: x)).first
          store.preferences.placeIslandProvider(provider, on: side, before: target)
        }))
    }
    .accessibilityLabel(title)
  }

  private func previewRow(_ preview: DropPreview) -> some View {
    let before = providers.prefix(preview.index).filter { $0 != preview.provider }
    let after = providers.dropFirst(preview.index).filter { $0 != preview.provider }
    return HStack(spacing: 6) {
      ForEach(before) { provider in
        providerChip(provider)
      }
      insertionChip(preview.provider)
      ForEach(after) { provider in
        providerChip(provider)
      }
    }
    .padding(.horizontal, 6)
    .fixedSize(horizontal: true, vertical: false)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func insertionChip(_ provider: Provider) -> some View {
    providerChip(provider)
      .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
      .overlay {
        RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor)
      }
  }

  private struct ChipFrames: PreferenceKey {
    static let defaultValue: [Provider: CGRect] = [:]

    static func reduce(value: inout [Provider: CGRect], nextValue: () -> [Provider: CGRect]) {
      value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
  }

  private func index(at x: CGFloat) -> Int {
    providers.firstIndex { provider in
      frames[provider].map { x < $0.midX } ?? false
    } ?? providers.count
  }

  private func providerChip(_ provider: Provider) -> some View {
    IslandProviderChip(provider: provider, color: store.preferences.providerColor(provider))
  }
}

struct IslandProviderChip: View {
  let provider: Provider
  let color: Color
  var floating = false

  var body: some View {
    HStack(spacing: 6) {
      ProviderIcon(provider: provider, size: 14, color: color)
      Text(provider.name).lineLimit(1)
    }
    .padding(.horizontal, 8)
    .frame(height: 32)
    .background {
      let shape = RoundedRectangle(cornerRadius: 6)
      if floating {
        shape.fill(.regularMaterial)
          .overlay { shape.strokeBorder(color.opacity(0.65)) }
      } else {
        shape.fill(Color.accentColor.opacity(0.05))
      }
    }
    .fixedSize(horizontal: true, vertical: false)
  }
}

private struct ProviderIslandDisplaySettings: View {
  let provider: Provider
  let reading: UsageReading?
  @Binding var side: SideConfiguration

  private let quotaWidth: CGFloat = 155
  private static let styleColumns = [GridItem(.adaptive(minimum: 105), spacing: 6)]
  private static let creditStyles = ChartStyle.allCases.filter { $0 != .sparkline }

  var body: some View {
    let options = quotaOptions
    let enabled = side.displayWindowIDs(reading: reading)
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 16) {
        Text(T("额度 / 模型")).frame(width: quotaWidth, alignment: .leading)
        Text(T("显示样式"))
      }
      .font(.caption).foregroundStyle(.secondary)
      ForEach(options) { option in
        let id = option.id
        let styles = side.isCredit(id) ? Self.creditStyles : ChartStyle.allCases
        let selection = side.styles(for: id)
        HStack(alignment: .top, spacing: 16) {
          SettingsChoiceTile(selected: enabled.contains(id)) {
            let current = side.windowIDs
            side.windowIDs = current.contains(id)
              ? current.filter { $0 != id } : current + [id]
          } content: {
            Text(UserFacingText.quotaTitle(option.title))
          }
          .frame(width: quotaWidth)
          .disabled(enabled == [id])
          LazyVGrid(columns: Self.styleColumns, spacing: 6) {
            ForEach(styles) { style in
              SettingsChoiceTile(selected: selection.contains(style)) {
                let current = side.styles(for: id)
                side.setStyles(current.contains(style)
                  ? current.filter { $0 != style } : current + [style], for: id)
              } content: {
                Text(T(style.title))
              }
              .disabled(selection == [style])
            }
          }
        }
      }
    }
  }

  private var quotaOptions: [QuotaWindow] {
    var options = reading?.windows ?? []
    if provider == .copilot {
      if reading?.copilotCredits != nil {
        options.append(QuotaWindow(id: SideConfiguration.copilotCreditsID, title: T("已用额度"), usedPercent: nil))
        if options.count == 1 { return options }
      }
      for index in options.indices where ["primary", "secondary"].contains(options[index].id) {
        let fallback = UsageParser.title(provider: .copilot, id: options[index].id, minutes: nil)
        if ["主要额度", "次要额度", "Session", "Weekly"].contains(options[index].title) {
          options[index].title = fallback
        }
      }
      if options.isEmpty && reading == nil {
        options = ["primary", "secondary"].map {
          QuotaWindow(id: $0, title: UsageParser.title(provider: .copilot, id: $0, minutes: nil), usedPercent: nil)
        }
      }
    } else if options.isEmpty {
      options = [QuotaWindow(id: "primary", title: T("主要额度"), usedPercent: nil),
                 QuotaWindow(id: "secondary", title: T("次要额度"), usedPercent: nil)]
    }
    if provider == .codex {
      options.append(QuotaWindow(id: SideConfiguration.codexCreditsID,
                                 title: T("额度"), usedPercent: nil))
    }
    for id in side.windowIDs where !options.contains(where: { $0.id == id }) {
      let name = provider == .copilot && ["primary", "secondary"].contains(id)
        ? UsageParser.title(provider: provider, id: id, minutes: nil) : id
      options.append(QuotaWindow(id: id, title: T("%@（暂无数据）", name), usedPercent: nil))
    }
    return options
  }
}

// Grouped provider detail layout adapted from CodexBar's PreferencesProviderDetailView (MIT).
struct ProviderDetailView: View {
  @ObservedObject var store: AppStore
  let provider: Provider

  var body: some View {
    let reading = store.readings[provider]
    let color = store.preferences.providerColor(provider)
    VStack(alignment: .leading, spacing: 24) {
      SettingsStatusContent(store: store)
      Surface {
        VStack(alignment: .leading, spacing: 12) {
          providerHeader(color: color)
          if let reading {
            Divider()
            LabeledContent(T("最近更新"), value: UserFacingText.dateTime(reading.updatedAt))
            LabeledContent(T("采集来源"), value: UserFacingText.source(reading.source))
            if let plan = reading.plan { LabeledContent(T("套餐"), value: plan) }
            if let account = reading.displayAccount { LabeledContent(T("账户"), value: account) }
          }
        }
      }

      SettingsSection(title: T("用量")) {
        if let reading, !reading.windows.isEmpty {
          ForEach(reading.windows) { window in
            usageRow(window, color: color)
          }
        } else if reading?.prepaidBalance == nil && reading?.credits == nil && reading?.copilotCredits == nil {
          Text(T(store.refreshingUsageProviders.contains(provider) ? "正在读取平台额度…" : "暂无额度数据"))
            .foregroundStyle(.secondary)
        }
        if provider == .codex {
          TimelineView(.periodic(from: .now, by: 60)) { timeline in
            if let credits = CodexResetCreditsPresentation(reading: reading, now: timeline.date) {
              CodexResetCreditsContent(presentation: credits)
            }
          }
        }
        if let credits = reading?.copilotCredits { CopilotCreditsRow(credits: credits) }
        if let credits = reading?.credits {
          if provider == .codex {
            CodexCreditBalanceContent(balance: credits, tint: color)
          } else {
            Text(T("可用积分 %@", credits.formatted()))
          }
        }
        if let balance = reading?.prepaidBalance {
          LabeledContent(T("预付余额"), value: balance.amount.formatted(.currency(code: balance.currencyCode)))
        }
      }

      SettingsSection(title: T("连接")) {
        if store.authorizingBrowserProvider == provider {
          HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(T("正在请求浏览器授权并刷新。若 macOS 显示钥匙串提示，请允许访问。"))
              .font(.caption).foregroundStyle(.secondary)
          }
        } else if provider == .qoder, store.refreshingUsageProviders.contains(provider),
          reading?.error == UsageParser.browserCookieKeychainError
        {
          Text(T("正在刷新额度，刷新结束后可重试授权。"))
            .font(.caption).foregroundStyle(.secondary)
        }
        if store.authorizingBrowserProvider != provider, reading?.error == nil, let result = store.browserChecks[provider] {
          Text(T(result)).font(.caption).foregroundStyle(.secondary)
        }
        if store.authorizingBrowserProvider != provider, let error = reading?.error {
          connectionError(error)
        }
        ProviderLoginHelp(provider: provider)
        ProviderConnectionControls(store: store, provider: provider)
          .id([provider.rawValue, store.preferences.cliPath])
      }

      SettingsSection(title: T("灵动岛")) {
        VStack(alignment: .leading, spacing: 8) {
          Toggle(T("显示平台图标"), isOn: side.showIcon)
          Toggle(T("显示平台名称"), isOn: side.showName)
          Toggle(T("弹窗中显示卡片"), isOn: Binding(
            get: { store.preferences.showsPopupCard(for: provider) },
            set: { store.preferences.setShowsPopupCard($0, for: provider) }))
        }
        HStack(spacing: 12) {
          Text(T("强调色"))
          Spacer(minLength: 0)
          ProviderColorControl(store: store, provider: provider)
            .fixedSize(horizontal: true, vertical: false)
        }
        if enabled.wrappedValue {
          ProviderIslandDisplaySettings(provider: provider, reading: reading, side: side)
            .id(provider)
        }
      }

      if reading?.copilotCredits == nil || reading?.windows.isEmpty == false {
        HistoryView(store: store, provider: provider)
      }
    }
  }

  private func providerHeader(color: Color) -> some View {
    HStack(spacing: 14) {
      ProviderIcon(provider: provider, size: 34, color: color)
      VStack(alignment: .leading, spacing: 4) {
        Text(provider.name).font(.headline)
        Text(T(provider.hint)).font(.caption).foregroundStyle(.secondary)
      }
      Spacer()
      Button(T("立即刷新")) {
        Task { await store.refreshProvider(provider) }
      }
      .settingsPointingHand()
      .disabled(store.refreshing || store.demoMode)
      Toggle(T("启用"), isOn: enabled)
        .toggleStyle(.switch)
        .controlSize(.small)
        .settingsPointingHand()
    }
  }

  private func usageRow(_ window: QuotaWindow, color: Color) -> some View {
    let title = UserFacingText.quotaTitle(window.title)
    let remaining = store.preferences.remaining
    let percent = window.percent(remaining: remaining)
    return VStack(alignment: .leading, spacing: 6) {
      LabeledContent(title) {
        if let percent {
          Text(T("%.0f%% %@", percent, T(remaining ? "剩余" : "已用")))
            .monospacedDigit()
        } else {
          Text("—").foregroundStyle(.secondary)
        }
      }
      if let percent {
        ProgressView(value: percent, total: 100)
          .tint(color)
          .accessibilityLabel(title)
      }
      ResetLabel(window: window, absolute: store.preferences.absoluteResetTime)
    }
    .padding(.vertical, 3)
  }

  @ViewBuilder
  private func connectionError(_ error: String) -> some View {
    if provider == .qoder,
      error == UsageParser.browserCookieKeychainError || error == UsageService.browserAuthorizationFailed
    {
      Text(T(error == UsageParser.browserCookieKeychainError
        ? "Qoder 需要浏览器授权。若 macOS 显示钥匙串提示，请允许访问。" : error))
        .font(.caption).foregroundStyle(.orange)
      KeychainRetryButton(store: store, provider: provider, title: T("授权并刷新 Qoder"))
    } else {
      Text(UserFacingText.value(error)).font(.caption).foregroundStyle(.orange)
    }
  }

  private var side: Binding<SideConfiguration> {
    Binding(
      get: { store.preferences.islandConfiguration(for: provider) },
      set: { store.preferences.setIslandConfiguration($0) })
  }

  private var enabled: Binding<Bool> {
    Binding(
      get: { store.preferences.enabled.contains(provider) },
      set: { value in
        if value {
          if !store.preferences.enabled.contains(provider) { store.preferences.enabled.append(provider) }
        } else {
          var preferences = store.preferences
          preferences.placeIslandProvider(provider, on: nil)
          preferences.enabled.removeAll { $0 == provider }
          store.preferences = preferences
        }
        store.schedule(immediate: true)
      })
  }
}

private struct ProviderColorControl: View {
  @ObservedObject var store: AppStore
  let provider: Provider
  @State private var draft = ""

  var body: some View {
    HStack(spacing: 8) {
      TextField(T("强调色"), text: Binding(
        get: { draft.isEmpty ? store.preferences.colorHex(for: provider) : draft },
        set: { draft = $0 }
      ))
      .textFieldStyle(.roundedBorder)
      .font(.system(size: 11, design: .monospaced))
      .frame(width: 92)
      .onSubmit(applyDraft)
      .onChange(of: draft) { _, value in
        if Self.isValidHex(value) { applyDraft() }
      }
      ColorPicker(
        T("强调色"), selection: Binding(
          get: { store.preferences.providerColor(provider) },
          set: { update(color: $0.hexString) }
        ), supportsOpacity: false
      )
      .labelsHidden()
      .frame(width: 42)
      .settingsPointingHand()
      .help(T("设置提供商强调色"))
      Button(T("默认")) {
        update(color: provider.defaultColorHex)
      }
      .buttonStyle(.bordered)
      .controlSize(.small)
      .disabled(store.preferences.colorHex(for: provider) == provider.defaultColorHex)
      .settingsPointingHand()
      .help(T("恢复提供商默认配色"))
    }
    .onAppear { draft = store.preferences.colorHex(for: provider) }
    .onChange(of: provider) { _, newProvider in
      draft = store.preferences.colorHex(for: newProvider)
    }
    .onChange(of: store.preferences.colorHex(for: provider)) { _, value in
      if !Self.isValidHex(draft) || draft.isEmpty { draft = value }
    }
  }

  private func applyDraft() {
    guard Self.isValidHex(draft) else {
      draft = store.preferences.colorHex(for: provider)
      return
    }
    update(color: draft)
  }
  private func update(color: String) {
    var preferences = store.preferences
    preferences.setColorHex(color, for: provider)
    store.preferences = preferences
    draft = preferences.colorHex(for: provider)
  }
  private static func isValidHex(_ value: String) -> Bool {
    let digits = value.trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: "#", with: "")
    return digits.count == 6 && digits.allSatisfy(\.isHexDigit)
  }
}

struct GeneralSettingsView: View {
  @ObservedObject var store: AppStore
  @AppStorage("interfaceLanguage") private var interfaceLanguage = InterfaceLanguage.chinese.rawValue
  @State private var loginEnabled = false
  @State private var loginStatusLoaded = false
  // Keep the untranslated key in state so changing the interface language can
  // re-render a message that was produced before the switch.
  @State private var loginMessageKey: String?
  @State private var confirmRestoreDefault = false
  var body: some View {
    VStack(spacing: 20) {
      SettingsSection(title: T("界面语言")) {
        LazyVGrid(columns: settingsTileColumns, spacing: 6) {
          ForEach(InterfaceLanguage.allCases) { language in
            TileChoice(selection: $interfaceLanguage, value: language.rawValue) {
              Text(language.title)
            }
          }
        }
      }
      SettingsSection(title: T("外观皮肤")) {
        LazyVGrid(columns: settingsTileColumns, spacing: 6) {
          ForEach(AppAppearance.allCases) { appearance in
            TileChoice(selection: $store.preferences.appearance, value: appearance) {
              Text(T(appearance.rawValue))
            }
          }
        }
        Text(T("切换设置窗口与弹窗的日间、夜间或跟随系统外观，灵动岛始终保持黑色。"))
          .font(.caption).foregroundStyle(.secondary)
      }
      SettingsSection(title: T("启动与入口")) {
        Toggle(T("登录时启动"), isOn: Binding(get: { loginEnabled }, set: setLogin))
          .disabled(!loginStatusLoaded)
        if let loginMessageKey {
          Text(T(loginMessageKey)).font(.caption).foregroundStyle(.orange)
        }
        Divider()
        Toggle(T("启动时打开设置"), isOn: $store.preferences.openDashboardOnLaunch)
        Divider()
        Toggle(T("在菜单栏显示图标"), isOn: $store.preferences.showMenuBarIcon)
          .disabled(!store.preferences.isIslandVisible)
      }
      RefreshSettingsView(store: store)
      SettingsSection(title: T("网络测试")) {
        Toggle(T("检测百度"), isOn: $store.preferences.checkBaidu)
        Divider()
        Toggle(T("检测谷歌"), isOn: $store.preferences.checkGoogle)
        Text(T("刷新额度时检测网络。灵动岛顶部的红线从中间向外渐隐，左半段表示百度不通，右半段表示谷歌不通。"))
          .font(.caption).foregroundStyle(.secondary)
      }
      SettingsSection(title: T("额度提醒")) {
        Toggle(T("低额度时改变显示样式的颜色"), isOn: $store.preferences.alerts)
        Divider()
        SettingsRulerControl(
          title: "橙色提醒", value: $store.preferences.warningPercent, range: 5...50,
          resetValue: 20, percentage: true)
        SettingsRulerControl(
          title: "红色提醒", value: $store.preferences.criticalPercent,
          range: 1...50, resetValue: 5, percentage: true)

      }
      SettingsSection(title: T("重置")) {
        HStack {
          Text(T("将所有设置恢复为默认配置，不会清除已保存的历史记录与账号登录状态。"))
            .font(.caption)
            .foregroundStyle(.secondary)
          Spacer(minLength: 12)
          Button(T("恢复默认配置"), role: .destructive) {
            confirmRestoreDefault = true
          }
          .buttonStyle(.bordered)
          .settingsPointingHand()
        }
      }
    }.font(.system(size: 12))
      .alert(T("恢复默认配置"), isPresented: $confirmRestoreDefault) {
        Button(T("取消"), role: .cancel) {}
        Button(T("确认恢复"), role: .destructive) {
          store.restoreDefaultPreferences()
        }
      } message: {
        Text(T("确定要将所有设置恢复为默认配置吗？"))
      }
      .task {
        guard !loginStatusLoaded else { return }
        // This XPC request must not run in a view initializer or on the UI thread.
        let status = await Task.detached(priority: .utility) {
          SMAppService.mainApp.status.rawValue
        }.value
        loginEnabled = status == SMAppService.Status.enabled.rawValue
        loginStatusLoaded = true
      }
  }
  private func setLogin(_ enabled: Bool) {
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      loginEnabled = SMAppService.mainApp.status == .enabled
      loginMessageKey =
        SMAppService.mainApp.status == .requiresApproval ? "请在系统设置 → 通用 → 登录项中允许启动。" : nil
    } catch {
      loginMessageKey = "启动项设置失败。请先将 App 移到「应用程序」后重试。"
      loginEnabled = SMAppService.mainApp.status == .enabled
    }
  }
}

struct NotificationSettingsView: View {
  @ObservedObject var store: AppStore

  var body: some View {
    VStack(spacing: 22) {
      SettingsSection(title: T("提醒")) {
        Toggle(T("系统通知"), isOn: Binding(
          get: { store.preferences.notifications },
          set: { enabled in
            if enabled {
              Task { await store.requestNotifications() }
            } else {
              store.preferences.notifications = false
            }
          }))
          .disabled(store.requestingNotificationPermission)
        Divider()
        VStack(alignment: .leading, spacing: 11) {
          SettingsOptionGroup(title: T("通知时机")) {
            TileChoice(selection: $store.preferences.notificationTiming, value: .always) {
              Text(T("始终通知"))
            }
            TileChoice(selection: $store.preferences.notificationTiming, value: .unfocused) {
              Text(T("仅在后台时通知"))
            }
          }
          Divider()
          notificationSwitch("登录凭据过期", detail: "提供商需要重新登录时，发送一次通知。",
            isOn: $store.preferences.notifyLoginExpiry)
          Divider()
          notificationSwitch("配额耗尽与恢复", detail: "5 小时会话额度耗尽或恢复时提醒。",
            isOn: $store.preferences.notifySessionDepletion)
          Divider()
          notificationSwitch("阈值预警", detail: "剩余额度进入更高告警级别时提醒。",
            isOn: $store.preferences.notifyLowQuota)
          Divider()
          notificationSwitch("预测性节奏预警", detail: "Codex 或 Claude 的会话或每周额度可能在重置前耗尽时提醒。",
            isOn: $store.preferences.notifyPace)
          Divider()
          notificationSwitch("额度重置通知", detail: "额度重置时通知对应的提供商和额度。",
            isOn: $store.preferences.notifyQuotaReset)
          Divider()
          notificationSwitch("Codex 限额重置卡到期提醒", detail: "刷新时检查到期前 1 天和 1 小时两个提醒时段。",
            isOn: $store.preferences.notifyCodexResetCreditExpiry)
          Divider()
          notificationSwitch("Codex 每周额度重置前提醒", detail: "周额度仍有剩余时，在重置前提醒。",
            isOn: $store.preferences.notifyUpcomingCodexReset)
          Divider()
          thresholdSettings("会话", thresholds: $store.preferences.sessionNotificationThresholds)
            .disabled(!store.preferences.notifyLowQuota)
          thresholdSettings("每周", thresholds: $store.preferences.weeklyNotificationThresholds)
            .disabled(!store.preferences.notifyLowQuota)
          Divider()
          Toggle(T("播放通知声音"), isOn: $store.preferences.notificationSound)
        }
        .disabled(!store.preferences.notifications)
        Divider()
        Toggle(T("显示屏幕文字提醒"), isOn: $store.preferences.notificationScreenText)
          .disabled(!store.preferences.notifications)
      }
      SettingsSection(title: T("庆祝")) {
        SettingsOptionGroup(title: T("重置时播放彩带")) {
          ForEach(ResetCelebration.allCases) { scope in
            TileChoice(selection: Binding(
              get: { store.preferences.celebrateReset ? store.preferences.resetCelebration : .off },
              set: {
                store.preferences.celebrateReset = $0 != .off
                store.preferences.resetCelebration = $0
              }), value: scope) {
              Text(T(scope.rawValue))
            }
          }
        }
        Button(T("预览全屏彩带")) { AppDelegate.shared?.showConfetti() }
          .buttonStyle(.bordered)
          .settingsPointingHand()
      }
    }
  }

  private func notificationSwitch(_ title: String, detail: String, isOn: Binding<Bool>) -> some View {
    Toggle(isOn: isOn) {
      VStack(alignment: .leading, spacing: 3) {
        Text(T(title))
        Text(T(detail)).font(.caption).foregroundStyle(.secondary)
      }
    }
  }

  private func thresholdSettings(_ title: String, thresholds: Binding<QuotaNotificationThresholds>) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Toggle(T(title), isOn: thresholds.enabled)
      HStack(spacing: 8) {
        Text(T("警告"))
        TextField(T("警告"), value: thresholds.warning, format: .number)
          .frame(width: 54)
        Text("%")
        Text(T("严重"))
        TextField(T("严重"), value: thresholds.critical, format: .number)
          .frame(width: 54)
        Text("%")
      }
      .textFieldStyle(.roundedBorder)
      .disabled(!thresholds.wrappedValue.enabled)
    }
  }
}

private struct RefreshSettingsView: View {
  @ObservedObject var store: AppStore

  var body: some View {
    SettingsSection(title: T("刷新间隔")) {
      LazyVGrid(columns: settingsTileColumns, spacing: 6) {
        ForEach(RefreshCadence.allCases, id: \.rawValue) { cadence in
          TileChoice(selection: $store.preferences.refreshMinutes, value: cadence.rawValue) {
            Text(cadenceTitle(cadence))
          }
        }
      }
      Divider()
      Toggle(T("打开菜单或灵动岛详情时刷新"), isOn: $store.preferences.refreshOnOpen)
        .disabled(store.preferences.refreshMinutes == RefreshCadence.manual.rawValue)
      Divider()
      SettingsOptionGroup(title: T("低功耗模式")) {
        TileChoice(selection: $store.preferences.lowPowerMode, value: RefreshLowPowerMode.off) {
          Text(T("关闭"))
        }
        TileChoice(selection: $store.preferences.lowPowerMode, value: RefreshLowPowerMode.on) {
          Text(T("开启"))
        }
        TileChoice(selection: $store.preferences.lowPowerMode, value: RefreshLowPowerMode.automatic) {
          Text(T("跟随系统"))
        }
      }
      Text(T("低功耗模式下每 30 分钟自动刷新一次，暂停打开时刷新和活动检测，仍可随时手动刷新。"))
        .font(.caption).foregroundStyle(.secondary)
    }
  }

  private func cadenceTitle(_ cadence: RefreshCadence) -> String {
    switch cadence {
    case .manual: T("仅手动")
    case .adaptive: T("自适应")
    case .agentAware: T("感知活动")
    default: T("%@ 分钟", String(cadence.rawValue))
    }
  }
}

struct DebugSettingsView: View {
  @ObservedObject var store: AppStore
  @State private var sendingPreview = false
  @State private var previewStatus: String?
  @State private var defaultConfigStatus: String?

  @MainActor
  private func previewNotification() async {
    defer { sendingPreview = false }
    let center = UNUserNotificationCenter.current()
    do {
      guard try await center.requestAuthorization(options: [.alert, .sound]) else {
        previewStatus = T("通知未获授权，可在系统设置 → 通知中开启。")
        return
      }
      let content = UNMutableNotificationContent()
      content.title = T("IsLandToken 通知预览")
      content.body = T("这是一条测试通知，不会改变你的额度或提醒设置。")
      if store.preferences.notificationSound { content.sound = .default }
      try await center.add(UNNotificationRequest(
        identifier: "islandtoken-quota-preview", content: content, trigger: nil))
      previewStatus = T("测试通知已发送。")
    } catch {
      previewStatus = T("测试通知发送失败：%@", error.localizedDescription)
    }
  }


  var body: some View {
    VStack(spacing: 22) {
      SettingsSection(title: T("通知")) {
        HStack(spacing: 12) {
          Button(T("预览屏幕文字提醒")) { AppDelegate.shared?.previewNotificationBanner() }
            .settingsPointingHand()
          Button(T("预览通知提醒")) {
            sendingPreview = true
            previewStatus = nil
            Task { await previewNotification() }
          }
          .disabled(sendingPreview)
          .settingsPointingHand()
          Button(T("打开更新提示页面")) { AppDelegate.shared?.previewUpdateNotice() }
            .settingsPointingHand()
        }
        .buttonStyle(.bordered)
        if let previewStatus {
          Text(previewStatus).font(.caption).foregroundStyle(.secondary)
        }
      }
      SettingsSection(title: T("默认配置")) {
        Toggle(T("配置默认配置"), isOn: Binding(
          get: { store.usingDefaultPreferences },
          set: { store.setUseDefaultPreferences($0) }))
        Divider()
        HStack(spacing: 12) {
          Button(T("保存默认配置")) {
            store.saveCurrentAsDefaultPreferences()
            defaultConfigStatus = T("已保存为默认配置。")
          }
          .buttonStyle(.bordered)
          .settingsPointingHand()
          if let defaultConfigStatus {
            Text(defaultConfigStatus).font(.caption).foregroundStyle(.secondary)
          }
        }
        Text(T("开启时加载默认配置；点击「保存默认配置」可将当前配置保存为默认配置，软件首次安装时会自动加载。"))
          .font(.caption).foregroundStyle(.secondary)
      }
      SettingsSection(title: T("网络测试预览")) {
        Toggle(T("百度不通（顶部左半段）"), isOn: previewBinding(.baidu))
        Divider()
        Toggle(T("谷歌不通（顶部右半段）"), isOn: previewBinding(.google))
        Text(T("可同时开启。关闭两项或离开调试页后恢复实际检测状态。"))
          .font(.caption).foregroundStyle(.secondary)
      }
      SettingsSection(title: T("演示预览")) {
        Toggle(T("使用默认数据预览样式"), isOn: Binding(
          get: { store.demoData == .defaults }, set: { store.setDemo($0, data: .defaults) }))
        Divider()
        Toggle(T("使用演示数据预览样式"), isOn: Binding(
          get: { store.demoData == .preset }, set: { store.setDemo($0) }))
        Divider()
        SettingsOptionGroup(title: T("演示剩余额度")) {
          ForEach(DemoPreset.allCases) { preset in
            TileChoice(selection: Binding(
              get: { store.demoPreset }, set: { store.setDemoPreset($0) }), value: preset) {
              Text(T(preset.rawValue))
            }
          }
        }
        .disabled(store.demoData == .defaults)
      }
    }
    .onDisappear { store.previewFailures = [] }
  }

  private func previewBinding(_ target: ConnectivityTarget) -> Binding<Bool> {
    Binding(
      get: { store.previewFailures.contains(target) },
      set: { enabled in
        if enabled {
          store.previewFailures.insert(target)
        } else {
          store.previewFailures.remove(target)
        }
      })
  }
}

struct AboutSettingsView: View {
  @ObservedObject var store: AppStore
  @AppStorage("interfaceLanguage") private var interfaceLanguage = InterfaceLanguage.chinese.rawValue

  var body: some View {
    VStack(spacing: 20) {
      Surface {
        VStack(spacing: 7) {
          IslandIcon(size: 72)
          Text("IsLandToken").font(.title2.weight(.semibold))
          Text(T("版本 %@", AppUpdater.displayVersion))
            .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
          Text("macOS 14+").font(.caption).foregroundStyle(.secondary)
          if let version = AboutResources.cliVersion {
            Text("CodexBar CLI " + version)
              .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
          }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
      }
      UpdateSettingsView()
      SettingsSection(title: T("当前版本更新内容")) {
        Text(AboutResources.releaseNotes(for: interfaceLanguage))
          .font(.callout)
          .textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      SettingsSection(title: T("链接")) {
        VStack(spacing: 10) {
          projectLink("GitHub", icon: "chevron.left.forwardslash.chevron.right", url: projectURL)
          Divider()
          projectLink(T("问题反馈"), icon: "bubble.left", url: projectURL.appendingPathComponent("issues"))
          Divider()
          projectLink(T("致谢与许可证"), icon: "heart",
            url: URL(string: "https://github.com/steipete/CodexBar/blob/v0.88.3/LICENSE")!)
        }
      }
      if AppUpdater.isLocalBuild {
        SettingsSection(title: T("调试")) {
          Toggle(T("显示调试菜单"), isOn: Binding(
            get: { store.preferences.debugMenuEnabled },
            set: { enabled in
              store.preferences.debugMenuEnabled = enabled
              if !enabled, store.demoMode { store.setDemo(false) }
            }))
        }
      }
    }
    .font(.system(size: 12))
  }

  private var projectURL: URL { URL(string: "https://github.com/\(AppUpdater.repository)")! }

  private func projectLink(_ title: String, icon: String, url: URL) -> some View {
    Link(destination: url) {
      HStack {
        Image(systemName: icon).frame(width: 18).foregroundStyle(.secondary)
        Text(title).foregroundStyle(.primary)
        Spacer()
        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .settingsPointingHand()
  }
}

private enum AboutResources {
  static let cliVersion = text("CodexBar-version", fileExtension: "txt", bundle: .main)
  private static let englishNotes = text(
    "current-release-notes-en", fileExtension: "md", bundle: AppResourceBundle.bundle)
  private static let chineseNotes = text(
    "current-release-notes-zh", fileExtension: "md", bundle: AppResourceBundle.bundle)

  static func releaseNotes(for language: String) -> String {
    let notes = language == InterfaceLanguage.english.rawValue ? englishNotes : chineseNotes
    return notes ?? T("暂无当前版本更新内容。")
  }

  private static func text(_ name: String, fileExtension: String, bundle: Bundle) -> String? {
    guard let url = bundle.url(forResource: name, withExtension: fileExtension),
      let text = try? String(contentsOf: url, encoding: .utf8)
    else { return nil }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

struct SettingsSwitchStyle: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: 12) {
      configuration.label
        .accessibilityHidden(true)
      Spacer(minLength: 0)
      Toggle(isOn: configuration.$isOn) { configuration.label }
        .labelsHidden()
        .toggleStyle(.switch)
        .fixedSize()
        .settingsPointingHand()
    }
  }
}

extension View {
  func settingsPointingHand() -> some View {
    modifier(SettingsPointingHand())
  }
}

private struct SettingsPointingHand: ViewModifier {
  @Environment(\.isEnabled) private var isEnabled
  @State private var hovering = false

  func body(content: Content) -> some View {
    if #available(macOS 15, *) {
      content.pointerStyle(isEnabled ? .link : nil)
    } else {
      content
        .onHover { inside in
          hovering = inside
          updateCursor()
        }
        .onChange(of: isEnabled) { _, _ in
          if hovering { updateCursor() }
        }
        .onDisappear {
          if hovering { restoreCursor() }
        }
    }
  }

  private func updateCursor() {
    if hovering && isEnabled {
      NSCursor.pointingHand.set()
    } else {
      restoreCursor()
    }
  }

  private func restoreCursor() {
    if NSCursor.current == .pointingHand { NSCursor.arrow.set() }
  }
}

struct TileChoice<Value: Hashable, Content: View>: View {
  @Binding var selection: Value
  let value: Value
  @ViewBuilder var content: () -> Content
  var body: some View {
    SettingsChoiceTile(selected: selection == value) {
      selection = value
    } content: {
      content()
    }
  }
}

private struct SettingsChoiceTile<Content: View>: View {
  let selected: Bool
  let action: () -> Void
  @ViewBuilder var content: () -> Content
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let accent = Color(nsColor: .controlAccentColor)
    Button(action: action) {
      content().choiceTileAppearance(
        selected: selected, tint: accent, isEnabled: isEnabled, colorScheme: colorScheme)
    }
    .buttonStyle(.plain)
    .settingsPointingHand()
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

private extension View {
  func choiceTileAppearance(
    selected: Bool, tint: Color, isEnabled: Bool = true, colorScheme: ColorScheme = .dark
  ) -> some View {
    let background: Color =
      selected ? tint.opacity(0.22) : Color.primary.opacity(isEnabled ? 0.04 : 0.025)
    let borderColors: [Color] =
      selected
      ? [tint.opacity(0.85), tint.opacity(0.45)]
      : [Color.white.opacity(colorScheme == .light ? 0.45 : 0.24), Color.primary.opacity(0.08)]
    return multilineTextAlignment(.center)
      // Side settings use a smaller surrounding text style for their helper
      // copy. Keep every selectable tile at the shared Settings control size.
      .font(.system(size: 12, weight: selected ? .medium : .regular))
      .foregroundStyle(selected ? Color.primary : Color.primary)
      .frame(maxWidth: .infinity, minHeight: 30)
      .padding(5)
      .background(
        background,
        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .strokeBorder(
            LinearGradient(
              colors: borderColors,
              startPoint: .topLeading,
              endPoint: .bottomTrailing),
            lineWidth: selected ? 1 : 0.65)
      )
  }
}

/// Shared card structure keeps setting categories visually consistent.
struct SettingsSection<Content: View>: View {
  let title: String
  @ViewBuilder var content: () -> Content
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.headline)
        .accessibilityAddTraits(.isHeader)
        .padding(.leading, 12)
      VStack(alignment: .leading, spacing: 11) {
        content()
      }
      .font(.system(size: 13))
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(12)
      .background {
        shape
          .fill(.regularMaterial)
          .overlay {
            shape.fill(
              LinearGradient(
                colors: [
                  Color.white.opacity(colorScheme == .dark ? 0.08 : 0.42),
                  Color.clear,
                ],
                startPoint: .top,
                endPoint: .bottom))
          }
      }
      .overlay {
        shape
          .strokeBorder(
            LinearGradient(
              colors: colorScheme == .dark
                ? [Color.white.opacity(0.22), Color.white.opacity(0.06)]
                : [Color.white.opacity(0.75), Color.black.opacity(0.09)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing),
            lineWidth: 0.85)
          .allowsHitTesting(false)
      }
      .shadow(
        color: Color.black.opacity(colorScheme == .dark ? 0.20 : 0.05),
        radius: 6, y: 2)
    }
  }
}

struct SettingsOptionGroup<Options: View>: View {
  let title: String
  @ViewBuilder var options: () -> Options

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.caption).foregroundStyle(.secondary)
      LazyVGrid(columns: settingsTileColumns, spacing: 6, content: options)
    }
  }
}

private struct SettingsRulerControl: View {
  let title: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  var resetValue: Double = 0
  var percentage = false

  private var sliderValue: Binding<Double> {
    Binding(
      get: { (value - range.lowerBound) / (range.upperBound - range.lowerBound) },
      set: { value = (range.lowerBound + $0 * (range.upperBound - range.lowerBound)).rounded() })
  }

  var body: some View {
    HStack(spacing: 12) {
      Text(T(title)).frame(width: 76, alignment: .leading)
      VStack(spacing: 0) {
        Slider(value: sliderValue, in: 0...1)
          .settingsPointingHand()
          .accessibilityLabel(T(title))
        HStack(spacing: 0) {
          ForEach(0..<21) { index in
            Rectangle().fill(.secondary.opacity(0.4)).frame(width: 1, height: index % 5 == 0 ? 6 : 3)
            if index < 20 { Spacer(minLength: 0) }
          }
        }
        .padding(.horizontal, 8)
        .accessibilityHidden(true)
      }
      Text(percentage ? T("剩余 %d%%", Int(value)) : "\(Int(value)) pt")
        .monospacedDigit().frame(width: 90, alignment: .trailing)
      Stepper(T(title), value: $value, in: range, step: 1)
        .labelsHidden()
        .settingsPointingHand()
        .accessibilityLabel(T(title))
      Button(T("重置")) { value = min(range.upperBound, max(range.lowerBound, resetValue)) }
        .settingsPointingHand()
    }
  }

}

struct KeychainRetryButton: View {
  @ObservedObject var store: AppStore
  let provider: Provider?
  let title: String
  @State private var confirming = false

  var body: some View {
    Button(title) { confirming = true }
      .settingsPointingHand()
      .disabled(store.demoMode || store.refreshing || store.checkingClaude)
      .alert(T("重新授权 %@？", provider?.name ?? "Claude Code"), isPresented: $confirming) {
        Button(T("取消"), role: .cancel) {}
        Button(T("继续")) {
          Task {
            if let provider {
              await store.refreshProvider(provider, authorizeBrowserCookies: true)
            } else {
              await store.verifyClaude()
            }
          }
        }
      } message: {
        Text(provider == nil
          ? T("将验证能否读取 Claude Code 的钥匙串凭据。已允许访问时，macOS 可能不会再次弹窗。")
          : T("将通过 CodexBar 重新导入该提供商的浏览器登录状态并刷新额度。已允许访问或无需钥匙串时，macOS 可能不会弹窗。"))
      }
  }
}

struct PermissionSettingsView: View {
  @ObservedObject var store: AppStore
  @AppStorage("providerBrowser") private var browser = ProviderBrowser.chrome
  @State private var browsers: [Provider] = []
  @State private var unavailable = false

  var body: some View {
    SettingsSection(title: T("浏览器")) {
      LazyVGrid(columns: settingsTileColumns, spacing: 6) {
        ForEach(ProviderBrowser.allCases, id: \.self) { option in
          TileChoice(selection: $browser, value: option) { Text(option.rawValue) }
        }
      }
      Text(T("用于打开提供商登录页和用量页。自动采集支持的浏览器由各提供商决定。"))
        .font(.caption).foregroundStyle(.secondary)
      if browser.application == nil {
        Text(T("未找到 %@，请安装或选择其他浏览器。", browser.rawValue))
          .font(.caption).foregroundStyle(.orange)
      }
    }
    SettingsSection(title: T("钥匙串权限")) {
      Text(T("显示本次运行的验证结果。浏览器验证仅反映登录状态导入和额度刷新结果，不代表永久授权。"))
        .font(.caption).foregroundStyle(.secondary)
      if store.demoMode {
        Text(T("请退出演示模式后再授权。")).font(.caption)
      } else if store.refreshing && store.authorizingBrowserProvider == nil {
        Text(T("正在刷新额度，刷新结束后可重试授权。")).font(.caption)
      }
      row("Claude Code", status: store.checkingClaude ? "正在验证…" : store.claudeCheck ?? "尚未验证", provider: nil)
      ForEach(browsers, id: \.self) { provider in
        Divider()
        row(T("%@ · 浏览器", provider.name), status: store.browserStatus(provider), provider: provider)
      }
      if unavailable {
        Text(T("部分浏览器授权选项不可用，请检查 CodexBar 和提供商配置。"))
          .font(.caption).foregroundStyle(.orange)
      }
    }
    .task(id: [store.preferences.cliPath] + store.preferences.providersToFetch.map(\.rawValue)) {
      let settings = store.preferences
      var supported: [String: Set<String>] = [:]
      var result: [Provider] = []
      var failed = false
      for provider in settings.providersToFetch {
        guard !Task.isCancelled else { return }
        guard let cli = UsageService.resolveCLI(custom: settings.cliPath) else {
          failed = true
          continue
        }
        do {
          if supported[cli] == nil {
            supported[cli] = try await ProviderConnection.browserProviders(cli: cli)
          }
          guard supported[cli]?.contains(provider.rawValue) == true,
                try ProviderConnection.cookieMode(for: provider) == "auto" else { continue }
          result.append(provider)
        } catch {
          failed = true
          supported[cli] = supported[cli] ?? []
        }
      }
      guard !Task.isCancelled else { return }
      browsers = result
      unavailable = failed
    }
  }

  private func row(_ name: String, status: String, provider: Provider?) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 3) {
        Text(name)
        Text(T(status)).font(.caption).foregroundStyle(.secondary)
        if let provider { ProviderLoginHelp(provider: provider) }
      }
      Spacer()
      KeychainRetryButton(store: store, provider: provider, title: T("重新授权"))
    }
  }
}

private enum ProviderBrowser: String, CaseIterable {
  case edge = "Edge"
  case chrome = "Chrome"
  case safari = "Safari"

  var application: URL? {
    let identifier = switch self {
    case .edge: "com.microsoft.edgemac"
    case .chrome: "com.google.Chrome"
    case .safari: "com.apple.Safari"
    }
    return NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
  }
}

private struct ProviderLoginHelp: View {
  let provider: Provider

  var body: some View {
    if provider.dashboard != nil {
      VStack(alignment: .leading, spacing: 6) {
        if provider == .workbuddy {
          Text(T("自动模式只检查 Chrome 的 WorkBuddy 网页登录。请登录后返回此处重试，桌面客户端登录无法替代。"))
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        ProviderBrowserButton(provider: provider)
          .settingsPointingHand()
      }
    }
  }
}

struct ProviderBrowserButton: View {
  let provider: Provider
  var menuItem = false
  @AppStorage("providerBrowser") private var browser = ProviderBrowser.chrome

  var body: some View {
    if let destination = provider.dashboard {
      Button(menuItem ? T("打开平台用量页") : T("用 %@ 打开 %@", browser.rawValue, provider.name)) {
        open(destination)
      }
    }
  }

  private func open(_ destination: URL) {
      guard let application = browser.application else {
        showError(T("未找到 %@，请安装或选择其他浏览器。", browser.rawValue))
        return
      }
      NSWorkspace.shared.open([destination], withApplicationAt: application, configuration: .init()) { _, error in
        if error != nil {
          DispatchQueue.main.async { showError(T("无法使用 %@ 打开网页。", browser.rawValue)) }
        }
      }
  }

  private func showError(_ message: String) {
    let alert = NSAlert()
    alert.messageText = message
    alert.runModal()
  }
}
