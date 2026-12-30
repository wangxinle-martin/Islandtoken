import IslandCore
import SwiftUI

/// IsLandToken data/interaction adapter around CodexBar's original metric components.
struct CodexBarPopupView: View {
  @ObservedObject var store: AppStore
  @ObservedObject var state: IslandState
  @AppStorage("interfaceLanguage") private var interfaceLanguage = InterfaceLanguage.chinese.rawValue
  let providers: [Provider]
  let contentWidth: CGFloat

  private var maximumMiddleHeight: CGFloat {
    max(
      120,
      state.screenHeight - state.headlineHeight - UsageMenuCardLayout.actionAreaReservedHeight)
  }

  private struct Column: Identifiable {
    let provider: Provider
    let reading: UsageReading?
    let windows: [QuotaWindow]
    let progressColor: Color
    let resetCredits: CodexResetCreditsPresentation?
    let samples: [Sample]

    var id: String { provider.id }
    var hasNoQuotaOrBalance: Bool {
      reading?.windows.isEmpty != false && reading?.prepaidBalance == nil
        && reading?.credits == nil && reading?.copilotCredits == nil
    }
  }

  var body: some View {
    let refreshing = store.refreshing || store.refreshingCost
    VStack(spacing: 0) {
      ScrollView(.vertical) {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
          if !providers.isEmpty {
            let content = cards(now: timeline.date)
            if providers.count > 2 {
              ScrollView(.horizontal) {
                content
              }
              .scrollBounceBehavior(.basedOnSize)
            } else {
              content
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
          enabled: !refreshing && !store.demoMode, active: refreshing, rotating: refreshing
        ) {
          Task {
            await store.refresh()
            store.schedule()
            await store.refreshCosts()
          }
        }
        PopupAction(title: T("关于"), symbol: "info.circle", usesNativeMouseTracking: true) {
          RunLoop.main.perform(inModes: [.default]) {
            MainActor.assumeIsolated { AppDelegate.shared?.showDashboard(selecting: .about) }
          }
        }
        PopupAction(title: T("退出"), symbol: "xmark.rectangle") { NSApp.terminate(nil) }
      }
      .padding(.horizontal, UsageMenuCardLayout.horizontalPadding)
      .frame(height: UsageMenuCardLayout.actionAreaContentHeight)
      // Center native AppKit controls in the entire reserved footer, including
      // the lower-corner clearance, so they never appear to jump upward.
      .frame(height: UsageMenuCardLayout.actionAreaReservedHeight)
    }
    // Match the expanded island width so the outer values of both columns stay visible.
    .frame(width: contentWidth, alignment: .top)
    .fixedSize(horizontal: false, vertical: true)
    .background {
      LinearGradient(
        colors: [
          Color.white.opacity(0.14),
          Color.clear,
          Color.white.opacity(0.05),
        ],
        startPoint: .top,
        endPoint: .bottom)
    }
    .onGeometryChange(for: CGSize.self) { geometry in
      geometry.size
    } action: { size in
      let height = ceil(size.height)
      guard height > 0, abs(state.popupHeight - height) > 0.5 else { return }
      state.popupHeight = height
    }
    .id(interfaceLanguage)
  }

  /// Share each provider's data across rows. The tallest cell sets each row's
  /// height so optional details cannot push later sections out of alignment.
  private func cards(now: Date) -> some View {
    let cardsWidth = max(contentWidth, UsageMenuCardLayout.columnWidth * CGFloat(providers.count))
    let columnWidth =
      (cardsWidth - 2 * UsageMenuCardLayout.popupOuterHorizontalInset) / CGFloat(providers.count)
    let preferences = store.preferences
    let sides = preferences.visibleIslandSides
    let warningMarkers = preferences.alerts
      ? [preferences.warningPercent, preferences.criticalPercent].map {
        preferences.remaining ? $0 : 100 - $0
      } : []
    let refreshMinutes = store.effectiveRefreshMinutes
    let refreshDescription = UserFacingText.refreshDescription(store.refreshDescription)
    let columns = providers.map { provider in
      let reading = store.readings[provider]
      let accent = sides.first { $0.provider == provider }?.accent ?? .provider
      return Column(
        provider: provider, reading: reading,
        windows: reading?.popupWindows ?? [],
        progressColor: store.demoTint ?? accent.color(for: provider, preferences: preferences),
        resetCredits: CodexResetCreditsPresentation(reading: reading, now: now),
        samples: store.recentSamples(provider: provider, limit: 6))
    }
    return VStack(alignment: .leading, spacing: 0) {
      providerRow(columns, width: columnWidth) { column in
        providerHeader(column, now: now)
      }
      .padding(.top, UsageMenuCardLayout.headerOnlyVerticalPadding)
      .padding(.bottom, UsageMenuCardLayout.sectionBottomPadding)

      providerRow(columns, width: columnWidth) { column in
        PopupOverviewSection(
          reading: column.reading,
          stale: column.reading?.stale(refreshMinutes: refreshMinutes) ?? true,
          refreshDescription: refreshDescription)
      }
      .padding(.top, UsageMenuCardLayout.usageSectionTopPadding)

      // Keep every provider's quota, credits and balance stacked tightly inside
      // one shared middle band so shorter providers do not leave empty holes
      // between their own items, while recent samples and costs stay aligned below.
      providerRow(columns, width: columnWidth) { column in
        quotaSection(
          column: column, now: now, warningMarkers: warningMarkers, preferences: preferences)
      }
      .padding(.top, 8)

      if columns.contains(where: { !$0.samples.isEmpty }) {
        providerRow(columns, width: columnWidth) { column in
          if !column.samples.isEmpty {
            PopupRecentSamplesSection(
              samples: column.samples,
              windowTitles: sampleWindowTitles(column.reading),
              remaining: preferences.remaining)
          }
        }
        .padding(.top, 8)
      }

      if !store.demoMode {
        providerRow(columns, width: columnWidth) { column in
          costSection(provider: column.provider)
        }
        .padding(.top, 8)
      }
    }
    .padding(.bottom, UsageMenuCardLayout.sectionBottomPadding)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, UsageMenuCardLayout.popupOuterHorizontalInset)
    .frame(width: cardsWidth)
  }

