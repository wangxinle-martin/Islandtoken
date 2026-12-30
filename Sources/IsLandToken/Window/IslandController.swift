import AppKit
import Combine
import IslandCore
import SwiftUI

@MainActor
final class IslandState: ObservableObject {
  /// The horizontal shell and vertical viewport are deliberately staged, but
  /// their AppKit timing must stay in lockstep with the SwiftUI animations.
  /// Keep the values here rather than scattering nearly-identical millisecond
  /// sleeps through the controller.
  static let shellAnimationDuration = 0.24
  static let shellCollapseDuration = 0.50
  static var shellCollapseMotion: Animation {
    .timingCurve(0.25, 0.1, 0.25, 1, duration: shellCollapseDuration)
  }
  static let popupRevealDuration = 0.30
  static let shellAnimationDelay: Duration = .milliseconds(240)
  static let popupRevealDelay: Duration = .milliseconds(300)
  // The retract now rides the shell-collapse curve, so hold the host panel just
  // beyond that duration to avoid clipping the final bottom-up frames.
  static let popupFrameHoldDelay: Duration =
    .milliseconds(Int(shellCollapseDuration * 1000) + 20)

  @Published var expanded = false
  /// Visual stages are intentionally separate from the logical expanded state.
  /// The shell widens first, then the popup is revealed below the fixed title.
  @Published var shellExpanded = false
  @Published var popupRevealed = false
  /// Pointer geometry follows the currently drawn shell conservatively while
  /// SwiftUI is animating. Native popup controls remain separately gated.
  @Published var shellHitTestExpanded = false
  @Published var popupInputCaptured = false
  /// Native popup controls become interactive only after the clipped reveal
  /// reaches its full height, so invisible controls never consume a click.
  @Published var popupInteractionEnabled = false
  @Published var hovering = false
  @Published var headlineRevealed = false
  @Published var pinned = false
  struct ScreenMetrics: Equatable {
    let size: CGSize
    /// Screen-local, pixel-aligned edges of the physical camera housing.
    let notchLeft: CGFloat
    let notchRight: CGFloat
    let notchHeight: CGFloat
    let topHeight: CGFloat
    let displayScale: CGFloat
  }

  @Published var screenMetrics = ScreenMetrics(
    size: CGSize(width: 1440, height: 900), notchLeft: 670, notchRight: 770, notchHeight: 0, topHeight: 30,
    displayScale: 1)
  @Published var popupHeight: CGFloat = 360
  @Published var popupWidth: CGFloat = 580  // 弹窗内容宽度基线
  /// Offset from the screen center to the current panel's center. The live
  /// Island offset is derived from this base plus the horizontal offset, so
  /// hover-driven width changes keep their notch-side edge anchored.
  @Published var panelCenterOffsetX: CGFloat = 0
  @Published var musicPlaying = false
  var randomMusicStyle: MusicWaveStyle = .bars
  let musicMeter = MusicAudioMeter()
  var displaysRevealedHeadline: Bool { headlineRevealed || expanded || shellExpanded }
  var popupIsOpening: Bool { expanded && !popupInteractionEnabled }
  var screenHeight: CGFloat { screenMetrics.size.height }
  var notchWidth: CGFloat { max(0, screenMetrics.notchRight - screenMetrics.notchLeft) }
  private let store: AppStore

  init(store: AppStore) {
    self.store = store
  }

  /// A single measurement pass keeps drawing, panel placement and hit testing
  /// consistent without caching time-sensitive quota labels across updates.
  struct Layout {
    let headlines: IslandHeadlineLayout
    let notchAttachment: IslandNotchAttachment
    let popupProviders: [Provider]
    let width: CGFloat
    let expandedWidth: CGFloat
    let leftExpansion: CGFloat
    let rightExpansion: CGFloat
    let sideDifference: CGFloat
    let horizontalOffset: CGFloat
    let contentOffsetX: CGFloat
  }

  func layout(_ settings: Preferences, expanded: Bool) -> Layout {
    let screenWidth = screenMetrics.size.width
    let headlines = headlineLayout(settings, revealed: displaysRevealedHeadline)
    let compactWidth = notchWidth + headlines.leadingWidth + headlines.trailingWidth
    let popupProviders = settings.popupProviders
    let expandedWidth = UsageMenuCardLayout.expandedPopupWidth(
      providerCount: popupProviders.count, compactWidth: compactWidth,
      screenWidth: screenWidth, baseline: popupWidth)
    let width = expanded ? expandedWidth : compactWidth
    let extra = max(0, width - compactWidth)
    // Grow toward the selected side first. Overflow goes on the other side
    // so a wide popup cannot push the headline under the camera housing.
    let preferredLeft = switch headlines.placement {
    case .left: extra
    case .right: CGFloat.zero
    case .both, nil: extra / 2
    }
    let leftExpansion = min(
      headlines.leading.freeSpace, max(preferredLeft, extra - headlines.trailing.freeSpace))
    let rightExpansion = extra - leftExpansion
    let actualLeft = headlines.leadingWidth + leftExpansion
    let actualRight = headlines.trailingWidth + rightExpansion
    let islandLeft = IslandGeometry.islandLeft(
      notchLeft: Double(screenMetrics.notchLeft), leadingContentWidth: Double(actualLeft),
      horizontalOffset: settings.horizontalOffset, screenWidth: Double(screenWidth),
      islandWidth: Double(width))
    let offset = CGFloat(islandLeft + Double(width) / 2 - Double(screenWidth) / 2)
    return Layout(
      headlines: headlines,
      notchAttachment: actualLeft > 0 && actualRight > 0 ? .none : IslandNotchAttachment(headlines.placement),
      popupProviders: popupProviders, width: width, expandedWidth: expandedWidth,
      leftExpansion: leftExpansion, rightExpansion: rightExpansion,
      sideDifference: actualRight - actualLeft, horizontalOffset: offset,
      contentOffsetX: panelCenterOffsetX + offset)
  }

