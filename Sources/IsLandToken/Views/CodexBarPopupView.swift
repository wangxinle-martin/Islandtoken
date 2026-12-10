import IslandCore
import SwiftUI

/// IsLandToken data/interaction adapter around CodexBar's original metric components.
struct CodexBarPopupView: View {
  @ObservedObject var store: AppStore
  @ObservedObject var state: IslandState
  @AppStorage("interfaceLanguage") private var interfaceLanguage = InterfaceLanguage.chinese.rawValue
  private var providers: [Provider] { store.preferences.popupProviders }
  private var maximumMiddleHeight: CGFloat {
    max(
      120,
      state.screenHeight - state.headlineHeight - UsageMenuCardLayout.actionAreaReservedHeight)
  }
  /// Keep the detail body at its expanded width even while its parent viewport
  /// is clipped. This prevents cards and text from being re-laid out from a
  /// compact Island width during the reveal animation.
  private var contentWidth: CGFloat { state.expandedIslandWidth(store.preferences) }

  private var cardsWidth: CGFloat {
    max(contentWidth, UsageMenuCardLayout.columnWidth * CGFloat(providers.count))
  }

  var body: some View {
    VStack(spacing: 0) {
      ScrollView(.vertical) {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
          if !providers.isEmpty {
            if providers.count > 2 {
              ScrollView(.horizontal) {
                cards(now: timeline.date)
              }
              .scrollBounceBehavior(.basedOnSize)
            } else {
              cards(now: timeline.date)
            }
          }
        }
      }
      .scrollBounceBehavior(.basedOnSize)
      .frame(width: contentWidth)
      .frame(maxHeight: maximumMiddleHeight)
      .fixedSize(horizontal: false, vertical: true)
      Divider().padding(.horizontal, UsageMenuCardLayout.horizontalPadding)
      HStack(spacing: 12) {
        PopupAction(
          title: T("设置"), symbol: "gearshape", emphasized: store.dashboardOpen,
          usesNativeMouseTracking: true
        ) {
          // Complete AppKit's button action and mouse-up before resizing its panel.
          RunLoop.main.perform(inModes: [.default]) {
            MainActor.assumeIsolated { AppDelegate.shared?.showDashboard() }
          }
        }
        PopupAction(title: T("固定"), symbol: state.pinned ? "pin.fill" : "pin") {
          state.pinned.toggle()
        }
        PopupAction(
          title: T("刷新"), symbol: "arrow.clockwise",
          enabled: !store.refreshing && !store.refreshingCost && !store.demoMode,
          active: store.refreshing || store.refreshingCost,
          rotating: store.refreshing || store.refreshingCost
        ) {
          Task {
            await store.refresh()
            store.schedule()
            await store.refreshCosts()
          }
        }
        PopupAction(title: T("关于"), symbol: "info.circle") { NSApp.orderFrontStandardAboutPanel(nil) }
        PopupAction(title: T("退出"), symbol: "xmark.rectangle") { NSApp.terminate(nil) }
      }
      .padding(.horizontal, UsageMenuCardLayout.horizontalPadding)
      .frame(height: UsageMenuCardLayout.actionAreaContentHeight)
      // Center native AppKit controls in the entire reserved footer, including
      // the lower-corner clearance, so they never appear to jump upward.
      .frame(height: UsageMenuCardLayout.actionAreaReservedHeight)
    }
    // The island clips its expanded body to `state.width`. Keep the popup
    // root on that exact width as well: letting this VStack use its intrinsic
    // horizontal size makes the two card columns draw beyond the island and
    // causes their outer values to be clipped.
    .frame(width: contentWidth, alignment: .top)
    .fixedSize(horizontal: false, vertical: true)
    .background(.regularMaterial)
    .onGeometryChange(for: CGSize.self) { geometry in
      geometry.size
    } action: { size in
      let height = ceil(size.height)
      guard height > 0, abs(state.popupHeight - height) > 0.5 else { return }
      state.popupHeight = height
    }
    .id(interfaceLanguage)
  }

  private func cards(now: Date) -> some View {
    alignedCards(now: now)
      .padding(.horizontal, UsageMenuCardLayout.popupOuterHorizontalInset)
      .frame(width: cardsWidth)
  }

  /// Each provider used to be a complete vertical card inside one HStack.
  /// Optional metric details then pushed the following sections independently.
  /// Build the popup one shared row per section instead: the tallest provider
  /// cell establishes that row's height, so every later section begins aligned.
  private func alignedCards(now: Date) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      providerRow { provider in
        providerHeader(provider: provider, now: now)
      }
      .padding(.top, UsageMenuCardLayout.headerOnlyVerticalPadding)
      .padding(.bottom, UsageMenuCardLayout.sectionBottomPadding)

      providerRow { provider in
        PopupOverviewSection(
          reading: store.readings[provider],
          stale: store.readings[provider]?.stale(refreshMinutes: store.effectiveRefreshMinutes) ?? true,
          refreshDescription: UserFacingText.refreshDescription(store.refreshDescription))
      }
      .padding(.top, UsageMenuCardLayout.usageSectionTopPadding)

      ForEach(0..<maximumWindowCount, id: \.self) { index in
        providerRow { provider in
          metricRow(provider: provider, index: index, now: now)
        }
        .padding(.top, 12)
      }

      if providers.contains(where: { !recentSamples(provider: $0).isEmpty }) {
        providerRow { provider in
          let reading = store.readings[provider]
          PopupRecentSamplesSection(
            samples: recentSamples(provider: provider),
            windowTitles: sampleWindowTitles(reading),
            remaining: store.preferences.remaining)
        }
        .padding(.top, 12)
      }

      if providers.contains(where: { store.readings[$0]?.windows.isEmpty != false }) {
        providerRow { provider in
          if store.readings[provider]?.windows.isEmpty != false {
            Text(T("暂无额度数据")).font(.subheadline).foregroundStyle(.secondary)
          }
        }
        .padding(.top, 12)
      }

      if providers.contains(where: { resetCredits(store.readings[$0], now: now) != nil }) {
        providerRow { provider in
          if let resetCredits = resetCredits(store.readings[provider], now: now) {
            VStack(alignment: .leading, spacing: 12) {
              Divider()
              CodexResetCreditsContent(presentation: resetCredits)
            }
          }
        }
        .padding(.top, 12)
      }

      if providers.contains(where: { store.readings[$0]?.credits != nil }) {
        providerRow { provider in
          if let credits = store.readings[provider]?.credits {
            VStack(alignment: .leading, spacing: 12) {
              Divider()
              Text(T("可用积分 %@", credits.formatted())).font(.body.weight(.medium))
            }
          }
        }
        .padding(.top, 12)
      }

      if !store.demoMode {
        providerRow { provider in
          costSection(provider: provider)
        }
        .padding(.top, 12)
      }
    }
    .padding(.bottom, UsageMenuCardLayout.sectionBottomPadding)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var maximumWindowCount: Int {
    providers.map { visibleWindows(store.readings[$0]).count }.max() ?? 0
  }

  private func providerRow<Content: View>(
    @ViewBuilder content: @escaping (Provider) -> Content
  ) -> some View {
    let columnWidth =
      (cardsWidth - 2 * UsageMenuCardLayout.popupOuterHorizontalInset) / CGFloat(providers.count)
    return HStack(alignment: .top, spacing: 0) {
      ForEach(providers) { provider in
        // Keep a real column even when this provider has no content for the row.
        // An empty conditional view otherwise disappears and its sibling expands.
        VStack(alignment: .leading, spacing: 0) {
          content(provider)
        }
        .frame(
          width: columnWidth - 2 * UsageMenuCardLayout.cardHorizontalPadding,
          alignment: .topLeading)
        .padding(.horizontal, UsageMenuCardLayout.cardHorizontalPadding)
      }
    }
  }

  private func providerHeader(provider: Provider, now: Date) -> some View {
    let reading = store.readings[provider]
    return VStack(alignment: .leading, spacing: UsageMenuCardLayout.headerContentSpacing) {
      UsageMenuCardHeaderView(
        model: .init(
          providerName: provider.name, email: reading?.accountEmail ?? "",
          subtitleText: store.demoMode
            ? T("演示模式")
            : reading?.error.map { UserFacingText.value($0) } ?? reading.map {
              T("%d分钟前已更新", max(0, Int(now.timeIntervalSince($0.updatedAt) / 60)))
            } ?? T("等待额度数据"),
          subtitleStyle: reading?.error == nil ? .info : .error, planText: reading?.plan))
      Divider()
    }
  }

  @ViewBuilder
  private func metricRow(provider: Provider, index: Int, now: Date) -> some View {
    let windows = visibleWindows(store.readings[provider])
    if windows.indices.contains(index) {
      let metric = metric(windows[index], provider: provider, now: now)
      let accent = store.preferences.visibleIslandSides.first { $0.provider == provider }?.accent
        ?? .provider
      MetricRow(
        metric: metric, layoutMetric: metric, title: metric.title,
        progressColor: store.demoTint
          ?? accent.color(for: provider, preferences: store.preferences)
      )
    }
  }

  @ViewBuilder
  private func costSection(provider: Provider) -> some View {
    if let cost = store.costs[provider],
      cost.sessionTokens != nil || cost.sessionCostUSD != nil || cost.last30DaysTokens != nil
        || cost.last30DaysCostUSD != nil
    {
      VStack(alignment: .leading, spacing: 12) {
        Divider()
        TokenUsageSectionContent(
          provider: provider,
          tokenUsage: .init(
            isRefreshing: store.refreshingCost,
            sessionLine:
              T("今日：%@ Token · %@", cost.sessionTokens.map { $0.formatted() } ?? "—", money(cost.sessionCostUSD)),
            monthLine:
              T("30 天：%@ Token · %@", cost.last30DaysTokens.map { $0.formatted() } ?? "—", money(cost.last30DaysCostUSD)),
            hintLine: T("按本机日志估算"),
            errorLine: store.costErrors[provider].map { UserFacingText.value($0) },
            errorCopyText: nil),
          showsCodexHint: true, lineFont: .footnote)
      }
    } else {
      PopupUnavailableCostSection()
    }
  }
  private func resetCredits(_ reading: UsageReading?, now: Date) -> CodexResetCreditsPresentation? {
    guard let reading, reading.provider == .codex, reading.error == nil else { return nil }
    let count: Int
    let expiries: [Date?]
    if let inventory = reading.resetCredits {
      expiries = inventory.map(\.expiresAt)
        .filter { $0.map { $0 > now } ?? true }
        .sorted { ($0 ?? .distantFuture) < ($1 ?? .distantFuture) }
      count = expiries.count
    } else if let summary = reading.resetCreditSummary,
      summary.nextExpiresAt.map({ $0 > now }) ?? true
    {
      count = summary.available
      expiries = summary.nextExpiresAt.map { [$0] } ?? []
    } else {
      return nil
    }
    let formatter = DateFormatter()
    formatter.locale = UserDefaults.standard.string(forKey: "interfaceLanguage") == InterfaceLanguage.english.rawValue
      ? Locale(identifier: "en_US") : Locale(identifier: "zh_CN")
    formatter.dateFormat = UserDefaults.standard.string(forKey: "interfaceLanguage") == InterfaceLanguage.english.rawValue
      ? "MMM d, HH:mm" : "MM月dd日 HH:mm"
    return .init(
      text: T("%d 次可用", count),
      items: expiries.map {
        let text = $0.map { formatter.string(from: $0) } ?? T("无到期时间")
        return .init(expiryText: text, compactExpiryText: text)
      })
  }
  private func money(_ amount: Double?) -> String {
    amount.map { String(format: "$%.2f", $0) } ?? "—"
  }
  private func recentSamples(provider: Provider) -> [Sample] {
    Array(store.samples.lazy.filter { $0.provider == provider }.suffix(3).reversed())
  }
  private func sampleWindowTitles(_ reading: UsageReading?) -> [String: String] {
    Dictionary(
      uniqueKeysWithValues: (reading?.windows ?? []).map {
        ($0.id, UserFacingText.quotaTitle($0.title))
      })
  }
  private func visibleWindows(_ reading: UsageReading?) -> [QuotaWindow] {
    // Synthetic Antigravity aggregate lanes duplicate model rows and are headline-only.
    reading?.windows.filter { !$0.id.hasPrefix("antigravity-quota-summary-") } ?? []
  }
  private func regenerationDetail(_ window: QuotaWindow) -> String? {
    guard let regen = window.nextRegenPercent, regen.isFinite, regen > 0,
      window.resetsAt != nil, let remaining = window.remainingPercent
    else { return nil }
    let recovered = min(100, remaining + regen)
    let value = store.preferences.remaining ? recovered : 100 - recovered
    return T("下次恢复后 %.0f%% %@", value, T(store.preferences.remaining ? "剩余" : "已用"))
  }

  private func metric(_ window: QuotaWindow, provider: Provider, now: Date)
    -> UsageMenuCardView.Model.Metric
  {
    let title: String
    if provider != .antigravity && window.id == "primary" && window.minutes == 300 {
      title = T("会话")
    } else if provider != .antigravity && window.id == "secondary" && window.minutes == 10080 {
      title = T("每周")
    } else {
      title = UserFacingText.quotaTitle(window.title)
    }
    let pace = !store.demoMode && store.readings[provider]?.error == nil
      ? UsagePaceText.quotaPace(window, provider: provider, now: now) : nil
    let detail = pace.map { UsagePaceText.weeklyDetail(provider: provider, pace: $0, now: now) }
    // The Qoder plugin puts its absolute credits in the reset description,
    // including when it also provides a separate reset timestamp.
    let qoderCredits = provider == .qoder
      ? window.resetDescription.flatMap { $0.hasSuffix(" credits") ? $0 : nil }
      : nil
    let resetText = qoderCredits != nil && window.resetsAt == nil
      ? nil
      : ResetLabel(window: window, absolute: store.preferences.absoluteResetTime).text(now: now)
    return .init(
      id: window.id, title: title,
      percent: window.percent(remaining: store.preferences.remaining) ?? 0,
      percentStyle: store.preferences.remaining ? .left : .used,
      statusText: window.usedPercent == nil ? T("暂无额度数据") : nil,
      resetText: resetText,
      detailText: qoderCredits ?? regenerationDetail(window), detailLeftText: detail?.leftLabel,
      detailRightText: detail?.rightLabel,
      pacePercent: pace.flatMap {
        $0.stage == .onTrack
          ? nil
          : (store.preferences.remaining ? 100 - $0.expectedUsedPercent : $0.expectedUsedPercent)
      },
      detailIsPaceDerived: pace != nil,
      paceOnTop: pace.map { $0.actualUsedPercent <= $0.expectedUsedPercent } ?? true,
      warningMarkerPercents: store.preferences.alerts
        ? [store.preferences.warningPercent, store.preferences.criticalPercent].map {
          store.preferences.remaining ? $0 : 100 - $0
        } : [])
  }
}

