import IslandCore
import ServiceManagement
import SwiftUI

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
        VStack(alignment: .leading, spacing: 8) {
          Text(T("显示器")).font(.caption).foregroundStyle(.secondary)
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 6)], spacing: 6) {
            TileChoice(selection: $store.preferences.screenID, value: "auto") {
              Text(T("自动 · 优先刘海屏"))
            }
            ForEach(NSScreen.screens, id: \.displayID) { screen in
              TileChoice(selection: $store.preferences.screenID, value: String(screen.displayID)) {
                Text(screen.localizedName)
              }
            }
            if store.preferences.screenID != "auto"
              && !NSScreen.screens.contains(where: {
                String($0.displayID) == store.preferences.screenID
              })
            {
              TileChoice(
                selection: $store.preferences.screenID, value: store.preferences.screenID
              ) { Text(T("已断开 · 自动回退")) }
            }
          }
        }
        SettingsRulerControl(title: "顶部偏移", value: $store.preferences.verticalOffset, range: 0...80)
        SettingsRulerControl(title: "水平偏移", value: $store.preferences.horizontalOffset, range: -1000...1000)
        Text(T("水平偏移负值向左、正值向右，靠近屏幕边缘时自动限位。"))
          .font(.caption).foregroundStyle(.secondary)
        Text(T("无刘海屏也可使用。若与菜单栏内容重叠，可增加顶部偏移；拔出指定显示器后会自动回退。")).font(.caption).foregroundStyle(
          .secondary)
      }
      SettingsSection(title: T("点击与悬停")) {
        VStack(alignment: .leading, spacing: 8) {
          Text(T("详情显示方式")).font(.caption).foregroundStyle(.secondary)
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 6)], spacing: 6) {
            ForEach(DetailInteraction.allCases) { option in
              TileChoice(selection: $store.preferences.detailInteraction, value: option) {
                Text(T(option.title))
              }
            }
          }
        }
        Text(T("详情显示方式三选一。选择不显示详情时仍可悬停查看图标和百分号。菜单栏入口可在通用设置中配置。")).font(.caption).foregroundStyle(
          .secondary)
      }
      SettingsSection(title: T("额度与重置时间")) {
        VStack(alignment: .leading, spacing: 8) {
          Text(T("额度显示方式")).font(.caption).foregroundStyle(.secondary)
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 6)], spacing: 6) {
            TileChoice(selection: $store.preferences.remaining, value: false) {
              Text(T("使用额度"))
            }
            TileChoice(selection: $store.preferences.remaining, value: true) {
              Text(T("剩余额度"))
            }
          }
        }
        VStack(alignment: .leading, spacing: 8) {
          Text(T("重置时间显示方式")).font(.caption).foregroundStyle(.secondary)
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 6)], spacing: 6) {
            TileChoice(selection: $store.preferences.absoluteResetTime, value: false) {
              Text(T("倒计时"))
            }
            TileChoice(selection: $store.preferences.absoluteResetTime, value: true) {
              Text(T("日期与时间"))
            }
          }
        }
        Text(T("完整时间按 Mac 当前时区显示，例如 重置于 09月09日 18:30。未提供重置时间的平台仍显示原提示。")).font(.caption)
          .foregroundStyle(.secondary)
      }
      SettingsSection(title: T("刷新动画")) {
        VStack(alignment: .leading, spacing: 8) {
          Text(T("刷新动画")).font(.caption).foregroundStyle(.secondary)
          LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(minimum: 105), spacing: 6), count: 5),
            spacing: 6
          ) {
            ForEach(RefreshAnimationStyle.allCases) { style in
              refreshAnimationChoice(style)
            }
          }
        }
        Text(T("刷新时只能启用一种动画；发光闪烁只作用于灵动岛下方和两侧边框。")).font(.caption).foregroundStyle(.secondary)
      }
      SettingsSection(title: T("音乐旋律动画")) {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 6)], spacing: 6) {
          ForEach(MusicWaveStyle.allCases) { style in
            TileChoice(selection: $store.preferences.musicWaveStyle, value: style) {
              Text(T(style.displayName))
            }
          }
        }
        Text(T("授权系统音频后，动画会随音乐的强弱和频段变化。开启系统「减少动态效果」时显示静态画面。")).font(.caption).foregroundStyle(.secondary)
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
            providerChip(provider)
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
                }, previewColor: store.preferences.providerColor(provider)))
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
                .background {
                  IslandProviderLayoutRegion(role: .source(provider, click: {
                    store.preferences.placeIslandProvider(provider, on: nil)
                  }, previewColor: store.preferences.providerColor(provider)))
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

private let providerOptionColumns = [GridItem(.adaptive(minimum: 105), spacing: 6)]

private struct ProviderIslandDisplaySettings: View {
  @ObservedObject var store: AppStore
  let provider: Provider

  let side: Binding<SideConfiguration>

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 8) {
        Text(T("额度 / 模型")).font(.caption).foregroundStyle(.secondary)
        LazyVGrid(columns: providerOptionColumns, spacing: 6) {
          ForEach(quotaOptions) { option in
            MultiTileChoice(
              selected: side.wrappedValue.windowIDs.contains(option.id),
              disabled: side.wrappedValue.windowIDs.count == 1 && side.wrappedValue.windowIDs.contains(option.id),
              tint: store.preferences.providerColor(provider)
            ) {
              if side.wrappedValue.windowIDs.contains(option.id) {
                side.wrappedValue.windowIDs.removeAll { $0 == option.id }
              } else {
                side.wrappedValue.windowIDs.append(option.id)
              }
            } content: {
              Text(T(option.title))
            }
          }
        }
      }
      Text(T("显示样式")).font(.caption).foregroundStyle(.secondary)
      LazyVGrid(columns: providerOptionColumns, spacing: 6) {
        ForEach(ChartStyle.allCases) { style in
          MultiTileChoice(
            selected: side.wrappedValue.styles.contains(style),
            disabled: side.wrappedValue.styles == [style],
            tint: store.preferences.providerColor(provider)
          ) {
            let selection = side.wrappedValue.styles
            side.wrappedValue.styles = selection.contains(style)
              ? selection.filter { $0 != style } : selection + [style]
          } content: {
            Text(T(style.title))
          }
        }
      }
      Text(T("额度和样式均可多选，各至少保留一项。每项额度按勾选顺序显示所选样式。"))
        .font(.system(size: 9)).foregroundStyle(.secondary)
    }.font(.system(size: 11))
  }
  private var quotaOptions: [QuotaWindow] {
    var options = store.readings[provider]?.windows ?? []
    if options.isEmpty {
      options = [QuotaWindow(id: "primary", title: T("主要额度"), usedPercent: nil),
                 QuotaWindow(id: "secondary", title: T("次要额度"), usedPercent: nil)]
    }
    for id in side.wrappedValue.windowIDs where !options.contains(where: { $0.id == id }) {
      options.append(QuotaWindow(id: id, title: T("%@（暂无数据）", id), usedPercent: nil))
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
    VStack(alignment: .leading, spacing: 24) {
      SettingsStatusContent(store: store)
      Surface {
        VStack(alignment: .leading, spacing: 12) {
          providerHeader
          if let reading {
            Divider()
            LabeledContent(T("最近更新"), value: UserFacingText.dateTime(reading.updatedAt))
            LabeledContent(T("采集来源"), value: UserFacingText.source(reading.source))
            if let plan = reading.plan { LabeledContent(T("套餐"), value: plan) }
            if let account = reading.accountEmail { LabeledContent(T("账户"), value: account) }
          }
        }
      }

      SettingsSection(title: T("用量")) {
        if let reading, !reading.windows.isEmpty {
          ForEach(reading.windows) { window in
            usageRow(window)
          }
          if let credits = reading.credits {
            Text(T("可用积分 %@", credits.formatted()))
          }
        } else {
          Text(T(store.refreshing ? "正在读取平台额度…" : "暂无额度数据"))
            .foregroundStyle(.secondary)
        }
      }

      SettingsSection(title: T("连接")) {
        if let error = reading?.error {
          connectionError(error)
        }
        ProviderConnectionControls(store: store, provider: provider)
      }

      SettingsSection(title: T("灵动岛")) {
        LazyVGrid(columns: providerOptionColumns, spacing: 6) {
          MultiTileChoice(selected: side.wrappedValue.showIcon) {
            side.wrappedValue.showIcon.toggle()
          } content: {
            Text(T("显示平台图标"))
          }
          MultiTileChoice(selected: side.wrappedValue.showName) {
            side.wrappedValue.showName.toggle()
          } content: {
            Text(T("显示平台名称"))
          }
          let popupVisible = store.preferences.showsPopupCard(for: provider)
          MultiTileChoice(selected: popupVisible) {
            store.preferences.setShowsPopupCard(!popupVisible, for: provider)
          } content: {
            Text(T("弹窗中显示卡片"))
          }
        }
        LabeledContent(T("强调色")) {
          ProviderColorControl(store: store, provider: provider)
        }
        if enabled.wrappedValue {
          ProviderIslandDisplaySettings(store: store, provider: provider, side: side)
        }
      }

      HistoryView(store: store, provider: provider)
    }
  }

  private var providerHeader: some View {
    HStack(spacing: 14) {
      ProviderIcon(provider: provider, size: 34, color: store.preferences.providerColor(provider))
      VStack(alignment: .leading, spacing: 4) {
        Text(provider.name).font(.headline)
        Text(T(provider.hint)).font(.caption).foregroundStyle(.secondary)
      }
      Spacer()
      Button(T("立即刷新")) {
        Task { await store.refreshProvider(provider) }
      }
      .disabled(store.refreshing || store.demoMode)
      Toggle(T("启用"), isOn: enabled)
        .toggleStyle(.switch)
        .controlSize(.small)
    }
  }

  private func usageRow(_ window: QuotaWindow) -> some View {
    let remaining = store.preferences.remaining
    let percent = window.percent(remaining: remaining)
    return VStack(alignment: .leading, spacing: 6) {
      LabeledContent(UserFacingText.quotaTitle(window.title)) {
        if let percent {
          Text(T("%.0f%% %@", percent, T(remaining ? "剩余" : "已用")))
            .monospacedDigit()
        } else {
          Text("—").foregroundStyle(.secondary)
        }
      }
      if let percent {
        ProgressView(value: percent, total: 100)
          .tint(store.preferences.providerColor(provider))
          .accessibilityLabel(UserFacingText.quotaTitle(window.title))
      }
      ResetLabel(window: window, absolute: store.preferences.absoluteResetTime)
    }
    .padding(.vertical, 3)
  }

  @ViewBuilder
  private func connectionError(_ error: String) -> some View {
    if provider == .qoder, error == UsageParser.browserCookieKeychainError {
      Text(T("需要授权才能使用浏览器登录状态采集 Qoder 额度。点击下方按钮后，请在 macOS 提示中授权。"))
        .font(.caption).foregroundStyle(.orange)
      Button(T("授权并刷新 Qoder")) {
        Task { await store.refreshProvider(provider, authorizeBrowserCookies: true) }
      }
      .disabled(store.refreshing || store.demoMode)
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
      .help(T("设置提供商强调色"))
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
  var body: some View {
    VStack(spacing: 20) {
      Surface {
        VStack(alignment: .leading, spacing: 18) {
          Text(T("界面语言")).font(.headline)
          LazyVGrid(columns: generalOptionColumns, spacing: 6) {
            ForEach(InterfaceLanguage.allCases) { language in
              TileChoice(selection: $interfaceLanguage, value: language.rawValue) {
                Text(language.title)
              }
            }
          }
        }
      }
      Surface {
        VStack(alignment: .leading, spacing: 18) {
          Text(T("启动与入口")).font(.headline)
          Toggle(T("登录时启动"), isOn: Binding(get: { loginEnabled }, set: setLogin)).disabled(
            !loginStatusLoaded)
          Toggle(T("启动时打开设置"), isOn: $store.preferences.openDashboardOnLaunch)
          Toggle(T("在菜单栏显示图标"), isOn: $store.preferences.showMenuBarIcon)
            .disabled(!store.preferences.isIslandVisible)
          if let loginMessageKey {
            Text(T(loginMessageKey)).font(.caption).foregroundStyle(.orange)
          }

        }
      }
      RefreshSettingsView(store: store)
      Surface {
        VStack(alignment: .leading, spacing: 18) {
          Text(T("额度提醒与通知")).font(.headline)
          Toggle(T("低额度时改变显示样式的颜色"), isOn: $store.preferences.alerts)
          SettingsRulerControl(
            title: "橙色提醒", value: $store.preferences.warningPercent, range: 5...50,
            resetValue: 20, percentage: true)
          SettingsRulerControl(
            title: "红色提醒", value: $store.preferences.criticalPercent,
            range: 1...50, resetValue: 5, percentage: true)
          Toggle(
            T("系统通知"),
            isOn: Binding(
              get: { store.preferences.notifications },
              set: { value in
                if value {
                  store.requestNotifications()
                } else {
                  store.preferences.notifications = false
                }
              }))
          HStack {
            Toggle(T("额度重置时播放全屏彩带"), isOn: $store.preferences.celebrateReset)
            Spacer()
            Button(T("预览全屏彩带")) { AppDelegate.shared?.showConfetti() }
              .buttonStyle(.bordered)
          }
          Text(T("通知仅在进入更高告警级别时触发。过期值和演示数据不触发通知。")).font(.caption).foregroundStyle(.secondary)
        }
      }
    }.font(.system(size: 12))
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

private let generalOptionColumns = [GridItem(.adaptive(minimum: 105), spacing: 6)]

private struct RefreshSettingsView: View {
  @ObservedObject var store: AppStore

  var body: some View {
    SettingsSection(title: T("刷新间隔")) {
      VStack(alignment: .leading, spacing: 10) {
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: RefreshCadence.allCases.count),
          spacing: 6
        ) {
          ForEach(RefreshCadence.allCases, id: \.rawValue) { cadence in
            TileChoice(selection: $store.preferences.refreshMinutes, value: cadence.rawValue) {
              Text(cadenceTitle(cadence))
            }
          }
        }
        Divider()
        Toggle(T("打开菜单或灵动岛详情时刷新"), isOn: $store.preferences.refreshOnOpen)
          .toggleStyle(.switch)
          .disabled(store.preferences.refreshMinutes == RefreshCadence.manual.rawValue)
        Divider()
        VStack(alignment: .leading, spacing: 8) {
          Text(T("低功耗模式")).font(.caption).foregroundStyle(.secondary)
          LazyVGrid(columns: generalOptionColumns, spacing: 6) {
            TileChoice(selection: $store.preferences.lowPowerMode, value: .off) { Text(T("关闭")) }
            TileChoice(selection: $store.preferences.lowPowerMode, value: .on) { Text(T("开启")) }
            TileChoice(selection: $store.preferences.lowPowerMode, value: .automatic) { Text(T("跟随系统")) }
          }
          Text(T("低功耗模式下每 30 分钟自动刷新一次，暂停打开时刷新和活动检测，仍可随时手动刷新。"))
            .font(.caption).foregroundStyle(.secondary)
        }
      }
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

struct AboutSettingsView: View {
  @AppStorage("interfaceLanguage") private var interfaceLanguage = InterfaceLanguage.chinese.rawValue

  var body: some View {
    VStack(spacing: 20) {
      Surface {
        VStack(spacing: 7) {
          Image(nsImage: NSApp.applicationIconImage)
            .resizable().scaledToFit().frame(width: 72, height: 72)
            .accessibilityHidden(true)
          Text("IsLandToken").font(.title2.weight(.semibold))
          Text(T("版本 %@", AppUpdater.displayVersion))
            .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
          Text("macOS 14+").font(.caption).foregroundStyle(.secondary)
          if let versionURL = Bundle.main.url(forResource: "CodexBar-version", withExtension: "txt"),
            let version = try? String(contentsOf: versionURL, encoding: .utf8)
          {
            Text("CodexBar CLI " + version.trimmingCharacters(in: .whitespacesAndNewlines))
              .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
          }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
      }
      UpdateSettingsView()
      SettingsSection(title: T("链接")) {
        VStack(spacing: 10) {
          projectLink("GitHub", icon: "chevron.left.forwardslash.chevron.right", url: projectURL)
          Divider()
          projectLink(T("问题反馈"), icon: "bubble.left", url: projectURL.appendingPathComponent("issues"))
          Divider()
          projectLink(T("致谢与许可证"), icon: "heart",
            url: URL(string: "https://github.com/steipete/CodexBar/blob/v0.86.0/LICENSE")!)
        }
      }
      SettingsSection(title: T("当前版本更新内容")) {
        Text(CurrentReleaseNotes.text(for: interfaceLanguage))
          .font(.callout)
          .textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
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
  }
}

private enum CurrentReleaseNotes {
  static func text(for language: String) -> String {
    let name = language == InterfaceLanguage.english.rawValue
      ? "current-release-notes-en" : "current-release-notes-zh"
    guard let url = AppResourceBundle.bundle.url(forResource: name, withExtension: "md"),
      let text = try? String(contentsOf: url, encoding: .utf8)
    else { return T("暂无当前版本更新内容。") }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

struct TileChoice<Value: Hashable, Content: View>: View {
  @Binding var selection: Value
  let value: Value
  @ViewBuilder var content: () -> Content
  var body: some View {
    Button {
      selection = value
    } label: {
      content().choiceTileAppearance(selected: selection == value, tint: .accentColor)
    }.buttonStyle(.plain)
      .accessibilityAddTraits(selection == value ? .isSelected : [])
  }
}

struct MultiTileChoice<Content: View>: View {
  let selected: Bool
  var disabled = false
  var tint: Color = .accentColor
  let action: () -> Void
  @ViewBuilder var content: () -> Content
  var body: some View {
    Button(action: action) {
      content().choiceTileAppearance(selected: selected, tint: tint)
    }
    .buttonStyle(.plain)
    .disabled(disabled)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

/// One visual treatment for every selectable setting tile. Behaviour may differ
/// (single choice or multi-choice), but the hit area and
/// surface remain identical throughout Settings.
private extension View {
  func choiceTileAppearance(selected: Bool, tint: Color) -> some View {
    multilineTextAlignment(.center)
      // Side settings use a smaller surrounding text style for their helper
      // copy. Keep every selectable tile at the shared Settings control size.
      .font(.system(size: 12))
      .frame(maxWidth: .infinity, minHeight: 30)
      .padding(5)
      .background(
        selected ? tint.opacity(0.18) : Color.primary.opacity(0.05),
        in: RoundedRectangle(cornerRadius: 7)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 7).stroke(selected ? tint : .clear)
      )
  }
}

/// Shared card structure keeps setting categories visually consistent.
private struct SettingsSection<Content: View>: View {
  let title: String
  @ViewBuilder var content: () -> Content
  var body: some View {
    Surface {
      VStack(alignment: .leading, spacing: 18) {
        Text(title).font(.headline)
        content()
      }.font(.system(size: 12))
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
        .accessibilityLabel(T(title))
      Button(T("重置")) { value = min(range.upperBound, max(range.lowerBound, resetValue)) }
    }
  }

}