  func layout(_ settings: Preferences) -> Layout {
    layout(settings, expanded: expanded || shellExpanded)
  }

  func headlineLayout(
    _ settings: Preferences, revealed: Bool, preview: (width: CGFloat, displayScale: CGFloat)? = nil
  ) -> IslandHeadlineLayout {
    let previewSide = preview.map { max(0, ($0.width - notchWidth) / 2) }
    let inset = CGFloat(IslandGeometry.screenEdgeInset)
    return IslandHeadlineLayout(
      store: store, settings: settings, revealed: revealed,
      displayScale: preview?.displayScale ?? screenMetrics.displayScale,
      leadingLimit: previewSide ?? max(0, screenMetrics.notchLeft - inset),
      trailingLimit: previewSide ?? max(0, screenMetrics.size.width - screenMetrics.notchRight - inset))
  }

  /// Coordinates are relative to the top center of the host panel.
  func contains(_ point: CGPoint, settings: Preferences) -> Bool {
    let height = headlineHeight + (popupInputCaptured ? popupHeight : 0)
    guard point.y >= 0, point.y <= height else { return false }
    let layout = layout(settings, expanded: shellHitTestExpanded)
    let local = CGPoint(x: point.x - layout.contentOffsetX + layout.width / 2, y: point.y)
    let rect = CGRect(x: 0, y: 0, width: layout.width, height: height)
    return IslandShape(expanded: shellHitTestExpanded, notchAttachment: layout.notchAttachment)
      .path(in: rect).contains(local)
  }

  // Hover reveals the extra text horizontally; keep the capsule height aligned
  // with the native macOS notch in every compact state.
  var headlineHeight: CGFloat { screenMetrics.topHeight }
  // Reserve transparent space below the shell without extending its hit area.
  var bottomClearance: CGFloat { max(12, headlineHeight) }
  var height: CGFloat { headlineHeight + (expanded ? popupHeight : 0) }

}

/// Measures and places the same enabled headline items in the Island and its preview.
@MainActor
struct IslandHeadlineLayout {
  struct Side {
    let configurations: ArraySlice<SideConfiguration>
    let inset: CGFloat
    let width: CGFloat
    let freeSpace: CGFloat
  }

  static let spacing: CGFloat = 7
  let placement: IslandSideVisibility?
  let accessoryWidth: CGFloat
  let leading: Side
  let trailing: Side
  var leadingWidth: CGFloat { leading.width + (placement == .left ? accessoryWidth : 0) }
  var trailingWidth: CGFloat { trailing.width + (placement == .left ? 0 : accessoryWidth) }

  init(
    store: AppStore, settings: Preferences, revealed: Bool, displayScale: CGFloat,
    leadingLimit: CGFloat, trailingLimit: CGFloat
  ) {
    let placement = settings.islandHeadlinePlacement
    self.placement = placement
    let showsSparkle = placement != nil && store.refreshAnimationActive && store.effectiveRefreshAnimation == .sparkle
    let accessory = showsSparkle ? min(28, placement == .left ? leadingLimit : trailingLimit) : 0
    self.accessoryWidth = accessory
    let leadingCount = settings.islandLeftProviders.count
    let sides = settings.visibleIslandSides
    let insets = placement.map { IslandHeadlineInsets.resolve(for: $0, isMinimum: !revealed) } ?? .zero
    let checksStaleness = revealed && !store.demoMode
    lazy var refreshMinutes = store.effectiveRefreshMinutes

    func measure(_ group: ArraySlice<SideConfiguration>, limit: CGFloat, compactInset: Double) -> Side {
      let padding = revealed && !group.isEmpty ? IslandHeadlineInsets.revealedLeadingContentSafety : compactInset
      let inset = min(limit, CGFloat(padding))
      var naturalWidth = inset + CGFloat(max(0, group.count - 1)) * Self.spacing
      for side in group {
        let reading = store.readings[side.provider]
        naturalWidth += Self.measuredSideWidth(
          side, reading: reading, remaining: settings.remaining, revealed: revealed,
          displayScale: displayScale,
          showsStatusDot: checksStaleness && (reading?.stale(refreshMinutes: refreshMinutes) ?? true))
      }
      let width = min(limit, naturalWidth)
      return Side(configurations: group, inset: inset, width: width, freeSpace: limit - width)
    }

    leading = measure(
      sides.prefix(leadingCount), limit: leadingLimit - (placement == .left ? accessory : 0),
      compactInset: insets.leading)
    trailing = measure(
      sides.dropFirst(leadingCount), limit: trailingLimit - (placement == .left ? 0 : accessory),
      compactInset: insets.trailing)
  }

  // Measure provider names and quota labels with the same rounded font used by SwiftUI.
  private static let labelFont: NSFont = {
    let size = IslandHeadlineMetrics.fontSize
    let fallbackFont = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
    let roundedDescriptor = fallbackFont.fontDescriptor.withDesign(.rounded)
    return roundedDescriptor.flatMap { NSFont(descriptor: $0, size: size) } ?? fallbackFont
  }()
  private static let separatorWidth = ("|" as NSString).size(
    withAttributes: [.font: NSFont.systemFont(ofSize: IslandHeadlineMetrics.fontSize, weight: .semibold)]).width
  private static let digitWidth = ("0" as NSString).size(withAttributes: [.font: labelFont]).width