private struct PopupOverviewSection: View {
  let reading: UsageReading?
  let stale: Bool
  let refreshDescription: String

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Label(T("额度概览"), systemImage: "chart.bar.xaxis")
          .font(.subheadline.weight(.semibold))
        Spacer()
        Text(stale ? T("数据待更新") : T("实时数据"))
          .font(.caption.weight(.medium))
          .foregroundStyle(stale ? .orange : .secondary)
      }
      HStack(spacing: 0) {
        summary(T("采集"), sourceLabel(reading?.source))
        Divider().frame(height: 28).padding(.horizontal, 12)
        summary(T("刷新"), refreshDescription)
      }
    }
    .padding(10)
    .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
  }

  private func summary(_ title: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title).font(.caption2).foregroundStyle(.secondary)
      Text(value).font(.caption.weight(.medium)).lineLimit(1).truncationMode(.tail)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func sourceLabel(_ source: String?) -> String {
    guard let source, !source.isEmpty else { return T("等待连接") }
    return UserFacingText.source(source)
  }
}

private struct PopupRecentSamplesSection: View {
  let samples: [Sample]
  let windowTitles: [String: String]
  let remaining: Bool

  var body: some View {
    guard !samples.isEmpty else { return AnyView(EmptyView()) }
    return AnyView(
      VStack(alignment: .leading, spacing: 6) {
        Divider()
        Label(T("最近本地采样"), systemImage: "clock.arrow.circlepath")
          .font(.subheadline.weight(.semibold))
        ForEach(samples) { sample in
          HStack {
            Text(label(for: sample))
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
              .truncationMode(.tail)
            Spacer(minLength: 12)
            Text(UserFacingText.time(sample.date))
              .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
              .frame(width: 38, alignment: .trailing)
            Text(String(format: "%.0f%%", remaining ? 100 - sample.used : sample.used))
              .font(.caption.weight(.semibold)).monospacedDigit()
              .frame(width: 38, alignment: .trailing)
          }
        }
      })
  }