  @ViewBuilder
  private func quotaSection(
    column: Column, now: Date, warningMarkers: [Double], preferences: Preferences
  ) -> some View {
    let hasWindows = !column.windows.isEmpty
    let hasResetCredits = column.resetCredits != nil
    let hasCopilotCredits = column.reading?.copilotCredits != nil
    let hasCredits = column.reading?.credits != nil
    VStack(alignment: .leading, spacing: 8) {
      ForEach(column.windows) { window in
        let metric = metric(window, column: column, now: now, warningMarkers: warningMarkers)
        MetricRow(metric: metric, title: metric.title, progressColor: column.progressColor)
      }

      if let resetCredits = column.resetCredits {
        if hasWindows { Divider() }
        CodexResetCreditsContent(presentation: resetCredits)
      }

      if let credits = column.reading?.copilotCredits {
        if hasWindows || hasResetCredits { Divider() }
        CopilotCreditsRow(credits: credits)
      }

      if let credits = column.reading?.credits {
        if hasWindows || hasResetCredits || hasCopilotCredits { Divider() }
        if column.provider == .codex {
          CodexCreditBalanceContent(
            balance: credits, tint: preferences.providerColor(column.provider))
        } else {
          Text(T("可用积分 %@", credits.formatted())).font(.body.weight(.medium))
        }
      }

      if let balance = column.reading?.prepaidBalance {
        if hasWindows || hasResetCredits || hasCopilotCredits || hasCredits { Divider() }
        LabeledContent(
          T("预付余额"),
          value: balance.amount.formatted(.currency(code: balance.currencyCode)))
      }

      if column.hasNoQuotaOrBalance {
        Text(T("暂无额度数据")).font(.subheadline).foregroundStyle(.secondary)
      }
    }
  }

  private func providerRow<Content: View>(
    _ columns: [Column], width: CGFloat, @ViewBuilder content: @escaping (Column) -> Content
  ) -> some View {
    HStack(alignment: .top, spacing: 0) {
      ForEach(columns) { column in
        // Keep a real column even when this provider has no content for the row.
        // An empty conditional view otherwise disappears and its sibling expands.
        VStack(alignment: .leading, spacing: 0) {
          content(column)
        }
        .frame(
          width: width - 2 * UsageMenuCardLayout.cardHorizontalPadding,
          alignment: .topLeading)
        .padding(.horizontal, UsageMenuCardLayout.cardHorizontalPadding)
      }
    }
  }

  private func providerHeader(_ column: Column, now: Date) -> some View {
    let reading = column.reading
    return VStack(alignment: .leading, spacing: UsageMenuCardLayout.headerContentSpacing) {
      UsageMenuCardHeaderView(
        model: .init(
          providerName: column.provider.name, email: reading?.displayAccount ?? "",
          subtitleText: store.demoMode
            ? T(store.demoData == .defaults ? "默认数据" : "演示模式")
            : reading?.error.map { UserFacingText.value($0) } ?? reading.map {
              T("%d分钟前已更新", max(0, Int(now.timeIntervalSince($0.updatedAt) / 60)))
            } ?? T("等待额度数据"),
          subtitleStyle: reading?.error == nil ? .info : .error, planText: reading?.plan))
      Divider()
    }
  }