  private static func measuredSideWidth(
    _ side: SideConfiguration, reading: UsageReading?, remaining: Bool, revealed: Bool,
    displayScale: CGFloat, showsStatusDot: Bool
  ) -> CGFloat {
    func pixelWidth(_ width: CGFloat) -> CGFloat {
      ceil(width * displayScale) / displayScale
    }
    func textWidth(_ text: String) -> CGFloat {
      pixelWidth((text as NSString).size(withAttributes: [.font: labelFont]).width)
    }

    let windowIDs = side.displayWindowIDs(reading: reading)
    let itemSpacing = IslandHeadlineMetrics.itemSpacing
    let digit = pixelWidth(digitWidth)
    var content = CGFloat(max(0, windowIDs.count - 1)) * (pixelWidth(separatorWidth) + 2 * itemSpacing)
    for id in windowIDs {
      let balance = side.creditLabel(for: id, reading: reading)
      let percent = reading?.window(id)?.percent(remaining: remaining)
      let styles = side.displayStyles(for: id, revealed: revealed, hasQuota: percent != nil || balance != nil)
      content += CGFloat(styles.count - 1) * itemSpacing
      for style in styles {
        switch style {
        case .number:
          let label = balance ?? percent.map { String(format: "%.0f", $0) + (revealed ? "%" : "") } ?? "—"
          // DigitFlipText lays out each glyph separately, rounding each to a backing pixel.
          for character in label {
            content += character.wholeNumberValue == nil ? textWidth(String(character)) : digit
          }
        case .ring: content += IslandHeadlineMetrics.height
        case .bar: content += IslandHeadlineMetrics.barWidth
        case .segments: content += IslandHeadlineMetrics.segmentsWidth
        case .sparkline: content += IslandHeadlineMetrics.trendWidth
        }
      }
    }
    if revealed {
      if side.showIcon { content += IslandHeadlineMetrics.height + itemSpacing }
      if side.showName { content += textWidth(side.provider.islandName) + itemSpacing }
      if showsStatusDot { content += IslandHeadlineMetrics.statusDotSize + itemSpacing }
    }
    return ceil(content)
  }
}

class IslandPopupButton: NSButton {
  var usesNativeMouseTracking = false
}

final class IslandPanel: NSPanel {
  var commandR: (() -> Void)?
  var commandQ: (() -> Void)?
  var allowsKeyWindow = true
  override var canBecomeKey: Bool { allowsKeyWindow }
  override var canBecomeMain: Bool { false }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    guard modifiers.contains(.command), let key = event.charactersIgnoringModifiers?.lowercased()
    else { return super.performKeyEquivalent(with: event) }
    switch key {
    case "r":
      commandR?()
      return true
    case "q":
      commandQ?()
      return true
    default: return super.performKeyEquivalent(with: event)
    }
  }
}

/// AppKit is limited to non-activating panel placement, display changes and shape-aware mouse passthrough.
@MainActor
final class IslandController {
  let state: IslandState
  let panel: IslandPanel
  private let store: AppStore
  private var subscriptions: Set<AnyCancellable> = []
  private var monitors: [Any] = []
  private weak var pressedPopupButton: NSButton?
  private var consumedHeadlinePress = false
  private var observers: [NSObjectProtocol] = []
  private var collapseTask: Task<Void, Never>?
  private var collapseGeneration = 0
  /// A bounded Settings panel would otherwise shrink before SwiftUI can draw
  /// the popup's top-anchored removal transition.
  private var popupFrameHoldTask: Task<Void, Never>?
  private var popupFrameHoldHeight: CGFloat?
  private var popupFrameHoldGeneration = 0
  private var boundedWidthTarget: CGFloat?
  private var widthHoldTask: Task<Void, Never>?
  private var popupRevealTask: Task<Void, Never>?
  private var popupRevealGeneration = 0
  private var shellCollapseTask: Task<Void, Never>?
  private var shellCollapseGeneration = 0
  private var popupInteractionTask: Task<Void, Never>?
  private var popupInteractionGeneration = 0
  private var pendingPopupHeightReposition = false
  private var musicPlaybackTask: Task<Void, Never>?
  private var pointerTimer: Timer?
  private var pointerUpdateScheduled = false
  private var locked = false
  private var wasIslandVisible: Bool
  // Set before presenting Settings so panel geometry is already bounded when
  // AppKit delivers the first sidebar event.
  private var dashboardPresentationActive = false {
    didSet { panel.allowsKeyWindow = !dashboardPresentationActive }
  }

  private func cancelPanelPress() {
    consumedHeadlinePress = false
    pressedPopupButton?.highlight(false)
    pressedPopupButton = nil
  }

  private func handleHeadlineClick(count: Int) {
    switch count {
    case 1:
      showDetailsFromHeadline()
    case 2:
      showDetailsFromHeadline()
      refreshFromIsland()
    default:
      break
    }
  }

  /// Centralizes every headline-open route so the clip reveal, delayed native
  /// hit testing, and hover-collapse cancellation always agree.
  func showDetailsFromHeadline() {
    guard store.preferences.isIslandVisible,
      store.preferences.detailInteraction == .click
    else { return }
    cancelCollapse()
    cancelPopupFrameHold()
    state.headlineRevealed = true
    setExpanded(true)
    updatePointer()
    if store.dashboardOpen { AppDelegate.shared?.focusDashboard() }
  }

  /// Static popup verification intentionally skips the staged transition so
  /// the app's existing `--verify-popup` checks inspect the final, clickable
  /// layout rather than an in-flight visual state.
  func showPopupForVerification() {
    cancelCollapse()
    cancelPopupFrameHold()
    cancelPopupReveal()
    cancelShellCollapse()
    cancelPopupInteraction()
    state.headlineRevealed = true
    state.shellExpanded = true
    state.popupRevealed = true
    state.shellHitTestExpanded = true
    state.popupInputCaptured = true
    state.popupInteractionEnabled = true
    pendingPopupHeightReposition = false
    state.expanded = true
    state.pinned = true
    reposition()
    panel.makeKeyAndOrderFront(nil)
  }

  private func refreshFromIsland() {
    guard !store.refreshing, !store.demoMode else { return }
    Task { @MainActor [weak self] in
      guard let self else { return }
      await store.refresh()
      store.schedule()
      await store.refreshCosts()
    }
  }

