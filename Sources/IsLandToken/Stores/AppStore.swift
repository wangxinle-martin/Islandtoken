import AppKit
import CryptoKit
import IslandCore
import SwiftUI
import UserNotifications

enum DemoPreset: String, CaseIterable, Identifiable {
  case full = "100%"
  case half = "50%"
  case quarter = "25%"
  case warning = "橙色 · 15%"
  case critical = "红色 · 3%"
  case random = "随机数据"
  var id: String { rawValue }
  var usesRandomData: Bool { self == .random }
  var remaining: Double {
    switch self {
    case .full: 100
    case .half: 50
    case .quarter: 25
    case .warning: 15
    case .critical: 3
    case .random: 50
    }
  }
}

@MainActor
final class AppStore: ObservableObject {
  static let shared = AppStore()
  @Published private(set) var storedPreferences: Preferences
  var preferences: Preferences {
    get { storedPreferences }
    set {
      var corrected = newValue
      corrected.normalize()
      // MenuBarExtra writes its insertion binding during scene reconciliation, even
      // when unchanged. Reject no-op writes BEFORE @Published sends objectWillChange.
      guard corrected != storedPreferences else { return }
      let cadenceChanged = corrected.refreshMinutes != storedPreferences.refreshMinutes
        || corrected.lowPowerMode != storedPreferences.lowPowerMode
      storedPreferences = corrected
      if let data = try? JSONEncoder().encode(corrected) {
        defaults.set(data, forKey: "preferences.v1")
      }
      if cadenceChanged { schedule() }
    }
  }
  @Published var readings: [Provider: UsageReading] = [:]
  @Published private(set) var authorizingBrowserProvider: Provider?
  @Published var samples: [Sample] = []
  @Published var dashboardOpen = false
  @Published var costs: [Provider: CostReading] = [:]
  @Published var costErrors: [Provider: String] = [:]
  @Published var refreshing = false {
    willSet { if newValue && !refreshAnimationActive { chooseRefreshAnimation() } }
  }
  @Published var refreshingCost = false {
    willSet { if newValue && !refreshAnimationActive { chooseRefreshAnimation() } }
  }
  @Published private(set) var animationPreviewActive = false
  @Published private(set) var animationPreviewID = UUID()
  private var animationPreviewTask: Task<Void, Never>?
  var refreshAnimationActive: Bool {
    preferences.refreshAnimation != .none && (refreshing || refreshingCost || animationPreviewActive)
  }

  @Published private(set) var randomRefreshAnimation: RefreshAnimationStyle = .sparkle
  var effectiveRefreshAnimation: RefreshAnimationStyle {
    preferences.refreshAnimation == .random ? randomRefreshAnimation : preferences.refreshAnimation
  }

  private func chooseRefreshAnimation() {
    guard preferences.refreshAnimation == .random else { return }
    randomRefreshAnimation = RefreshAnimationStyle.allCases.filter {
      $0 != .none && $0 != .random
    }.randomElement() ?? .sparkle
  }

