import AppKit
import Combine
import IslandCore
import SwiftUI
import UserNotifications

@main
@MainActor
enum IsLandTokenLauncher {
  private static var singleInstance: SingleInstanceCoordinator?

  static func main() {
    if AppUpdateInstaller.runHelperIfRequested() { return }
    let coordinator = SingleInstanceCoordinator()
    let updateHelper = AppUpdateInstaller.validatedUpdateHelperExecutable()
    guard coordinator.claimPrimaryInstance(ignoringLegacyExecutable: updateHelper) else {
      return
    }
    // Only the primary process may recover or delete a staged update. A second
    // launch can otherwise race the real app and disturb its update transaction.
    singleInstance = coordinator
    AppUpdateInstaller.recoverInterruptedTransactionIfNeeded()
    IsLandTokenApp.main()
  }
}

struct IsLandTokenApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  @StateObject private var store = AppStore.shared
  @AppStorage("interfaceLanguage") private var interfaceLanguage = InterfaceLanguage.chinese.rawValue
  var body: some Scene {
    MenuBarExtra(isInserted: $store.preferences.showMenuBarIcon) {
      let sides = store.preferences.visibleIslandSides
      Group {
        Button(T("展开 / 收起灵动岛")) { delegate.island?.toggleExpanded() }
          .disabled(sides.isEmpty)
        Button(T(store.refreshing ? "正在同步…" : "立即刷新")) {
          Task {
            await store.refresh()
            store.schedule()
          }
        }.disabled(store.refreshing || store.demoMode).keyboardShortcut("r")
        Divider()
        ForEach(Array(sides.enumerated()), id: \.offset) { _, side in
          let headline = side.headlineText(
            reading: store.readings[side.provider], remaining: store.preferences.remaining, revealed: true)
          Text("\(side.provider.name)  \(headline)")
        }
        Divider()
        Toggle(T("显示灵动岛"), isOn: $store.preferences.showIsland)
          .disabled(sides.isEmpty)
        Button(T("设置…")) { delegate.showDashboard() }.keyboardShortcut(",")
        Button(T("关于")) { delegate.showDashboard(selecting: .about) }
        Button(T("退出 IsLandToken")) { NSApp.terminate(nil) }.keyboardShortcut("q")
      }
      .id(interfaceLanguage)
    } label: {
      Image(nsImage: IslandIcon.menuBarImage)
        .renderingMode(.template)
        .resizable()
        .scaledToFit()
        .frame(width: 22, height: 16)
        .accessibilityLabel("IsLandToken")
    }
    .commands {
      // Keep the application menu's Settings command on the same presentation
      // path as the menu-bar and Island controls. A SwiftUI Settings scene can
      // be shown without activating a regular menu-bar app on its first open.
      CommandGroup(replacing: .appSettings) {
        Button(T("设置…")) { delegate.showDashboard() }.keyboardShortcut(",")
      }
    }
  }

}

/// Keeps the first control click actionable when a settings window is opened
/// from a non-activating menu-bar-extra menu.
private final class DashboardHostingView: NSHostingView<DashboardView> {
  private var sidebarControlCleanupScheduled = false

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    scheduleAutomaticSidebarControlRemoval()
  }

  override func layout() {
    super.layout()
    // SwiftUI may install its standard sidebar item after attaching the view.
    scheduleAutomaticSidebarControlRemoval()
  }

  private func scheduleAutomaticSidebarControlRemoval() {
    // Resizing and SwiftUI reconciliation can call layout repeatedly in one
    // run-loop turn. Coalesce those passes into one toolbar inspection.
    guard !sidebarControlCleanupScheduled else { return }
    sidebarControlCleanupScheduled = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.sidebarControlCleanupScheduled = false
      self.removeAutomaticSidebarControls()
    }
  }

  private func removeAutomaticSidebarControls() {
    guard let toolbar = window?.toolbar else { return }
    for (index, item) in toolbar.items.enumerated().reversed()
    where item is NSTrackingSeparatorToolbarItem
      || item.itemIdentifier == .toggleSidebar
      || item.itemIdentifier.rawValue == "com.apple.SwiftUI.navigationSplitView.toggleSidebar"
    {
      toolbar.removeItem(at: index)
    }
  }
}

/// Ensures the first click on a newly presented Settings window is delivered
/// to the SwiftUI control that was clicked, instead of being consumed only to
/// activate the application.
final class DashboardWindow: NSWindow {
  let providerLayoutDrag = IslandProviderLayoutDrag()