  init(store: AppStore) {
    self.store = store
    state = IslandState(store: store)
    wasIslandVisible = store.preferences.isIslandVisible
    panel = IslandPanel(
      contentRect: NSRect(x: 0, y: 0, width: 580, height: 370),
      // A regular borderless panel is required for macOS to deliver ⌘R/⌘Q
      // after the compact island receives focus. Mouse passthrough remains
      // controlled by IslandHost.hitTest and updatePointer().
      styleMask: [.borderless], backing: .buffered, defer: false)
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = false
    panel.level = .popUpMenu
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.acceptsMouseMovedEvents = true
    panel.becomesKeyOnlyIfNeeded = false
    let host = IslandHost(
      rootView: IslandView(store: store, state: state), state: state, store: store)
    // The controller owns the panel frame. An animating SwiftUI minimum size
    // must not resize the window from its left edge and shift the notch.
    host.sizingOptions = []
    panel.contentView = host
    panel.commandR = { [weak self] in self?.refreshFromIsland() }
    panel.commandQ = { NSApp.terminate(nil) }
    store.$storedPreferences.removeDuplicates().receive(on: RunLoop.main).sink {
      [weak self] settings in
      guard let self else { return }
      if settings.isIslandVisible != self.wasIslandVisible {
        // Start from the compact state after a visibility change.
        self.cancelPanelPress()
        self.cancelCollapse()
        self.setExpanded(false, animatingCollapse: false, collapseHeadline: true)
        self.state.pinned = false
        self.state.hovering = false
      }
      self.wasIslandVisible = settings.isIslandVisible
      if settings.detailInteraction == .none {
        self.setExpanded(false, animatingCollapse: false)
        self.state.pinned = false
      } else if !self.animatesPopup, self.state.expanded,
        self.popupRevealTask != nil || self.popupInteractionTask != nil
      {
        self.cancelPopupReveal()
        self.cancelPopupInteraction()
        self.beginPopupRevealAfterShellExpansion()
        self.updatePointer()
      }
      self.reposition()
    }.store(in: &subscriptions)
    // AppStore and this controller are both main-actor isolated. Deliver this
    // state synchronously: queuing the initial `false` can otherwise replay it
    // after `prepareForDashboardPresentation()` has bounded the panel.
    store.$dashboardOpen.removeDuplicates().sink { [weak self] open in
      guard let self else { return }
      self.dashboardPresentationActive = open
      if !open { self.cancelPopupFrameHold() }
      // `showDashboard()` synchronously switches to the bounded panel before
      // this publication arrives. Do not reset detail state here.
      self.panel.level = .popUpMenu
      self.reposition()
    }.store(in: &subscriptions)
    state.$expanded.receive(on: RunLoop.main).sink { [weak self] expanded in
      guard let self else { return }
      if expanded { self.cancelPopupFrameHold() }
      self.reposition()
    }.store(in: &subscriptions)
    state.$shellExpanded.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] _ in
      guard let self else { return }
      self.reposition()
      self.requestPointerUpdate()
    }.store(in: &subscriptions)
    state.$popupRevealed.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] _ in
      self?.requestPointerUpdate()
    }.store(in: &subscriptions)
    state.$shellHitTestExpanded.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] _ in
      self?.requestPointerUpdate()
    }.store(in: &subscriptions)
    state.$popupInputCaptured.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] _ in
      self?.requestPointerUpdate()
    }.store(in: &subscriptions)
    // `headlineRevealed` changes the compact Island width during hover. Reuse
    // the same placement pass so a left/right-only Island stays anchored to
    // its notch edge instead of growing toward the opposite side.
    state.$headlineRevealed.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] _ in
      self?.reposition()
    }.store(in: &subscriptions)
    state.$popupHeight.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] _ in
      guard let self else { return }
      // The detail view stays mounted while compact, so its usual size is
      // already known before an opening transition begins. Ignore a late
      // measurement until the reveal completes to avoid a second panel jump.
      if !self.state.expanded || self.state.popupInteractionEnabled {
        self.pendingPopupHeightReposition = false
        self.reposition()
      } else {
        self.pendingPopupHeightReposition = true
      }
    }.store(in: &subscriptions)
    // New values may change the digit count or add a quota. The sparkle also
    // occupies space. Resize the bounded host once after a batch of updates.
    let refreshChanges = Publishers.CombineLatest4(
      store.$refreshing, store.$refreshingCost, store.$animationPreviewActive, store.$randomRefreshAnimation)
    store.$readings.map { _ in () }
      .merge(with: refreshChanges.map { _ in () })
      .filter { [weak self] in self?.dashboardPresentationActive == true }
      .debounce(for: .milliseconds(16), scheduler: RunLoop.main)
      .sink { [weak self] in self?.reposition() }
      .store(in: &subscriptions)
    observers.append(
      NotificationCenter.default.addObserver(
        forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
      ) { [weak self] _ in Task { @MainActor in self?.reposition() } })
    for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
      observers.append(
        DistributedNotificationCenter.default().addObserver(
          forName: NSNotification.Name(name), object: nil, queue: .main
        ) { [weak self] notification in
          Task { @MainActor in
            self?.locked = notification.name.rawValue.hasSuffix("IsLocked")
            self?.reposition()
          }
        })
    }
    let eventMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown]
    if let monitor = NSEvent.addGlobalMonitorForEvents(
      matching: eventMask.union(.keyDown),
      handler: { [weak self] event in
        Task { @MainActor in
          guard let self else { return }
          if event.type == .keyDown {
            // Keyboard shortcuts consult `hovering` immediately; keep that
            // one low-frequency path synchronous while pointer movement is
            // coalesced below.
            self.updatePointer()
          } else {
            self.requestPointerUpdate()
          }
          let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
          if event.type == .keyDown,
            event.keyCode == 15,
            modifiers.contains(.command),
            self.state.hovering || self.panel.isKeyWindow,
            !self.store.refreshing,
            !self.store.demoMode
          {
            self.refreshFromIsland()
          }
        }
      })
    {
      monitors.append(monitor)
    }
    if let monitor = NSEvent.addLocalMonitorForEvents(
      matching: eventMask.union([.keyDown, .leftMouseUp]),
      handler: { [weak self] event in
        // A panel that was dismissed or stopped receiving events can miss its
        // mouse-up. Clear the old press before processing a different window.
        if let self, event.type == .leftMouseDown
          || (event.type == .leftMouseUp && event.window !== self.panel)
        {
          self.cancelPanelPress()
        }
        if event.type == .leftMouseUp, let self, self.consumedHeadlinePress {
          self.consumedHeadlinePress = false
          return nil
        }
        // Route native popup controls before activation or hover updates can alter their layout.
        if let self, event.window === self.panel,
          event.type == .leftMouseDown || event.type == .leftMouseUp
        {
          let point = self.panel.convertPoint(toScreen: event.locationInWindow)
          let y = self.panel.frame.maxY - point.y
          if event.type == .leftMouseDown, y >= 0, y <= self.state.headlineHeight {
            let layout = self.state.layout(
              self.store.preferences, expanded: self.state.shellHitTestExpanded)
            let x = point.x - self.panel.frame.midX - layout.contentOffsetX + layout.width / 2
            if x >= 0, x <= layout.width {
              self.consumedHeadlinePress = true
              self.handleHeadlineClick(count: event.clickCount)
              return nil
            }
          }
          let hit = (self.panel.contentView as? IslandHost)?.popupButton(atScreenPoint: point)
          // AppKit needs the actual Settings press to activate the application
          // before its action transfers focus from the panel to the dashboard.
          if event.type == .leftMouseDown,
            let button = hit as? IslandPopupButton, button.usesNativeMouseTracking
          {
            self.cancelCollapse()
            return event
          }
          if event.type == .leftMouseDown, let button = hit {
            self.cancelCollapse()
            self.pressedPopupButton = button
            button.highlight(button.isEnabled)
            return nil
          }
          if event.type == .leftMouseUp, let button = self.pressedPopupButton {
            self.pressedPopupButton = nil
            button.highlight(false)
            if hit === button, button.isEnabled { button.performClick(nil) }
            return nil
          }
        }

        if event.type == .keyDown,
          event.keyCode == 15,
          event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.command),
          let self,
          event.window === self.panel,
          !self.store.refreshing,
          !self.store.demoMode
        {
          self.refreshFromIsland()
          return nil
        }
        if event.type == .keyDown && event.keyCode == 53 {
          self?.setExpanded(false)
          self?.state.pinned = false
        }
        self?.requestPointerUpdate()
        if event.type == .leftMouseDown, let self,
          event.window === self.panel, self.panel.canBecomeKey
        {
          // Preserve Island keyboard shortcuts when Settings is closed.
          NSApp.activate()
          self.panel.makeKeyAndOrderFront(nil)
        }
        return event
      })
    {
      monitors.append(monitor)
    }
    // Keep a lightweight fallback poll active. Global event monitors can omit
    // synthesized events or stop delivering after an input-permission change.
    pointerTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
      Task { @MainActor in
        guard let self, self.store.preferences.isIslandVisible, !self.locked else { return }
        self.requestPointerUpdate()
      }
    }
    musicPlaybackTask = Task { @MainActor [weak self] in
      while !Task.isCancelled {
        let active = self?.updateMusicPlayback() ?? false
        do { try await Task.sleep(for: .milliseconds(active ? 120 : 500)) } catch { return }
      }
    }
    reposition()
  }

  deinit {
    collapseTask?.cancel()
    popupFrameHoldTask?.cancel()
    widthHoldTask?.cancel()
    popupRevealTask?.cancel()
    shellCollapseTask?.cancel()
    popupInteractionTask?.cancel()
    musicPlaybackTask?.cancel()
    pointerTimer?.invalidate()
    monitors.forEach(NSEvent.removeMonitor)
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
      DistributedNotificationCenter.default().removeObserver(observer)
    }
  }
  private func updateMusicPlayback() -> Bool {
    let enabled = store.preferences.isIslandVisible && store.preferences.musicWaveStyle != .off && !locked
    state.musicMeter.setEnabled(enabled)
    let playing = enabled && state.musicMeter.hasRecentAudio
    if state.musicPlaying != playing {
      if playing {
        state.randomMusicStyle = MusicWaveStyle.allCases.filter { $0 != .off && $0 != .random }
          .randomElement() ?? .bars
      }
      state.musicPlaying = playing
    }
    return enabled
  }

  var notificationAnchor: (screen: NSScreen, centerX: CGFloat, bottomY: CGFloat)? {
    guard panel.isVisible, store.preferences.isIslandVisible, !locked,
      let screen = panel.screen
    else { return nil }
    let popupHeight = state.popupRevealed ? state.popupHeight : 0
    return (screen, screen.frame.midX + state.layout(store.preferences).horizontalOffset,
            panel.frame.maxY - state.headlineHeight - popupHeight)
  }

  /// Grow immediately, but keep the previous drawing area until the shell
  /// finishes shrinking. A second change during the animation replaces the target.
  private func boundedPanelWidth(_ target: CGFloat, on screen: NSScreen) -> CGFloat {
    if boundedWidthTarget != target {
      widthHoldTask?.cancel()
      widthHoldTask = nil
      if boundedWidthTarget != nil, panel.screen == screen, panel.frame.width > target,
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      {
        widthHoldTask = Task { @MainActor [weak self] in
          do { try await Task.sleep(for: IslandState.popupFrameHoldDelay) } catch { return }
          guard let self, !Task.isCancelled else { return }
          self.widthHoldTask = nil
          self.reposition()
        }
      }
      boundedWidthTarget = target
    }
    guard widthHoldTask != nil else { return target }
    return min(screen.frame.width, max(panel.frame.width, target))
  }

  func reposition() {
    let screens = NSScreen.screens
    let screen =
      screens.first { String($0.displayID) == store.preferences.screenID }
      ?? screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    guard let screen else { return }
    let safe = screen.safeAreaInsets.top
    let screenFrame = screen.frame
    let scale = max(screen.backingScaleFactor, 1)
    let notchLeft: CGFloat
    let notchRight: CGFloat
    // Use the actual gap between menu-bar regions, including its center,
    // rather than assuming the hardware notch is exactly screen-centered.
    if safe > 0,
      let left = screen.auxiliaryTopLeftArea,
      let right = screen.auxiliaryTopRightArea,
      right.minX > left.maxX
    {
      // The panel is rendered in points while the physical notch edges are
      // ultimately rasterized in backing pixels. Snap both measured edges to
      // that grid before deriving the width and center, so a fractional screen
      // coordinate cannot leave the overlay one physical pixel off the notch.
      func pixelAligned(_ value: CGFloat) -> CGFloat {
        (value * scale).rounded() / scale
      }
      notchLeft = pixelAligned(left.maxX) - screenFrame.minX
      notchRight = pixelAligned(right.minX) - screenFrame.minX
    } else {
      let fallbackWidth: CGFloat = safe > 0 ? 200 : 50
      notchLeft = (screenFrame.width - fallbackWidth) / 2
      notchRight = notchLeft + fallbackWidth
    }
    let topHeight = max(
      26,
      IslandGeometry.menuHeight(
        safeTop: safe, visibleDelta: screenFrame.maxY - screen.visibleFrame.maxY,
        statusBar: NSStatusBar.system.thickness))
    let metrics = IslandState.ScreenMetrics(
      size: screenFrame.size, notchLeft: notchLeft, notchRight: notchRight,
      notchHeight: safe, topHeight: topHeight,
      displayScale: scale)
    if state.screenMetrics != metrics { state.screenMetrics = metrics }
    // The presentation flag tracks the pending open and the latest published
    // state. During @Published delivery the store still holds its previous value.
    let fullScreenPanel = !dashboardPresentationActive
    // While Settings is open, keep the Island above the window in a small,
    // centered panel. A full-screen transparent panel must either consume the
    // sidebar's first click or ignore all mouse movement. This bounded panel
    // can receive hover directly while leaving the sidebar untouched.
    let width: CGFloat
    let x: CGFloat
    if fullScreenPanel {
      widthHoldTask?.cancel()
      widthHoldTask = nil
      boundedWidthTarget = nil
      width = screenFrame.width
      x = screenFrame.minX
    } else {
      // The bounded panel stays anchored at the physical notch while side-only
      // Islands grow. Its extra width makes room for the content's animated
      // side compensation, so the attaching notch edge never drifts mid-hover.
      let layout = state.layout(store.preferences)
      let target = min(screenFrame.width, max(760, layout.width + abs(layout.sideDifference) + 40))
      width = boundedPanelWidth(target, on: screen)
      let islandCenterX = screenFrame.midX + layout.horizontalOffset
      let hostCenterX = islandCenterX - layout.sideDifference / 2
      let proposedX = hostCenterX - width / 2
      x = min(max(proposedX, screenFrame.minX), screenFrame.maxX - width)
    }
    let targetHeight = fullScreenPanel
      ? screenFrame.height
      : min(screenFrame.height, max(state.headlineHeight, state.height + state.bottomClearance))
    let height: CGFloat
    if !fullScreenPanel, !state.expanded, let popupFrameHoldHeight {
      height = max(targetHeight, popupFrameHoldHeight)
    } else {
      height = targetHeight
    }
    let y = fullScreenPanel
      ? screenFrame.minY - store.preferences.verticalOffset
      : screenFrame.maxY - store.preferences.verticalOffset - height
    let frame = NSRect(x: x, y: y, width: width, height: height)
    // With Settings open the hosting panel is deliberately bounded so it
    // never consumes a sidebar click. Keep it anchored at the notch instead
    // of the changing Island center; SwiftUI then animates width and offset in
    // one transaction while the physical attachment edge remains stationary.
    // If it reaches a screen edge, retain the remaining offset inside the host
    // so rendering and hit testing stay in sync.
    panel.setFrame(frame, display: true)
    let centerOffset = screenFrame.midX - panel.frame.midX
    if state.panelCenterOffsetX != centerOffset { state.panelCenterOffsetX = centerOffset }
    if store.preferences.isIslandVisible && !locked {
      // Keep the headline visible above Settings, including after preference
      // changes reposition the panel. Hit testing passes through outside it.
      panel.orderFrontRegardless()
    } else {
      panel.orderOut(nil)
    }
    updatePointer()
  }
  /// Toggles the transient detail popup requested from Settings. It never
  /// changes the popup's pin state, so the normal hover-dismiss behavior stays
  /// intact after the detail is shown.
  func toggleDetails() {
    guard store.preferences.islandHeadlinePlacement != nil,
      store.preferences.detailInteraction != .none
    else { return }
    if !store.preferences.showIsland { store.preferences.showIsland = true }

    if state.expanded {
      setExpanded(false)
      state.pinned = false
    } else {
      cancelCollapse()
      cancelPopupFrameHold()
      state.headlineRevealed = true
      setExpanded(true)
      state.pinned = false
    }
    reposition()
  }

  func toggleExpanded() {
    toggleDetails()
  }
  func prepareForDashboardPresentation() {
    panel.level = .popUpMenu
    // Convert to the bounded top panel before Settings is created. This makes
    // the first sidebar click independent of Combine/AppKit scheduling while
    // preserving direct hover delivery to the visible Island.
    panel.ignoresMouseEvents = true
    dashboardPresentationActive = true
    cancelPanelPress()
    cancelCollapse()
    setExpanded(false, animatingCollapse: false)
    state.pinned = false
    state.hovering = false
    reposition()
  }
  private func cancelCollapse() {
    collapseGeneration &+= 1
    collapseTask?.cancel()
    collapseTask = nil
  }

  /// Updates the expanded state while preserving a bounded host panel for the
  /// duration of a real popup removal animation. Programmatic resets (opening
  /// Settings, hiding the Island, disabling details) intentionally skip it.
  private func setExpanded(
    _ expanded: Bool,
    animatingCollapse: Bool = true,
    collapseHeadline: Bool = false
  ) {
    guard state.expanded != expanded else {
      // A programmatic reset may arrive after the state has already become
      // compact but before a previous removal hold expires.
      if !expanded && !animatingCollapse {
        cancelPopupFrameHold()
        cancelPopupReveal()
        cancelShellCollapse()
        state.popupRevealed = false
        state.shellExpanded = false
        state.shellHitTestExpanded = false
        state.popupInputCaptured = false
        state.popupInteractionEnabled = false
        pendingPopupHeightReposition = false
      }
      if !expanded && collapseHeadline { compactShell(collapseHeadline: true) }
      return
    }
    if expanded {
      cancelCollapse()
      cancelPopupFrameHold()
      cancelShellCollapse()
      cancelPopupReveal()
      state.popupInteractionEnabled = false
      state.popupRevealed = false
      state.shellHitTestExpanded = false
      state.popupInputCaptured = false
      state.shellExpanded = true
      state.expanded = true
      store.menuOpened()
      beginPopupRevealAfterShellExpansion()
    } else {
      let hadVisiblePopup = state.popupRevealed
      cancelPopupReveal()
      cancelPopupInteraction()
      state.popupInteractionEnabled = false
      state.popupRevealed = false
      if animatingCollapse && hadVisiblePopup && animatesPopup {
        beginPopupFrameHoldForCollapse()
        collapseShellAfterPopupRetracts(collapseHeadline: collapseHeadline)
      } else {
        cancelPopupFrameHold()
        cancelShellCollapse()
        state.shellHitTestExpanded = false
        state.popupInputCaptured = false
        compactShell(collapseHeadline: collapseHeadline)
      }
      state.expanded = false
      pendingPopupHeightReposition = false
    }
  }

  private var animatesPopup: Bool {
    store.preferences.popupAnimation == .pop
      && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  }

  /// The horizontal shell finishes first. The detail viewport is then the only
  /// element that changes vertically, so the popup reads as a top-down reveal
  /// instead of a uniformly growing card.
  private func beginPopupRevealAfterShellExpansion() {
    guard animatesPopup else {
      state.popupRevealed = true
      state.shellHitTestExpanded = true
      state.popupInputCaptured = true
      state.popupInteractionEnabled = true
      if pendingPopupHeightReposition {
        pendingPopupHeightReposition = false
        reposition()
      }
      return
    }
    popupRevealGeneration &+= 1
    let generation = popupRevealGeneration
    popupRevealTask?.cancel()
    popupRevealTask = Task { @MainActor [weak self] in
      do { try await Task.sleep(for: IslandState.shellAnimationDelay) } catch { return }
      guard let self,
        self.popupRevealGeneration == generation,
        self.state.expanded,
        self.state.shellExpanded
      else { return }
      self.popupRevealTask = nil
      // The final content height can arrive asynchronously from SwiftUI. Size
      // the transparent host before the first visible popup frame so its top
      // anchor stays fixed and the final rows never snap into place late.
      if self.pendingPopupHeightReposition {
        self.pendingPopupHeightReposition = false
        self.reposition()
      }
      self.state.popupRevealed = true
      self.state.shellHitTestExpanded = true
      self.state.popupInputCaptured = true
      self.enablePopupInteractionAfterReveal()
    }
  }

  private func cancelPopupReveal() {
    popupRevealGeneration &+= 1
    popupRevealTask?.cancel()
    popupRevealTask = nil
  }

  private func collapseShellAfterPopupRetracts(collapseHeadline: Bool) {
    guard animatesPopup else {
      state.shellHitTestExpanded = false
      state.popupInputCaptured = false
      compactShell(collapseHeadline: collapseHeadline)
      return
    }
    shellCollapseGeneration &+= 1
    let generation = shellCollapseGeneration
    shellCollapseTask?.cancel()
    shellCollapseTask = Task { @MainActor [weak self] in
      guard let self,
        self.shellCollapseGeneration == generation,
        !self.state.expanded
      else { return }
      // Height, width and headline compact together on one curve so the
      // contraction reads as a single continuous motion instead of stages.
      self.state.popupInputCaptured = false
      self.compactShell(collapseHeadline: collapseHeadline)
      do {
        try await Task.sleep(for: .seconds(IslandState.shellCollapseDuration))
      } catch { return }
      guard self.shellCollapseGeneration == generation, !self.state.expanded else { return }
      self.shellCollapseTask = nil
      self.state.shellHitTestExpanded = false
    }
  }

  private func cancelShellCollapse() {
    shellCollapseGeneration &+= 1
    shellCollapseTask?.cancel()
    shellCollapseTask = nil
  }

  /// The headline must compact on the same curve and duration as the shell
  /// width; placing it instantly makes the content snap while the bar shrinks.
  private func compactShell(collapseHeadline: Bool) {
    let apply = {
      if collapseHeadline { self.state.headlineRevealed = false }
      self.state.shellExpanded = false
    }
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      || (state.shellExpanded && !animatesPopup)
    {
      apply()
    } else {
      withAnimation(IslandState.shellCollapseMotion) { apply() }
    }
  }

  private func enablePopupInteractionAfterReveal() {
    guard animatesPopup else {
      state.popupInteractionEnabled = true
      updatePointer()
      return
    }
    popupInteractionGeneration &+= 1
    let generation = popupInteractionGeneration
    popupInteractionTask?.cancel()
    popupInteractionTask = Task { @MainActor [weak self] in
      // Do not enable native controls until the full-height viewport is drawn.
      do { try await Task.sleep(for: IslandState.popupRevealDelay) } catch { return }
      guard let self,
        self.popupInteractionGeneration == generation,
        self.state.expanded,
        self.state.popupRevealed
      else { return }
      self.popupInteractionTask = nil
      self.state.popupInteractionEnabled = true
      self.updatePointer()
    }
  }

  private func cancelPopupInteraction() {
    popupInteractionGeneration &+= 1
    popupInteractionTask?.cancel()
    popupInteractionTask = nil
  }

  private func beginPopupFrameHoldForCollapse() {
    guard dashboardPresentationActive,
      animatesPopup,
      popupFrameHoldTask == nil,
      panel.frame.height > state.headlineHeight + state.bottomClearance
    else { return }
    popupFrameHoldGeneration &+= 1
    let generation = popupFrameHoldGeneration
    popupFrameHoldHeight = panel.frame.height
    popupFrameHoldTask = Task { @MainActor [weak self] in
      // Keep the host panel just beyond the viewport animation so Settings
      // never clips the final bottom-up frames.
      do { try await Task.sleep(for: IslandState.popupFrameHoldDelay) } catch { return }
      guard let self, self.popupFrameHoldGeneration == generation else { return }
      self.popupFrameHoldTask = nil
      guard !self.state.expanded else { return }
      self.popupFrameHoldHeight = nil
      self.reposition()
    }
  }

  private func cancelPopupFrameHold() {
    popupFrameHoldGeneration &+= 1
    popupFrameHoldTask?.cancel()
    popupFrameHoldTask = nil
    popupFrameHoldHeight = nil
  }

  private func scheduleCollapse() {
    guard !state.popupIsOpening else { return }
    cancelCollapse()
    let generation = collapseGeneration
    collapseTask = Task { @MainActor [weak self] in
      guard let self else { return }
      defer {
        if self.collapseGeneration == generation { self.collapseTask = nil }
      }
      do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
      guard self.collapseGeneration == generation, !self.state.hovering, !self.state.pinned,
        !self.state.popupIsOpening
      else { return }
      self.setExpanded(false, collapseHeadline: true)
    }
  }
  /// Global monitors, the panel-local monitor, and the fallback timer may all
  /// fire for the same pointer movement. Perform at most one geometric hit test
  /// in a run-loop turn while preserving the direct hover path over Settings.
  private func requestPointerUpdate() {
    guard !pointerUpdateScheduled else { return }
    pointerUpdateScheduled = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.pointerUpdateScheduled = false
      self.updatePointer()
    }
  }

  private func updatePointer() {
    guard store.preferences.isIslandVisible, !locked else {
      panel.ignoresMouseEvents = true
      return
    }
    // The panel accepts events only inside the visible Island shape. It can be
    // full-screen or bounded above Settings, so use the panel-local offset
    // established by `reposition()` for the same geometry SwiftUI renders.
    let location = NSEvent.mouseLocation
    let point = CGPoint(x: location.x - panel.frame.midX, y: panel.frame.maxY - location.y)
    let buttonHit = (panel.contentView as? IslandHost)?.popupButton(atScreenPoint: location) != nil
    let inside = buttonHit || state.contains(point, settings: store.preferences)
    panel.ignoresMouseEvents = !inside
    guard inside != state.hovering else {
      if !inside, !state.pinned, collapseTask == nil,
        state.expanded || state.headlineRevealed
      {
        scheduleCollapse()
      }
      return
    }
    state.hovering = inside
    if inside {
      cancelCollapse()
      state.headlineRevealed = true
      if store.preferences.hoverExpand { setExpanded(true) }
    } else if !state.pinned {
      scheduleCollapse()
    } else {
      cancelCollapse()
    }
  }
}

