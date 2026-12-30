import IslandCore
import SwiftUI

struct IslandView: View {
  @ObservedObject var store: AppStore
  @ObservedObject var state: IslandState
  @AppStorage("interfaceLanguage") private var interfaceLanguage = InterfaceLanguage.chinese.rawValue
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var displayedShellLayout: IslandShellLayout?

  var body: some View {
    let layout = state.layout(store.preferences)
    let headlines = layout.headlines
    let shellTarget = IslandShellLayout(
      width: layout.width, offsetX: layout.contentOffsetX, expansion: state.shellExpanded ? 1 : 0)
    let shellLayout = displayedShellLayout ?? shellTarget
    let notchAttachment = layout.notchAttachment
    let islandShape = IslandShape(
      expansionProgress: shellLayout.expansion, notchAttachment: notchAttachment)
    let selectedMusicStyle = store.preferences.musicWaveStyle
    let musicStyle = selectedMusicStyle == .random ? state.randomMusicStyle : selectedMusicStyle
    let showsMusicAnimation = state.musicPlaying && musicStyle != .off
    let placesMusicAtBottom = musicStyle == .bars || musicStyle == .shortLines || musicStyle == .polyline
    let placesMusicBelowIsland = musicStyle == .reflectedLines || musicStyle == .reflectedBars
    VStack(spacing: 0) {
      VStack(spacing: 0) {
        Button {
          AppDelegate.shared?.island?.showDetailsFromHeadline()
        } label: {
          HStack(spacing: 0) {
            if headlines.placement == .left { headlineAccessories(headlines) }
            IslandHeadlines(
              store: store, revealed: state.displaysRevealedHeadline, side: headlines.leading,
              outerEdge: .leading, expansion: layout.leftExpansion)
            Color.clear.frame(width: state.notchWidth)
              .overlay(alignment: .bottom) {
                if store.demoMode {
                  Text(T("示例")).font(.system(size: 7, weight: .bold)).foregroundStyle(.orange)
                    .padding(.bottom, 2)
                }
              }
            IslandHeadlines(
              store: store, revealed: state.displaysRevealedHeadline, side: headlines.trailing,
              outerEdge: .trailing, expansion: layout.rightExpansion)
            if headlines.placement != .left { headlineAccessories(headlines) }
          }
          .fixedSize(horizontal: true, vertical: false)
          .offset(x: shellTarget.offsetX - shellLayout.offsetX)
          .animation(
            reduceMotion || skipsShellTransition(to: shellTarget) ? nil
              : (shellTarget.width < shellLayout.width
                ? IslandState.shellCollapseMotion : shellMotion),
            value: shellTarget)
          .frame(width: shellLayout.width, height: state.headlineHeight)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
          Button(T("打开设置")) { AppDelegate.shared?.showDashboard() }
          Button(T("立即刷新")) {
            Task {
              await store.refresh()
              store.schedule()
            }
          }.keyboardShortcut("r", modifiers: .command)
          Button(T("左右互换")) {
            store.preferences.swapIslandSides()
          }
          Divider()
          Button(T("退出 IsLandToken")) { NSApp.terminate(nil) }
            .keyboardShortcut("q", modifiers: .command)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
          T(
            store.preferences.detailInteraction == .none
              ? "IsLandToken 额度" : state.expanded ? "IsLandToken 详情已显示" : "显示 IsLandToken 详情")
        )
        .background {
          Color.black.overlay {
            if showsMusicAnimation && !placesMusicAtBottom && !placesMusicBelowIsland {
              IslandAudioWaveBackground(style: musicStyle) { state.musicMeter.levels }
                .transition(.opacity)
            }
          }
          .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: showsMusicAnimation)
        }
        .preferredColorScheme(.dark)
        // Keep the complete detail body mounted at its final layout size.
        // Only the viewport height changes, so the visible edge travels from
        // the header downward instead of scaling the cards and text.
        popupViewport(layout)
      }
      // 展开时根据内容自动宽度，收起时使用紧凑宽度
      .frame(width: shellLayout.width, alignment: .top)
      // The detail body refracts the desktop through the system material.
      // The headline above paints black over this material, preserving the
      // hardware-like compact Island when no detail is shown.
      .background(.ultraThinMaterial)
      .overlay(alignment: .bottom) {
        ZStack {
          if showsMusicAnimation && placesMusicAtBottom {
            IslandAudioWaveBackground(style: musicStyle) {
              musicStyle == .bars ? state.musicMeter.levels : state.musicMeter.smoothedLevels
            }
            .transition(.opacity)
          }
        }
        .frame(height: state.headlineHeight)
        .allowsHitTesting(false)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: showsMusicAnimation)
      }
      .clipShape(islandShape)
      .overlay {
        IslandLowerEdge(
          expansionProgress: shellLayout.expansion,
          notchAttachment: notchAttachment)
          .stroke(
            LinearGradient(
              colors: [
                Color.white.opacity(0.55),
                Color.white.opacity(0.18),
                Color.white.opacity(0.32),
              ],
              startPoint: .topLeading,
              endPoint: .bottomTrailing),
            lineWidth: 1)
          .opacity(state.popupRevealed ? 1 : 0)
          .animation(popupRevealMotion, value: state.popupRevealed)
          .allowsHitTesting(false)
        if store.refreshAnimationActive {
          if [.radar, .pixels, .waves, .rain, .bloom, .snow].contains(
            store.effectiveRefreshAnimation)
          {
            IslandRefreshEffects(style: store.effectiveRefreshAnimation)
              .id(store.animationPreviewID)
              .clipShape(islandShape)
          }
          if store.effectiveRefreshAnimation == .meteor {
            IslandRefreshMeteor(expanded: state.shellExpanded).id(store.animationPreviewID)
              .clipShape(islandShape)
          }
          if store.effectiveRefreshAnimation == .glow {
            IslandRefreshGlowBorder(
              expanded: state.shellExpanded, notchAttachment: notchAttachment)
          }
        }
      }
      .overlay(alignment: .top) {
        let failed = store.displayedFailures
        if !failed.isEmpty {
          let screen = state.screenMetrics
          let edge = IslandNetworkEdge(
            width: shellLayout.width,
            centerX: screen.size.width / 2 + shellLayout.offsetX - state.panelCenterOffsetX,
            notch: store.preferences.verticalOffset < screen.notchHeight
              ? screen.notchLeft...screen.notchRight : nil)
          HStack(spacing: 0) {
            LinearGradient(colors: [.red.opacity(0), .red], startPoint: .leading, endPoint: .trailing)
              .frame(width: edge.left)
              .opacity(failed.contains(.baidu) ? 1 : 0)
            Spacer(minLength: 0)
            LinearGradient(colors: [.red, .red.opacity(0)], startPoint: .leading, endPoint: .trailing)
              .frame(width: edge.right)
              .opacity(failed.contains(.google) ? 1 : 0)
          }
            .frame(height: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
      .overlay(alignment: .bottom) {
        if showsMusicAnimation && placesMusicBelowIsland {
          let reflectedColors = store.demoTint.map { [$0] }
            ?? store.preferences.visibleIslandSides.map {
              store.preferences.providerColor($0.provider)
            }
          GeometryReader { shell in
            let edge = islandShape.edgeInsets(for: shell.size.height)
            IslandAudioWaveBackground(style: musicStyle, reflectedColors: reflectedColors) {
              musicStyle == .reflectedBars ? state.musicMeter.levels : state.musicMeter.smoothedLevels
            }
              .frame(height: state.headlineHeight)
              .padding(.horizontal, edge.shoulder + edge.bottom)
              .offset(y: shell.size.height)
          }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
      }
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: showsMusicAnimation && placesMusicBelowIsland)
      .shadow(color: .black.opacity(state.popupRevealed ? 0.35 : 0), radius: 14, y: 8)
      .animation(popupRevealMotion, value: state.popupRevealed)
      Spacer(minLength: 0)
    }
    .offset(x: shellLayout.offsetX)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    // The shell owns only horizontal size and placement. The popup below has
    // its own height-only animation, preventing a root layout transaction
    // from making the detail content look as though it is being scaled.
    .onAppear { updateShellLayout(shellTarget, animated: false) }
    .onChange(of: shellTarget) { _, layout in updateShellLayout(layout, animated: true) }
    .id(interfaceLanguage)
  }

  private func updateShellLayout(_ layout: IslandShellLayout, animated: Bool) {
    guard animated, !reduceMotion, !skipsShellTransition(to: layout) else {
      var transaction = Transaction()
      transaction.animation = nil
      withTransaction(transaction) { displayedShellLayout = layout }
      return
    }
    let isShrinking = displayedShellLayout.map { layout.width < $0.width } ?? false
    withAnimation(isShrinking ? IslandState.shellCollapseMotion : shellMotion) {
      displayedShellLayout = layout
    }
  }

  private func skipsShellTransition(to layout: IslandShellLayout) -> Bool {
    store.preferences.popupAnimation == .off && displayedShellLayout?.expansion != layout.expansion
  }

  private var shellMotion: Animation {
    .smooth(duration: IslandState.shellAnimationDuration, extraBounce: 0)
  }

  private var popupMotion: Animation {
    .smooth(duration: IslandState.popupRevealDuration, extraBounce: 0)
  }

  // Reveal keeps the quick popup curve; retract matches the shell collapse so
  // height, width and headline contract together on one continuous motion.
  private var popupRevealMotion: Animation? {
    guard !reduceMotion, store.preferences.popupAnimation == .pop else { return nil }
    return state.popupRevealed ? popupMotion : IslandState.shellCollapseMotion
  }

  private func headlineAccessories(_ headlines: IslandHeadlineLayout) -> some View {
    Color.clear
      .frame(width: headlines.accessoryWidth, height: state.headlineHeight)
      .overlay {
        if headlines.accessoryWidth > 0 {
          IslandRefreshSparkle().frame(width: 8, height: 12)
            .offset(x: headlines.placement == .left ? 7 : -7)
        }
      }
      .allowsHitTesting(false)
  }

  private func popupViewport(_ layout: IslandState.Layout) -> some View {
    let contentWidth = layout.expandedWidth
    let visibleHeight = state.popupRevealed ? state.popupHeight : 0
    return Color.clear
      // The clear viewport is the only vertically changing element. Its
      // overlay remains at full intrinsic size and is merely clipped below the
      // moving lower edge.
      .frame(width: contentWidth, height: visibleHeight, alignment: .top)
      .overlay(alignment: .top) {
        CodexBarPopupView(
          store: store, state: state, providers: layout.popupProviders, contentWidth: contentWidth)
          .frame(width: contentWidth, alignment: .top)
          .fixedSize(horizontal: false, vertical: true)
          // Do not inherit the shell's width/shape animation: the body must
          // retain its final typography and card layout while being revealed.
          .transaction { $0.animation = nil }
      }
      .clipped()
      .allowsHitTesting(state.popupRevealed)
      .accessibilityHidden(!state.popupRevealed)
      .animation(popupRevealMotion, value: state.popupRevealed)
  }

}

private struct IslandShellLayout: Equatable {
  var width: CGFloat
  var offsetX: CGFloat
  var expansion: CGFloat
}

struct IslandHeadlines: View {
  let store: AppStore
  var revealed: Bool
  let side: IslandHeadlineLayout.Side
  var outerEdge: HorizontalEdge
  var expansion: CGFloat = 0