  private func label(for sample: Sample) -> String {
    if let title = windowTitles[sample.windowID], !title.isEmpty { return title }
    let prefix = "antigravity-quota-summary-"
    if sample.windowID.hasPrefix(prefix) {
      return sample.windowID
        .dropFirst(prefix.count)
        .replacingOccurrences(of: "-", with: " · ")
    }
    return sample.windowID.replacingOccurrences(of: "-", with: " · ")
  }
}

private struct PopupUnavailableCostSection: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Divider()
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Label(T("Token 与费用"), systemImage: "chart.line.uptrend.xyaxis")
          .font(.subheadline.weight(.semibold))
        Spacer()
        Text(T("当前来源暂无记录"))
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
  }
}

/// Native controls receive the first click in the nonactivating island panel.
private struct PopupAction: NSViewRepresentable {
  let title: String
  let symbol: String
  var enabled = true
  var active = false
  var rotating = false
  var emphasized = false
  var usesNativeMouseTracking = false
  let action: () -> Void
  final class Coordinator: NSObject {
    var action: () -> Void
    init(action: @escaping () -> Void) { self.action = action }
    @objc func invoke(_ sender: NSButton) { action() }
  }
  final class RotatingCell: NSButtonCell {
    var angle: CGFloat = 0
    override func drawImage(_ image: NSImage, withFrame frame: NSRect, in controlView: NSView) {
      NSGraphicsContext.saveGraphicsState()
      if let context = NSGraphicsContext.current?.cgContext {
        context.translateBy(x: frame.midX, y: frame.midY)
        context.rotate(by: angle)
        context.translateBy(x: -frame.midX, y: -frame.midY)
      }
      super.drawImage(image, withFrame: frame, in: controlView)
      NSGraphicsContext.restoreGraphicsState()
    }
  }
  final class Button: IslandPopupButton {
    private var rotationTimer: Timer?
    func setRotating(_ rotating: Bool) {
      let animate = rotating && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      guard animate != (rotationTimer != nil) else { return }
      rotationTimer?.invalidate()
      rotationTimer = nil
      (cell as? RotatingCell)?.angle = 0
      if animate {
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
          MainActor.assumeIsolated {
            guard let self else { return }
            (self.cell as? RotatingCell)?.angle += .pi * 2 / 30
            self.needsDisplay = true
          }
        }
        rotationTimer = timer
        RunLoop.main.add(timer, forMode: .common)
      }
      needsDisplay = true
    }
    deinit { rotationTimer?.invalidate() }