  func previewRefreshAnimation() {
    animationPreviewTask?.cancel()
    guard preferences.refreshAnimation != .none else {
      animationPreviewActive = false
      return
    }
    chooseRefreshAnimation()
    animationPreviewID = UUID()
    animationPreviewActive = true
    animationPreviewTask = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(4)) } catch { return }
      self?.animationPreviewActive = false
    }
  }
  @Published var nextRefresh: Date?
  @Published var demoMode = false
  @Published private(set) var demoPreset: DemoPreset = .full
  @Published var notice: String?
  @Published private(set) var resetEvent = UUID()
  @Published private(set) var notificationBanner: String?
  @Published private(set) var agentActive = false
  private let activityMonitor = AgentActivityMonitor()
  private var lastRefreshFinished: Date?
  private var lastMenuOpen: Date?
  private var lastActivityProbe: Date?
  private var cadence: RefreshCadence {
    RefreshCadence(rawValue: preferences.refreshMinutes) ?? .fiveMinutes
  }
  private var lowPower: Bool {
    preferences.lowPowerMode == .on
      || (preferences.lowPowerMode == .automatic && ProcessInfo.processInfo.isLowPowerModeEnabled)
  }
  private var thermalPressure: Bool {
    [.serious, .critical].contains(ProcessInfo.processInfo.thermalState)
  }
  private var automaticInterval: Int? {
    cadence.interval(now: Date(), lastOpen: lastMenuOpen, agentActive: agentActive,
                     lowPower: lowPower, thermalPressure: thermalPressure)
  }
  var effectiveRefreshMinutes: Int { automaticInterval ?? 30 }
  var refreshDescription: String {
    automaticInterval.map { "\($0) 分钟" } ?? "仅手动"
  }

  func menuOpened() {
    guard !demoMode else { return }
    lastMenuOpen = Date()
    if cadence.isAdaptive { schedule() }
    guard preferences.refreshOnOpen, cadence != .manual, !lowPower, !thermalPressure,
      lastRefreshFinished.map({ Date().timeIntervalSince($0) >= 60 }) ?? true
    else { return }
    startAutomaticRefresh()
  }

  private func startAutomaticRefresh() {
    guard !demoMode, !refreshing, automaticRefreshTask == nil, cadence != .manual else { return }
    automaticRefreshTask = Task { [weak self] in
      guard let self else { return }
      defer { if !Task.isCancelled { self.automaticRefreshTask = nil } }
      guard !Task.isCancelled else { return }
      await self.refresh()
      if !Task.isCancelled { await self.refreshCosts() }
    }
  }

  private var dataGeneration = UUID()
  private var refreshTask: Task<Void, Never>?
  private var automaticRefreshTask: Task<Void, Never>?
  // Separate from UI flags: demo switching must not release an in-flight collector.
  private var collectionBusy = false

  private func acquireCollection(generation: UUID) async -> Bool {
    while collectionBusy {
      do { try await Task.sleep(for: .milliseconds(50)) } catch { return false }
      guard generation == dataGeneration, !demoMode else { return false }
    }
    guard generation == dataGeneration, !demoMode, !Task.isCancelled else { return false }
    collectionBusy = true
    return true
  }
  private var notified: [String: Int] = [:]
  private var paceWarningCycle: [String: Date] = [:]
  private var lastCostRefresh: Date?
  private let directory: URL
  private let defaults: UserDefaults
  private var liveReadings: [Provider: UsageReading] = [:]
  private var liveSamples: [Sample] = []

  init(defaults: UserDefaults = .standard, directory: URL? = nil) {
    self.defaults = defaults
    demoPreset = defaults.string(forKey: "demoPreset").flatMap(DemoPreset.init(rawValue:)) ?? .full
    let storeDirectory =
      directory
      ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("IsLandToken")
    let saved = defaults.data(forKey: "preferences.v1")
    var prefs =
      saved.flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
    if saved == nil, !FileManager.default.fileExists(atPath: storeDirectory.path) {
      prefs.refreshMinutes = RefreshCadence.adaptive.rawValue
    }
    prefs.normalize()
    storedPreferences = prefs
    self.directory = storeDirectory
    if let data = try? Data(contentsOf: self.directory.appendingPathComponent("history.json")),
      let value = try? JSONDecoder().decode([Sample].self, from: data)
    {
      samples = value
    }
    if let data = try? Data(contentsOf: self.directory.appendingPathComponent("readings.json")),
      let value = try? JSONDecoder().decode([UsageReading].self, from: data)
    {
      readings = Dictionary(value.map { ($0.provider, $0) }, uniquingKeysWith: { _, new in new })
    }
  }
  func start() {
    if defaults.data(forKey: "preferences.v1") == nil,
      let data = try? JSONEncoder().encode(preferences)
    {
      defaults.set(data, forKey: "preferences.v1")
    }
    schedule(immediate: true)
  }
  func schedule(immediate: Bool = false) {
    refreshTask?.cancel()
    guard !demoMode, let interval = automaticInterval else {
      nextRefresh = nil
      automaticRefreshTask?.cancel()
      automaticRefreshTask = nil
      return
    }
    if immediate, !lowPower || lastRefreshFinished == nil
      || Date().timeIntervalSince(lastRefreshFinished ?? .distantPast) >= Double(interval * 60)
    {
      startAutomaticRefresh()
    }
    if lastRefreshFinished == nil { lastRefreshFinished = Date() }
    refreshTask = Task { [weak self] in
      while !Task.isCancelled {
        guard let self, self.automaticInterval != nil else { return }
        if self.cadence == .agentAware, !self.lowPower, !self.thermalPressure,
          self.lastActivityProbe.map({ Date().timeIntervalSince($0) >= 30 }) ?? true
        {
          self.lastActivityProbe = Date()
          let active = await self.activityMonitor.isActive(providers: self.preferences.providersToFetch)
          guard !Task.isCancelled, !self.demoMode else { return }
          if self.agentActive != active { self.agentActive = active }
        }
        guard let minutes = self.automaticInterval else { return }
        let due = (self.lastRefreshFinished ?? Date()).addingTimeInterval(Double(minutes * 60))
        if self.nextRefresh != due { self.nextRefresh = due }
        let delay = due.timeIntervalSinceNow
        if delay <= 0 { self.startAutomaticRefresh() }
        let recheck = self.cadence.isAdaptive || self.preferences.lowPowerMode == .automatic
        let sleep = delay <= 0 ? 5 : recheck ? min(30, delay) : delay
        do { try await Task.sleep(for: .seconds(sleep)) } catch { return }
      }
    }
  }

  func refresh() async {
    guard !refreshing, !demoMode else { return }
    refreshing = true
    let generation = dataGeneration
    defer { if generation == dataGeneration { refreshing = false } }
    guard await acquireCollection(generation: generation) else { return }
    defer { collectionBusy = false }
    let settings = preferences
    // Run provider collectors sequentially under the shared usage/cost lock.
    let providers = settings.providersToFetch
    var observedSamples = Set(samples.map(\.id))
    for provider in providers {
      guard generation == dataGeneration, !Task.isCancelled else { return }
      let reading: UsageReading
      do {
        reading = try await UsageService.fetch(provider, preferences: settings)
      } catch {
        reading = UsageReading(
          provider: provider, source: "未连接",
          error: (error as? UsageError)?.localizedDescription ?? "采集失败，请检查平台配置。")
      }
      guard generation == dataGeneration, !Task.isCancelled else { return }
      handleNotificationTransitions(old: readings[reading.provider], new: reading)
      if reading.error != nil, var previous = readings[reading.provider] {
        previous.error = reading.error
        readings[reading.provider] = previous
      } else {
        readings[reading.provider] = reading
      }
      if reading.error == nil {
        for window in reading.windows {
          if let used = window.usedPercent, used.isFinite {
            // Cached CLI responses must not create fake new historical observations.
            let sample = Sample(
              provider: reading.provider, windowID: window.id, date: reading.updatedAt,
              used: used)
            if observedSamples.insert(sample.id).inserted { samples.append(sample) }
          }
        }
        alertIfNeeded(reading)
        remindAboutCodexDeadlines(reading)
      }
    }
    guard generation == dataGeneration, !Task.isCancelled else { return }
    let retentionCutoff = Date().addingTimeInterval(-30 * 86400)
    samples = Array(
      samples.filter { $0.date > retentionCutoff }.sorted {
        $0.date < $1.date
      }.suffix(60000))
    persist()
    lastRefreshFinished = Date()
    refreshing = false
  }
  /// Refreshes one provider from its dedicated settings page without collecting every enabled provider.
  func refreshProvider(_ provider: Provider, authorizeBrowserCookies: Bool = false) async {
    guard !refreshing, !demoMode else { return }
    refreshing = true
    if authorizeBrowserCookies { authorizingBrowserProvider = provider }
    let generation = dataGeneration
    defer {
      if generation == dataGeneration {
        authorizingBrowserProvider = nil
        refreshing = false
      }
    }
    guard await acquireCollection(generation: generation) else { return }
    defer { collectionBusy = false }
    let settings = preferences
    let reading: UsageReading
    do {
      reading = try await UsageService.fetch(
        provider, preferences: settings, authorizeBrowserCookies: authorizeBrowserCookies)
    } catch {
      reading = UsageReading(
        provider: provider, source: "未连接",
        error: (error as? UsageError)?.localizedDescription ?? "采集失败，请检查平台配置。")
    }
    guard generation == dataGeneration, !Task.isCancelled else { return }
    handleNotificationTransitions(old: readings[provider], new: reading)
    if reading.error != nil, var previous = readings[provider] {
      previous.error = reading.error
      readings[provider] = previous
    } else {
      readings[provider] = reading
    }
    if reading.error == nil {
      var observed = Set(samples.map(\.id))
      for window in reading.windows where window.usedPercent?.isFinite == true {
        let sample = Sample(
          provider: provider, windowID: window.id, date: reading.updatedAt,
          used: window.usedPercent!)
        if observed.insert(sample.id).inserted { samples.append(sample) }
      }
      alertIfNeeded(reading)
      remindAboutCodexDeadlines(reading)
    }
    let cutoff = Date().addingTimeInterval(-30 * 86400)
    samples = Array(samples.filter { $0.date > cutoff }.sorted { $0.date < $1.date }.suffix(60000))
    persist()
    lastRefreshFinished = Date()
  }
  private func handleNotificationTransitions(old: UsageReading?, new: UsageReading) {
    if new.error == UsageParser.loginExpiredError, old?.error != new.error,
      preferences.notifyLoginExpiry, shouldDeliverQuotaNotification
    {
      deliverQuotaNotification(id: "login-\(new.provider.rawValue)",
        title: T("%@ 登录凭据过期", new.provider.name), body: T(UsageParser.loginExpiredError))
    }
    guard !new.stale(refreshMinutes: effectiveRefreshMinutes) else { return }
    let now = Date()
    let deliver = shouldDeliverQuotaNotification
    var shouldCelebrate = false
    for window in new.windows {
      let key = "\(new.provider.rawValue)-\(window.id)"
      let title = UserFacingText.quotaTitle(window.title)
      let session = window.minutes == 300
      let weekly = window.minutes == 10080
      if preferences.notifyPace, deliver, [.codex, .claude].contains(new.provider),
        let reset = window.resetsAt, reset > now, paceWarningCycle[key] != reset,
        let pace = UsagePaceText.quotaPace(window, provider: new.provider, now: now),
        !pace.willLastToReset, let eta = pace.etaSeconds, eta < reset.timeIntervalSince(now)
      {
        paceWarningCycle[key] = reset
        deliverQuotaNotification(id: "pace-\(key)", title: T("%@ 节奏预警", new.provider.name),
          body: T("%@ 可能在重置前耗尽。", title))
      }
      guard let old, old.accountEmail == new.accountEmail,
        new.updatedAt > old.updatedAt, let previous = old.window(window.id)
      else { continue }
      if session, preferences.notifySessionDepletion, deliver,
        let prior = previous.remainingPercent, let remaining = window.remainingPercent,
        (prior == 0) != (remaining == 0)
      {
        deliverQuotaNotification(id: "session-\(key)",
          title: T(remaining == 0 ? "%@ 会话额度已耗尽" : "%@ 会话额度已恢复", new.provider.name),
          body: T("%@剩余 %d%%。", title, Int(remaining)))
      }
      let resetTimeAdvanced =
        previous.resetsAt.map { $0 <= now && window.resetsAt.map { $0 > now } ?? false }
        ?? false
      let quotaRecovered = previous.usedPercent.map { prior in
        window.usedPercent.map { prior - $0 >= 35 } ?? false
      } ?? false
      guard resetTimeAdvanced || quotaRecovered else { continue }
      let celebration = preferences.resetCelebration
      if preferences.celebrateReset,
        (session && (celebration == .both || celebration == .session))
          || (weekly && (celebration == .both || celebration == .weekly))
      {
        shouldCelebrate = true
      }
      if preferences.notifyQuotaReset, deliver {
        deliverQuotaNotification(id: "reset-\(key)", title: T("%@ 额度已重置", new.provider.name),
          body: T("%@ 已重置。", title))
      }
    }
    if shouldCelebrate { resetEvent = UUID() }
  }
  func refreshCosts() async {
    guard !refreshingCost, !demoMode else { return }
    if let lastCostRefresh, Date().timeIntervalSince(lastCostRefresh) < 60 { return }
    refreshingCost = true
    let generation = dataGeneration
    defer { if generation == dataGeneration { refreshingCost = false } }
    guard await acquireCollection(generation: generation) else { return }
    defer { collectionBusy = false }
    lastCostRefresh = Date()
    costs.removeAll()
    costErrors = Dictionary(
      uniqueKeysWithValues: preferences.providersToFetch.map {
        ($0, "本地采集当前不提供 Token 与费用记录。")
      })
    refreshingCost = false
  }
  func refreshCost(for provider: Provider) async {
    guard !demoMode else { return }
    costs.removeValue(forKey: provider)
    costErrors[provider] = "本地采集当前不提供 Token 与费用记录。"
  }
  func history(provider: Provider, windowID: String) -> [Sample] {
    var recent: [Sample] = []
    recent.reserveCapacity(144)
    for sample in samples.reversed() {
      guard sample.provider == provider && sample.windowID == windowID else { continue }
      recent.append(sample)
      if recent.count == 144 { break }
    }
    return Array(recent.reversed())
  }
  func history(provider: Provider, windowID: String, in range: Range<Date>) -> [Sample] {
    samples.filter {
      $0.provider == provider && $0.windowID == windowID && range.contains($0.date)
    }.sorted { $0.date < $1.date }
  }
  func setDemo(_ value: Bool) {
    guard value != demoMode else { return }
    // Invalidate suspended requests before replacing the active data set.
    dataGeneration = UUID()
    refreshTask?.cancel()
    refreshTask = nil
    automaticRefreshTask?.cancel()
    automaticRefreshTask = nil
    authorizingBrowserProvider = nil
    refreshing = false
    refreshingCost = false
    nextRefresh = nil
    lastCostRefresh = nil
    if value {
      liveReadings = readings
      liveSamples = samples
      demoMode = true
      regenerateDemo()
    } else {
      demoMode = false
      readings = liveReadings
      samples = liveSamples
      liveReadings = [:]
      liveSamples = []
      schedule(immediate: true)
    }
  }
  func setDemoPreset(_ preset: DemoPreset) {
    demoPreset = preset
    defaults.set(preset.rawValue, forKey: "demoPreset")
    if demoMode { regenerateDemo() }
  }
  var demoTint: Color? {
    guard demoMode else { return nil }
    switch demoPreset {
    case .warning: return .orange
    case .critical: return .red
    default: return nil
    }
  }
  private func regenerateDemo() {
    let generatedAt = Date()
    var demoReadings: [Provider: UsageReading] = [:]
    var demoSamples: [Sample] = []
    demoReadings.reserveCapacity(Provider.allCases.count)
    demoSamples.reserveCapacity(
      Provider.allCases.reduce(0) { $0 + ($1 == .antigravity ? 6 : 2) } * 36)
    for provider in Provider.allCases {
      let windowCount = provider == .antigravity ? 6 : 2
      var randomRemaining: [Double] = []
      if demoPreset.usesRandomData {
        randomRemaining.reserveCapacity(windowCount)
        while randomRemaining.count < windowCount {
          let value = Double(Int.random(in: 3...97))
          if !randomRemaining.contains(value) { randomRemaining.append(value) }
        }
      }
      func remaining(at index: Int) -> Double {
        demoPreset.usesRandomData ? randomRemaining[index] : demoPreset.remaining
      }
      var windows = [
        QuotaWindow(
          id: "primary", title: provider == .antigravity ? "Gemini Pro" : "5 小时额度",
          usedPercent: 100 - remaining(at: 0), minutes: 300,
          resetsAt: generatedAt.addingTimeInterval(7200)),
        QuotaWindow(
          id: "secondary", title: provider == .antigravity ? "Claude / GPT" : "7 天额度",
          usedPercent: 100 - remaining(at: 1), minutes: 10080,
          resetsAt: generatedAt.addingTimeInterval(230000)),
      ]
      if provider == .antigravity {
        for group in ["gemini", "3p"] {
          let index = group == "gemini" ? 2 : 4
          windows.append(contentsOf: [
            QuotaWindow(
              id: "antigravity-quota-summary-\(group)-5h", title: "5 小时额度",
              usedPercent: 100 - remaining(at: index),
              minutes: 300, resetsAt: generatedAt.addingTimeInterval(7200)),
            QuotaWindow(
              id: "antigravity-quota-summary-\(group)-weekly", title: "7 天额度",
              usedPercent: 100 - remaining(at: index + 1),
              minutes: 10080, resetsAt: generatedAt.addingTimeInterval(230000)),
          ])
        }
      }
      demoReadings[provider] = UsageReading(
        provider: provider, windows: windows, source: "演示数据", plan: "DEMO")
      for window in windows {
        guard let used = window.usedPercent else { continue }
        let trendStep = demoPreset.usesRandomData ? Double.random(in: 0.35...1.05) : 0.7
        for n in 0..<36 {
          demoSamples.append(
            Sample(
              provider: provider, windowID: window.id,
              date: generatedAt.addingTimeInterval(Double(n - 35) * 300),
              used: max(0, used - Double(35 - n) * trendStep)))
        }
      }
    }
    readings = demoReadings
    samples = demoSamples
  }
  @Published private(set) var requestingNotificationPermission = false

  func requestNotifications() async {
    guard !requestingNotificationPermission else { return }
    requestingNotificationPermission = true
    defer { requestingNotificationPermission = false }
    let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    preferences.notifications = granted
    if !granted { notice = "通知未获授权，可在系统设置 → 通知中开启。" }
  }

  private var shouldDeliverQuotaNotification: Bool {
    preferences.notifications && !demoMode
      && (preferences.notificationTiming == .always || NSApp?.isActive != true)
  }

  private func deliverQuotaNotification(id: String, title: String, body: String) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    if preferences.notificationSound { content.sound = .default }
    if preferences.notificationScreenText { notificationBanner = "\(title)\n\(body)" }
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: "islandtoken-quota-\(id)", content: content, trigger: nil))
  }
  private func alertIfNeeded(_ reading: UsageReading) {
    guard preferences.notifyLowQuota, preferences.notifications,
      !reading.stale(refreshMinutes: effectiveRefreshMinutes)
    else { return }
    for window in reading.windows {
      guard let remaining = window.remainingPercent else { continue }
      let thresholds = switch window.minutes {
      case 300: preferences.sessionNotificationThresholds
      case 10080: preferences.weeklyNotificationThresholds
      default: QuotaNotificationThresholds(warning: preferences.warningPercent, critical: preferences.criticalPercent)
      }
      let level = thresholds.level(remaining: remaining)
      let key = reading.provider.rawValue + window.id
      let prior = notified[key] ?? 0
      notified[key] = level
      guard level > prior, shouldDeliverQuotaNotification else { continue }
      deliverQuotaNotification(
        id: "low-\(key)", title: T("%@ 额度提醒", reading.provider.name),
        body: T("%@剩余 %d%%，请留意重置时间。", UserFacingText.quotaTitle(window.title), Int(remaining)))
    }
  }

  private struct CodexReminderReceipt: Codable {
    let deadline: Date
    let stage: CodexReminderStage
  }

  private func remindAboutCodexDeadlines(_ reading: UsageReading) {
    guard reading.provider == .codex, shouldDeliverQuotaNotification,
      preferences.notifyUpcomingCodexReset || preferences.notifyCodexResetCreditExpiry,
      !reading.stale(refreshMinutes: effectiveRefreshMinutes),
      let account = reading.accountEmail?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
      !account.isEmpty
    else { return }
    let now = Date()
    let receiptsKey = "codexDeadlineReminderReceipts.v1"
    let saved = defaults.data(forKey: receiptsKey)
      .flatMap { try? JSONDecoder().decode([String: CodexReminderReceipt].self, from: $0) } ?? [:]
    var receipts = saved.filter { $0.value.deadline > now }
    var sent = false

    func remind(kind: String, deadline: Date, title: String) {
      guard let stage = CodexReminderStage(deadline: deadline, now: now) else { return }
      let identity = "\(account)\n\(kind)\n\(deadline.timeIntervalSinceReferenceDate)"
      let key = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
      guard stage.rawValue > (receipts[key]?.stage.rawValue ?? 0) else { return }
      receipts[key] = CodexReminderReceipt(deadline: deadline, stage: stage)
      sent = true
      deliverQuotaNotification(
        id: "deadline-\(key)-\(stage.rawValue)", title: title,
        body: T(stage == .hour ? "距离 %@ 不到 1 小时。" : "距离 %@ 不到 24 小时。",
                UserFacingText.dateTime(deadline)))
    }

    if preferences.notifyUpcomingCodexReset {
      for window in reading.windows where window.id == "primary" || window.id == "secondary" {
        guard let minutes = window.minutes, (8_640...11_520).contains(minutes),
          let deadline = window.resetsAt, let remaining = window.remainingPercent, remaining > 0
        else { continue }
        remind(kind: "weekly-\(window.id)", deadline: deadline, title: T("Codex 每周额度即将重置"))
      }
    }
    if preferences.notifyCodexResetCreditExpiry {
      let expiries = reading.resetCredits?.compactMap(\.expiresAt)
        ?? (reading.resetCreditSummary.flatMap { $0.available > 0 ? $0.nextExpiresAt : nil }.map { [$0] } ?? [])
      for deadline in Set(expiries).sorted() {
        remind(kind: "reset-credit", deadline: deadline, title: T("Codex 限额重置卡即将到期"))
      }
    }
    if sent || receipts.count != saved.count {
      let recent = receipts.sorted { $0.value.deadline > $1.value.deadline }.prefix(512)
      let boundedReceipts = Dictionary(uniqueKeysWithValues: recent.map { ($0.key, $0.value) })
      if let data = try? JSONEncoder().encode(boundedReceipts) {
        defaults.set(data, forKey: receiptsKey)
      }
    }
  }
  private func persist() {
    guard !demoMode else { return }
    do {
      try FileManager.default.createDirectory(
        at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      try JSONEncoder().encode(samples).write(
        to: directory.appendingPathComponent("history.json"), options: .atomic)
      let cachedReadings = readings.values.map { reading in
        var cached = reading
        cached.resetCredits = nil
        cached.resetCreditSummary = nil
        return cached
      }
      try JSONEncoder().encode(cachedReadings).write(
        to: directory.appendingPathComponent("readings.json"), options: .atomic)
    } catch { notice = "本地历史保存失败，本次数据仍可查看。" }
  }
  func exportHistory() {
    let panel = NSSavePanel()
    panel.nameFieldStringValue =
      demoMode ? "IsLandToken-DEMO-history.csv" : "IsLandToken-history.csv"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let formatter = ISO8601DateFormatter()
    let text =
      "provider,window,time,used_percent,remaining_percent\n"
      + samples.map {
        "\($0.provider.rawValue),\(csvField($0.windowID)),\(formatter.string(from: $0.date)),\($0.used),\(min(100, max(0, 100 - $0.used)))"
      }.joined(separator: "\n")
    do { try text.write(to: url, atomically: true, encoding: .utf8) } catch {
      notice = "导出失败：\(error.localizedDescription)"
    }
  }
  private func csvField(_ value: String) -> String {
    let safe =
      ["=", "+", "-", "@", "\t", "\r"].contains(where: { value.hasPrefix($0) })
      ? "'" + value : value
    return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
  }
}