  var body: some View {
    let width = side.width + expansion
    // Keep each provider at its natural size. Only the side that runs out of
    // room scrolls, with the outer edge anchored throughout expansion.
    ScrollView(.horizontal) {
      HStack(spacing: IslandHeadlineLayout.spacing) {
        ForEach(side.configurations, id: \.provider) { configuration in
          SideHeadline(store: store, configuration: configuration, revealed: revealed)
        }
      }
      .fixedSize(horizontal: true, vertical: false)
      .frame(minWidth: width - side.inset, alignment: alignment)
    }
    .scrollIndicators(.hidden)
    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    .defaultScrollAnchor(outerEdge == .leading ? .leading : .trailing)
    .padding(outerEdge == .leading ? .leading : .trailing, side.inset)
    .frame(width: width, height: IslandHeadlineMetrics.height)
  }

  private var alignment: Alignment { outerEdge == .leading ? .leading : .trailing }
}

private struct NativeQuotaLoading: View {
  let style: ChartStyle
  let tint: Color
  private let highlight = Color(white: 170.0 / 255.0)

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 60)) { tick in
      let time = tick.date.timeIntervalSinceReferenceDate
      let phase = time.truncatingRemainder(dividingBy: 0.9) / 0.9
      switch style {
      case .ring:
        let spinPhase = time.truncatingRemainder(dividingBy: 1.5) / 1.5
        let cycle = time.truncatingRemainder(dividingBy: 0.75) / 0.75
        let maxArc = 0.75
        let halfProgress = cycle < 0.5 ? cycle * 2 : (cycle - 0.5) * 2
        let ease = halfProgress * halfProgress * (3 - 2 * halfProgress)
        let trimStart = cycle < 0.5 ? 0.0 : maxArc * ease
        let trimEnd = cycle < 0.5 ? maxArc * ease : maxArc
        let arcLength = trimEnd - trimStart
        let darkTone = Color.black.opacity(0.78)
        if arcLength > 0.005 {
          Circle().inset(by: 1.5).trim(from: CGFloat(trimStart), to: CGFloat(trimEnd))
            .stroke(
              AngularGradient(
                colors: [tint.opacity(0.35), darkTone, darkTone],
                center: .center,
                startAngle: .degrees(360 * trimStart),
                endAngle: .degrees(max(360 * trimStart + 1, 360 * trimEnd))),
              style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .rotationEffect(.degrees(360 * spinPhase))
        }
      case .segments:
        HStack(spacing: 2) {
          ForEach(0..<10) { index in
            let distance = abs(Double(index) - (phase * 13 - 2))
            RoundedRectangle(cornerRadius: 2)
              .fill(highlight.opacity(max(0, 1 - distance / 2)))
          }
        }
      case .bar, .sparkline:
        GeometryReader { proxy in
          let width = proxy.size.width
          LinearGradient(colors: [.clear, highlight.opacity(0.9), .clear],
                         startPoint: .leading, endPoint: .trailing)
            .frame(width: width * 0.58)
            .offset(x: width * (phase * 1.58 - 0.58))
        }
        .clipShape(RoundedRectangle(cornerRadius: style == .bar ? 3 : 1))
        .frame(height: style == .bar ? 5 : 16)
      case .number:
        EmptyView()
      }
    }
  }
}