  override func resignKey() {
    providerLayoutDrag.cancel()
    super.resignKey()
  }
  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown, !isKeyWindow {
      _ = NSRunningApplication.current.activate(options: [.activateAllWindows])
      makeKeyAndOrderFront(nil)
    }
    if !providerLayoutDrag.handle(event, in: self) {
      super.sendEvent(event)
    }
  }
}

private struct NotificationBannerView: View {
  let text: String
  let dismiss: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var revealed = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 18)
    HStack(spacing: 12) {
      IslandIcon(size: 32)
      Text(text)
        .font(.callout.weight(.medium))
        .frame(maxWidth: .infinity, alignment: .leading)
      Button(action: dismiss) {
        Image(systemName: "xmark")
          .font(.system(size: 11, weight: .semibold))
          .frame(width: 26, height: 26)
          .background(.primary.opacity(0.1), in: Circle())
          .contentShape(Circle())
      }
      .buttonStyle(.plain)
      .settingsPointingHand()
      .accessibilityLabel(T("关闭"))
    }
    .padding(.horizontal, 14)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background { NotificationGlassBackdrop().clipShape(shape) }
    .overlay { shape.strokeBorder(.primary.opacity(0.12)).allowsHitTesting(false) }
    .offset(y: revealed || reduceMotion ? 0 : -18)
    .opacity(revealed || reduceMotion ? 1 : 0)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .clipped()
    .onAppear {
      withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { revealed = true }
    }
  }
}