extension NSScreen {
  var displayID: UInt32 {
    (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
  }
}

private final class IslandHost: NSHostingView<IslandView> {
  let state: IslandState
  let store: AppStore
  init(rootView: IslandView, state: IslandState, store: AppStore) {
    self.state = state
    self.store = store
    super.init(rootView: rootView)
  }
  @MainActor required init(rootView: IslandView) { fatalError("Use designated initializer") }
  @MainActor required dynamic init?(coder: NSCoder) { fatalError("Not supported") }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  func popupButton(atScreenPoint point: NSPoint) -> NSButton? {
    guard state.popupRevealed, state.popupInteractionEnabled, let window else { return nil }
    let windowPoint = window.convertPoint(fromScreen: point)
    return popupButton(in: self, windowPoint: windowPoint)
  }

  private func popupButton(in view: NSView, windowPoint: NSPoint) -> NSButton? {
    guard !view.isHidden, view.alphaValue > 0 else { return nil }
    if let button = view as? NSButton,
      button.bounds.contains(button.convert(windowPoint, from: nil))
    {
      return button
    }
    for child in view.subviews.reversed() {
      if let button = popupButton(in: child, windowPoint: windowPoint) { return button }
    }
    return nil
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard store.preferences.isIslandVisible else { return nil }
    // AppKit supplies this point in the superview's coordinate system.
    // NSHostingView is flipped, while the panel's frame view is not.
    let pointInHost = convert(point, from: superview)
    let capturesPopupInput = state.popupInputCaptured
    let interactivePopup = state.popupRevealed && state.popupInteractionEnabled
    if interactivePopup,
      let button = popupButton(in: self, windowPoint: convert(pointInHost, to: nil))
    {
      return button
    }
    let local = CGPoint(
      x: pointInHost.x - bounds.midX,
      y: isFlipped ? pointInHost.y - bounds.minY : bounds.maxY - pointInHost.y)
    guard state.contains(local, settings: store.preferences) else { return nil }
    // During the reveal the visible body should keep hover ownership, but its
    // native buttons must not receive the click that opened the detail panel.
    if capturesPopupInput, !interactivePopup, local.y > state.headlineHeight {
      return self
    }
    return super.hitTest(point)
  }
}