struct SideHeadline: View {
  @ObservedObject var store: AppStore
  var configuration: SideConfiguration
  var revealed = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let reading = store.readings[configuration.provider]
    let stale = reading?.stale(refreshMinutes: store.effectiveRefreshMinutes) ?? true
    let displayWindowIDs = configuration.displayWindowIDs(reading: reading)
    TimelineView(.periodic(from: .now, by: 60)) { timeline in
      headlineContent(reading: reading, stale: stale, windowIDs: displayWindowIDs, now: timeline.date)
    }
    .frame(height: IslandHeadlineMetrics.height)
    .help(
      "\(configuration.provider.name) · "
        + displayWindowIDs.map {
          if let balance = configuration.creditLabel(for: $0, reading: reading) {
            return (configuration.provider == .copilot ? T("已用额度") : T("额度")) + " " + balance
          }
          return (reading?.window($0)).map { UserFacingText.quotaTitle($0.title) } ?? $0
        }.joined(separator: " / ") + (stale ? " · \(T("数据待更新"))" : ""))
  }
  private func headlineContent(
    reading: UsageReading?, stale: Bool, windowIDs: [String], now: Date
  ) -> some View {
    HStack(spacing: IslandHeadlineMetrics.itemSpacing) {
      if revealed && configuration.showIcon {
        ProviderIcon(provider: configuration.provider, size: IslandHeadlineMetrics.height, color: providerColor)
          .transition(.opacity)
      }
      if revealed && configuration.showName {
        Text(configuration.provider.islandName)
          .font(IslandHeadlineMetrics.font).lineLimit(1)
          .transition(.opacity)
      }
      ForEach(Array(windowIDs.enumerated()), id: \.element) { index, id in
        if index > 0 {
          Text("|").font(.system(size: IslandHeadlineMetrics.fontSize, weight: .semibold))
            .foregroundStyle(providerColor)
        }
        if let balance = configuration.creditLabel(for: id, reading: reading) {
          let amount = configuration.provider == .copilot ? reading?.copilotCredits?.amount : reading?.credits
          let scale = reading?.copilotCredits?.total ?? pow(10, ceil(log10(max(1000, amount ?? 0))))
          let value = amount.map { min(100, max(0, $0 / max(1, scale) * 100)) }
          quota(nil, id: id, canShowPace: false, now: now, credit: balance, gaugeValue: value)
            .help((configuration.provider == .copilot ? T("已用额度") : T("额度")) + " " + balance
              + " · " + T("刻度 %@", scale.formatted()))
        } else {
          quota(reading?.window(id), id: id, canShowPace: reading?.error == nil, now: now)
            .help(
              (reading?.window(id)).map { UserFacingText.quotaTitle($0.title) }
                ?? T("%@ · 暂无额度", id))
        }
      }
      if revealed && stale && !store.demoMode {
        Circle().fill(.orange)
          .frame(width: IslandHeadlineMetrics.statusDotSize, height: IslandHeadlineMetrics.statusDotSize)
          .transition(.opacity)
      }
    }
    .fixedSize(horizontal: true, vertical: false)
    .opacity(stale && !store.demoMode ? 0.65 : 1)
  }
  private var animateRefresh: Bool {
    !reduceMotion && store.effectiveRefreshAnimation == .native
      && (store.animationPreviewActive || store.refreshingUsageProviders.contains(configuration.provider))
  }

  private func quota(_ window: QuotaWindow?, id: String, canShowPace: Bool, now: Date,
                     credit: String? = nil, gaugeValue: Double? = nil) -> some View {
    let remaining = store.preferences.remaining
    let percent = window?.percent(remaining: remaining)
    let styles = configuration.displayStyles(for: id, revealed: revealed, hasQuota: percent != nil || credit != nil)
    let animate = animateRefresh
    let quotaTint = lowQuotaTint(window)
    let tint = quotaTint ?? providerColor
    let paceMarker = quotaTint == nil ? deficitMarker(window, canShowPace: canShowPace, now: now) : nil
    return HStack(alignment: .center, spacing: IslandHeadlineMetrics.itemSpacing) {
      ForEach(styles) { style in
        if style == .number {
          DigitFlipText(
            text: credit ?? percent.map { String(format: "%.0f", $0) } ?? "—",
            active: animate,
            color: tint,
            showsPercentSign: revealed && percent != nil,
            alertColor: paceMarker)
        } else {
          QuotaGauge(
            value: gaugeValue ?? percent, style: style,
            color: tint,
            samples: style == .sparkline
              ? store.history(provider: configuration.provider, windowID: id) : [],
            remaining: remaining, compact: true, alertColor: paceMarker)
          .overlay {
            if animate {
              NativeQuotaLoading(style: style, tint: tint)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
          }
        }
      }
    }
  }
  private var providerColor: Color {
    store.preferences.providerColor(configuration.provider)
  }

  private func lowQuotaTint(_ window: QuotaWindow?) -> Color? {
    guard let window, let remaining = window.remainingPercent else { return nil }
    if let demoTint = store.demoTint { return demoTint }
    guard store.preferences.alerts else { return nil }
    if remaining <= store.preferences.criticalPercent { return .red }
    if remaining <= store.preferences.warningPercent { return .orange }
    return nil
  }

  private func deficitMarker(_ window: QuotaWindow?, canShowPace: Bool, now: Date) -> Color? {
    guard canShowPace, !store.demoMode, store.preferences.alerts, let window,
      UsagePaceText.quotaPace(window, provider: configuration.provider, now: now)?.isInDeficit == true
    else { return nil }
    return .yellow
  }
}