private struct NotificationGlassBackdrop: NSViewRepresentable {
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = .popover
    view.blendingMode = .behindWindow
    view.state = .active
    return view
  }

  func updateNSView(_ view: NSVisualEffectView, context: Context) {
    view.alphaValue = reduceTransparency ? 1 : 0.76
  }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, UNUserNotificationCenterDelegate {
  static weak var shared: AppDelegate?
  var island: IslandController?
  private var dashboard: NSWindow?
  private var menuObserver: NSObjectProtocol?
  private var wakeObserver: NSObjectProtocol?
  private var languageObserver: NSObjectProtocol?
  private var verificationTimer: Timer?
  private var resetSubscription: AnyCancellable?
  private var notificationBannerSubscription: AnyCancellable?
  private var notificationBannerPanel: NSPanel?
  private var notificationBannerDismissal: Task<Void, Never>?
  private var updateSubscription: AnyCancellable?
  private var appearanceSubscription: AnyCancellable?
  private var appliedAppearance: AppAppearance?
  private var updateWindow: NSWindow?
  private var updateRemindTask: Task<Void, Never>?
  private var notifiedVersions: Set<String> = []
  private var dashboardPresentationPending = false
  private var dashboardPresentationGeneration = 0
  private let confetti = ScreenConfettiOverlayController()
  func applicationDidFinishLaunching(_ notification: Notification) {
    Self.shared = self
    UNUserNotificationCenter.current().delegate = self
    languageObserver = NotificationCenter.default.addObserver(
      forName: UserDefaults.didChangeNotification, object: UserDefaults.standard, queue: .main
    ) { [weak self] _ in
      Task { @MainActor [weak self] in
        self?.updateWindow?.title = T("IsLandToken 更新")
      }
    }
    // A regular application participates in Command-Tab and the Force Quit list.
    NSApp.setActivationPolicy(.regular)
    NSApp.applicationIconImage = IslandIcon.image
    let store = AppStore.shared
    applyAppearance(store.preferences.appearance)
    appearanceSubscription = store.objectWillChange
      .receive(on: DispatchQueue.main)
      .sink { [weak self, weak store] _ in
        guard let self, let store else { return }
        self.applyAppearance(store.preferences.appearance)
      }
    menuObserver = NotificationCenter.default.addObserver(
      forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
    ) { notification in
      MainActor.assumeIsolated {
        guard let menu = notification.object as? NSMenu,
          menu.items.contains(where: { $0.keyEquivalent == "q" && $0.title == T("退出 IsLandToken") })
        else { return }
        store.menuOpened()
      }
    }
    resetSubscription = store.$resetEvent.dropFirst().sink { [weak self] _ in self?.showConfetti() }
    notificationBannerSubscription = store.$notificationBanner.compactMap { $0 }.sink { [weak self] text in
      self?.showNotificationBanner(text)
    }
    island = IslandController(store: store)
    if CommandLine.arguments.contains("--demo") { store.setDemo(true) }
    store.start()
    updateSubscription = AppUpdater.shared.$available.compactMap { $0 }.sink {
      [weak self] release in
      self?.showUpdateNotice(release)
    }
    if AppUpdateInstaller.isValidatedUpdateRelaunch() {
      notifyUpdateCompleted(version: AppUpdater.currentVersion)
    }
    AppUpdater.shared.startAutomaticChecks()
    if store.preferences.openDashboardOnLaunch {
      showDashboard()
    }
    if CommandLine.arguments.contains("--verify-popup") {
      island?.showPopupForVerification()
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
        self?.island?.showPopupForVerification()
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
        guard let panel = self?.island?.panel, let root = panel.contentView else { return }
        var lines: [String] = []
        func inspect(_ view: NSView) {
          if let button = view as? NSButton {
            let center = NSPoint(x: button.bounds.midX, y: button.bounds.midY)
            let windowPoint = button.convert(center, to: nil)
            let parentPoint = root.superview?.convert(windowPoint, from: nil) ?? windowPoint
            let hit = root.hitTest(parentPoint)
            let screen = panel.convertPoint(toScreen: windowPoint)
            lines.append(
              "\(button.title): screen=\(screen), hit=\(String(describing: hit)), matches=\(hit === button)"
            )
          }
          view.subviews.forEach(inspect)
        }
        inspect(root)
        try? lines.joined(separator: "\n").write(
          toFile: "/tmp/island-hit-test.txt", atomically: true, encoding: .utf8)
      }

    }
    if let index = CommandLine.arguments.firstIndex(of: "--verify-launch"),
      CommandLine.arguments.count > index + 1
    {
      let output = URL(fileURLWithPath: CommandLine.arguments[index + 1])
      showDashboard()
      // A live process is insufficient: this timer must execute AFTER scene reconciliation.
      verificationTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) {
        [weak self] _ in
        MainActor.assumeIsolated {
          let islandPanelIsBounded: Bool
          if let panel = self?.island?.panel, panel.isVisible,
            let screen = panel.screen ?? self?.dashboard?.screen ?? NSScreen.main
          {
            islandPanelIsBounded = panel.frame.height < screen.frame.height - 1
          } else {
            islandPanelIsBounded = true
          }
          guard let dashboard = self?.dashboard, dashboard.isVisible,
            NSApp.activationPolicy() == .regular,
            NSApp.isActive,
            dashboard.isKeyWindow, dashboard.isMainWindow,
            dashboard.firstResponder != nil, dashboard.firstResponder !== dashboard,
            dashboard.contentView?.acceptsFirstMouse(for: nil) == true,
            NSApp.applicationIconImage != nil,
            dashboard.toolbar?.items.contains(where: { $0 is NSTrackingSeparatorToolbarItem }) == false,
            islandPanelIsBounded
          else { return }
          try? Data("main-runloop-responsive\n".utf8).write(to: output, options: .atomic)
          self?.verificationTimer = nil
        }
      }
    }
    wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
    ) { _ in
      Task { @MainActor in AppStore.shared.schedule(immediate: true) }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
      if !AppUpdateInstaller.handleLaunchAcknowledgementIfRequested() {
        AppUpdateInstaller.commitRecoveredTransactionIfNeeded()
      }
    }
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    guard notification.request.identifier.hasPrefix("islandtoken-quota-") else { return [] }
    return notification.request.content.sound == nil ? [.banner, .list] : [.banner, .list, .sound]
  }

  func previewNotificationBanner() {
    showNotificationBanner(T("屏幕文字提醒预览"))
  }

  private func showNotificationBanner(_ text: String) {
    let anchor = island?.notificationAnchor
    let screen = anchor?.screen
      ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    guard let bounds = screen?.visibleFrame else { return }
    dismissNotificationBanner()
    let width = min(430, bounds.width - 32)
    let height: CGFloat = 60
    let centerX = anchor?.centerX ?? bounds.midX
    let x = min(max(bounds.minX + 8, centerX - width / 2), bounds.maxX - width - 8)
    let top = min(bounds.maxY, anchor.map { $0.bottomY - 5 } ?? (bounds.maxY - 28))
    let frame = NSRect(x: x, y: max(bounds.minY + 8, top - height), width: width, height: height)
    let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.isReleasedWhenClosed = false
    panel.hidesOnDeactivate = false
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.contentView = NSHostingView(rootView: NotificationBannerView(text: text) { [weak self] in
      self?.dismissNotificationBanner()
    })
    notificationBannerPanel = panel
    panel.orderFrontRegardless()
    notificationBannerDismissal = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(5)) } catch { return }
      self?.dismissNotificationBanner()
    }
  }

  private func dismissNotificationBanner() {
    notificationBannerDismissal?.cancel()
    notificationBannerDismissal = nil
    notificationBannerPanel?.orderOut(nil)
    notificationBannerPanel = nil
  }
  func showConfetti() {
    let preferences = AppStore.shared.preferences
    confetti.play(
      originInScreen: nil,
      colors: [
        preferences.providerColor(preferences.left.provider),
        preferences.providerColor(preferences.right.provider),
      ])
  }
  func previewUpdateNotice() {
    let release = AppUpdater.shared.available ?? AppUpdater.Release(
      tag_name: AppUpdater.tagPrefix + "9.9.9",
      html_url: URL(string: "https://github.com/\(AppUpdater.repository)/releases")!,
      body: """
      ### 中文

      - 预览更新内容展示区域，支持中英文自动匹配与滚动查看。
      - 点击「稍候提醒」后将在 1 小时后再次弹出更新提示。

      ### English

      - Preview of the release notes area with automatic Chinese/English matching and scrolling.
      - Clicking Remind in 1 Hour schedules the update prompt again after 1 hour.
      """,
      draft: false,
      prerelease: false,
      assets: [])
    presentUpdateNotice(release)
  }

  private func showUpdateNotice(_ release: AppUpdater.Release) {
    guard notifiedVersions.insert(release.version).inserted else { return }
    presentUpdateNotice(release)
  }

  private func presentUpdateNotice(_ release: AppUpdater.Release) {
    updateRemindTask?.cancel()
    updateRemindTask = nil
    updateWindow?.close()
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 440, height: 340),
      styleMask: [.titled, .closable, .miniaturizable], backing: .buffered,
      defer: false)
    window.title = T("IsLandToken 更新")
    window.isReleasedWhenClosed = false
    window.level = .normal
    window.contentView = NSHostingView(
      rootView: UpdateNoticeView(release: release) { [weak self, weak window] in
        window?.close()
        self?.scheduleUpdateReminder(for: release)
      })
    window.center()
    updateWindow = window
    window.makeKeyAndOrderFront(nil)
  }

  private func scheduleUpdateReminder(for release: AppUpdater.Release) {
    updateRemindTask?.cancel()
    updateRemindTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(3600))
      guard !Task.isCancelled, let self, !AppUpdater.shared.installing else { return }
      let target = AppUpdater.shared.available ?? release
      self.presentUpdateNotice(target)
    }
  }
  private func notifyUpdateCompleted(version: String) {
    let center = UNUserNotificationCenter.current()
    let deliver = {
      let content = UNMutableNotificationContent()
      content.title = T("IsLandToken 更新完成")
      content.body = T("已成功安装并启动 IsLandToken %@。", version)
      content.sound = .default
      center.add(
        UNNotificationRequest(
          identifier: "islandtoken-update-completed-\(version)", content: content, trigger: nil))
    }
    center.getNotificationSettings { settings in
      switch settings.authorizationStatus {
      case .authorized, .provisional, .ephemeral:
        deliver()
      case .notDetermined:
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
          if granted { deliver() }
        }
      default:
        break
      }
    }
  }
  func applicationWillTerminate(_ notification: Notification) {
    if let menuObserver { NotificationCenter.default.removeObserver(menuObserver) }
    AppUpdater.shared.stopAutomaticChecks()
    if let languageObserver { NotificationCenter.default.removeObserver(languageObserver) }
  }

  private func finishDashboardPresentation(_ dashboard: NSWindow) {
    guard dashboard.isVisible else {
      dashboardPresentationPending = false
      return
    }
    dashboard.contentView?.layoutSubtreeIfNeeded()
    if !dashboard.isKeyWindow { dashboard.makeKeyAndOrderFront(nil) }
    if !dashboard.isMainWindow { dashboard.makeMain() }
    if dashboard.firstResponder == nil || dashboard.firstResponder === dashboard {
      dashboard.makeFirstResponder(dashboard.contentView)
    }
    // Activation may complete after both the initial presentation and its
    // deferred retry. Keep the activation callback armed until focus lands.
    dashboardPresentationPending = !NSApp.isActive || !dashboard.isKeyWindow
  }

  private func presentDashboard(_ dashboard: NSWindow) {
    dashboardPresentationPending = true
    if dashboard.isMiniaturized { dashboard.deminiaturize(nil) }
    dashboard.contentView?.layoutSubtreeIfNeeded()
    // AppKit transfers key status to Settings while the bounded Island panel stays onscreen.
    _ = NSRunningApplication.current.activate(options: [.activateAllWindows])
    NSApp.activate()
    dashboard.makeKeyAndOrderFront(nil)
    finishDashboardPresentation(dashboard)
    // applicationDidBecomeActive is a one-shot edge that can be missed when
    // Settings opens from the menu bar/Island while another app is frontmost.
    // Re-assert focus on the next main-queue turn regardless of that edge so a
    // visible-but-not-key window cannot leave the sidebar unclickable until the
    // user manually switches away and back.
    let generation = dashboardPresentationGeneration
    DispatchQueue.main.async { [weak self, weak dashboard] in
      guard let self, let dashboard,
        self.dashboard === dashboard,
        self.dashboardPresentationGeneration == generation,
        dashboard.isVisible
      else { return }
      self.finishDashboardPresentation(dashboard)
    }
  }

  private func requestDashboardPresentation(_ dashboard: NSWindow) {
    dashboardPresentationGeneration &+= 1
    let generation = dashboardPresentationGeneration
    // Menu items and Island buttons can call this while AppKit is still tracking
    // the opening press. Let that tracking finish before handing off key status.
    RunLoop.main.perform(inModes: [.default]) { [weak self, weak dashboard] in
      MainActor.assumeIsolated {
        guard let self, let dashboard,
          self.dashboard === dashboard,
          self.dashboardPresentationGeneration == generation
        else { return }
        self.presentDashboard(dashboard)
      }
    }
  }

  /// Brings an already-open settings window forward without collapsing the
  /// Island detail popup that initiated the request.
  private func applyAppearance(_ appearance: AppAppearance) {
    guard appliedAppearance != appearance else { return }
    appliedAppearance = appearance
    switch appearance {
    case .system:
      NSApp.appearance = nil
    case .light:
      NSApp.appearance = NSAppearance(named: .aqua)
    case .dark:
      NSApp.appearance = NSAppearance(named: .darkAqua)
    }
  }

  func focusDashboard() {
    guard let dashboard, dashboard.isVisible else { return }
    requestDashboardPresentation(dashboard)
  }

  func showDashboard(selecting page: SettingsPage? = nil) {
    guard let island else { return }
    island.prepareForDashboardPresentation()
    if dashboard == nil {
      let window = DashboardWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1080, height: 790),
        styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
        defer: false)
      // Hover cursors over drag sources are driven from mouse-moved events.
      window.acceptsMouseMovedEvents = true
      window.delegate = self
      window.title = "IsLandToken"
      window.titleVisibility = .hidden
      // The unified split toolbar tracks the sidebar divider when resized.
      window.toolbarStyle = .unified
      // Let AppKit draw its adaptive titlebar material. A transparent titlebar
      // with a clear window background leaves the toolbar visually empty.
      window.titlebarAppearsTransparent = false
      window.isOpaque = true
      window.backgroundColor = .windowBackgroundColor
      window.isReleasedWhenClosed = false
      // Keep Settings on the standard application window level so AppKit can
      // make it key and route the first sidebar click normally. The Island
      // panel only accepts hits inside its visible shape.
      window.level = .normal
      // The hosting view must remain the window root: SwiftUI registers this
      // view's toolbar items with the NSWindow. The root DashboardView paints
      // the adaptive system material itself.
      let host = DashboardHostingView(
        rootView: DashboardView(
          store: .shared,
          islandState: island.state,
          initialSelection: page.map(SidebarSelection.page) ?? .page(.general)))
      window.contentView = host
      window.initialFirstResponder = host
      window.setFrameAutosaveName("IsLandToken.dashboard")
      window.center()
      dashboard = window
    }
    AppStore.shared.dashboardOpen = true
    if let page {
      NotificationCenter.default.post(name: .selectSettingsPage, object: page)
    }
    if let dashboard { requestDashboardPresentation(dashboard) }
  }
  func applicationDidBecomeActive(_ notification: Notification) {
    guard dashboardPresentationPending, let dashboard else { return }
    finishDashboardPresentation(dashboard)
  }
  func windowWillClose(_ notification: Notification) {
    guard let closingDashboard = notification.object as? NSWindow,
      closingDashboard === dashboard
    else { return }
    // Clear our reference before the deferred state update. A reopen that is
    // queued in the same run-loop turn creates a new window and advances the
    // presentation generation, so this old close cannot hide the Island again.
    let generation = dashboardPresentationGeneration
    dashboard = nil
    dashboardPresentationPending = false
    DispatchQueue.main.async { [weak self] in
      guard let self,
        self.dashboard == nil,
        self.dashboardPresentationGeneration == generation
      else { return }
      AppStore.shared.dashboardOpen = false
    }
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    showDashboard()
    return true
  }
}