  @ViewBuilder
  private func costSection(provider: Provider) -> some View {
    if let cost = store.costs[provider],
      cost.sessionTokens != nil || cost.sessionCostUSD != nil || cost.last30DaysTokens != nil
        || cost.last30DaysCostUSD != nil
    {
      VStack(alignment: .leading, spacing: 6) {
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
  private func money(_ amount: Double?) -> String {
    amount.map { String(format: "$%.2f", $0) } ?? "—"
  }
  private func sampleWindowTitles(_ reading: UsageReading?) -> [String: String] {
    Dictionary(
      uniqueKeysWithValues: (reading?.windows ?? []).lazy.map {
        ($0.id, UserFacingText.quotaTitle($0.title))
      })
  }
  private func regenerationDetail(_ window: QuotaWindow, showingRemaining: Bool) -> String? {
    guard let regen = window.nextRegenPercent, regen.isFinite, regen > 0,
      window.resetsAt != nil, let remaining = window.remainingPercent
    else { return nil }
    let recovered = min(100, remaining + regen)
    let value = showingRemaining ? recovered : 100 - recovered
    return T("下次恢复后 %.0f%% %@", value, T(showingRemaining ? "剩余" : "已用"))
  }

  private func metric(_ window: QuotaWindow, column: Column, now: Date, warningMarkers: [Double])
    -> UsageMenuCardView.Model.Metric
  {
    let provider = column.provider
    let preferences = store.preferences
    let title: String
    if provider != .antigravity && window.id == "primary" && window.minutes == 300 {
      title = T("会话")
    } else if provider != .antigravity && window.id == "secondary" && window.minutes == 10080 {
      title = T("每周")
    } else {
      title = UserFacingText.quotaTitle(window.title)
    }
    let pace = !store.demoMode && column.reading?.error == nil
      ? UsagePaceText.quotaPace(window, provider: provider, now: now) : nil
    let detail = pace.map { UsagePaceText.weeklyDetail(provider: provider, pace: $0, now: now) }
    // The Qoder plugin puts its absolute credits in the reset description,
    // including when it also provides a separate reset timestamp.
    let qoderCredits = provider == .qoder
      ? window.resetDescription.flatMap { $0.hasSuffix(" credits") ? $0 : nil }
      : nil
    let resetText = qoderCredits != nil && window.resetsAt == nil
      ? nil
      : ResetLabel(window: window, absolute: preferences.absoluteResetTime).text(now: now)
    return .init(
      id: window.id, title: title,
      percent: window.percent(remaining: preferences.remaining) ?? 0,
      percentStyle: preferences.remaining ? .left : .used,
      statusText: window.usedPercent == nil ? T("暂无额度数据") : nil,
      resetText: resetText,
      detailText: qoderCredits ?? regenerationDetail(window, showingRemaining: preferences.remaining),
      detailLeftText: detail?.leftLabel,
      detailRightText: detail?.rightLabel,
      pacePercent: pace.flatMap {
        $0.stage == .onTrack
          ? nil
          : (preferences.remaining ? 100 - $0.expectedUsedPercent : $0.expectedUsedPercent)
      },
      detailIsPaceDerived: pace != nil,
      paceOnTop: pace.map { $0.actualUsedPercent <= $0.expectedUsedPercent } ?? true,
      warningMarkerPercents: warningMarkers)
  }
}

private struct PopupOverviewSection: View {
  let reading: UsageReading?
  let stale: Bool
  let refreshDescription: String

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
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
        Divider().frame(height: 22).padding(.horizontal, 12)
        summary(T("刷新"), refreshDescription)
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 7)
    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(
          LinearGradient(
            colors: [Color.white.opacity(0.38), Color.primary.opacity(0.08)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing),
          lineWidth: 0.75)
        .allowsHitTesting(false)
    }
  }

  private func summary(_ title: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 1) {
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
    VStack(alignment: .leading, spacing: 3) {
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
            .frame(width: 58, alignment: .trailing)
          Text(String(format: "%.0f%%", remaining ? 100 - sample.used : sample.used))
            .font(.caption.weight(.semibold)).monospacedDigit()
            .frame(width: 38, alignment: .trailing)
        }
      }
    }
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
    VStack(alignment: .leading, spacing: 3) {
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