    var active = false
    override func highlight(_ flag: Bool) {
      super.highlight(flag)
      updateTint(pressed: flag)
    }
    func updateTint(pressed: Bool? = nil) {
      let color: NSColor = active || (pressed ?? isHighlighted) ? .white : .labelColor
      contentTintColor = color
      attributedTitle = NSAttributedString(
        string: title,
        attributes: [
          .foregroundColor: color, .font: font ?? NSFont.systemFont(ofSize: 13),
        ])
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  }
  func makeCoordinator() -> Coordinator { Coordinator(action: action) }
  func makeNSView(context: Context) -> Button {
    let button = Button(
      title: title, target: context.coordinator, action: #selector(Coordinator.invoke(_:)))
    button.cell = RotatingCell(textCell: title)
    button.target = context.coordinator
    button.action = #selector(Coordinator.invoke(_:))
    button.usesNativeMouseTracking = usesNativeMouseTracking
    button.isBordered = false
    button.imagePosition = .imageLeading
    button.font = .systemFont(ofSize: 13)
    button.setContentHuggingPriority(.required, for: .horizontal)
    return button
  }
  func updateNSView(_ button: Button, context: Context) {
    context.coordinator.action = action
    button.title = title
    button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(.init(pointSize: 13, weight: emphasized ? .bold : .regular))
    button.setRotating(rotating)
    button.isEnabled = enabled
    button.active = active
    button.updateTint()
  }
  func sizeThatFits(_ proposal: ProposedViewSize, nsView: Button, context: Context) -> CGSize? {
    nsView.intrinsicContentSize
  }
}
