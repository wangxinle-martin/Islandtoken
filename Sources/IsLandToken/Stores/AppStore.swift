import AppKit
import CryptoKit
import IslandCore
import SwiftUI
import UserNotifications

enum DemoData {
  case defaults, preset
}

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
      // MenuBarExtra writes its insertion binding back during scene reconciliation.
      guard newValue != storedPreferences else { return }
      var corrected = newValue
      corrected.normalize()
      guard corrected != storedPreferences else { return }
      let cadenceChanged = corrected.refreshMinutes != storedPreferences.refreshMinutes
        || corrected.lowPowerMode != storedPreferences.lowPowerMode
      let networkChanged = corrected.checkBaidu != storedPreferences.checkBaidu
        || corrected.checkGoogle != storedPreferences.checkGoogle
      storedPreferences = corrected
      if networkChanged { checkConnectivity() }
      if let data = try? JSONEncoder().encode(corrected) {
        defaults.set(data, forKey: "preferences.v1")
      }
      if cadenceChanged { schedule() }
    }
  }
  @Published var readings: [Provider: UsageReading] = [:]
  @Published private(set) var authorizingBrowserProvider: Provider?
  @Published private(set) var browserChecks: [Provider: String] = [:]
  @Published private(set) var claudeCheck: String?
  @Published private(set) var checkingClaude = false

  func verifyClaude() async {
    guard !checkingClaude, !demoMode else { return }
    checkingClaude = true
    defer { checkingClaude = false }
    claudeCheck = await UsageService.verifyClaudeKeychain()
  }

  func browserStatus(_ provider: Provider) -> String {
    if authorizingBrowserProvider == provider { return "正在验证…" }
    if readings[provider]?.error == UsageParser.browserCookieKeychainError { return "需要授权" }
    return browserChecks[provider] ?? "尚未验证"
  }

  private struct SampleSeries: Hashable {
    let provider: Provider
    let windowID: String?
  }

  private var recentHistoryCache: [SampleSeries: (limit: Int, samples: [Sample])] = [:]
  private var sortedHistoryCache: [SampleSeries: [Sample]] = [:]
  @Published var samples: [Sample] = [] {
    didSet {
      // Refreshes, restored history and demo data all replace or mutate this array.
      recentHistoryCache.removeAll()
      sortedHistoryCache.removeAll()
    }
  }
  @Published var dashboardOpen = false
  @Published private(set) var usingDefaultPreferences = false
  private var savedPreferencesBeforeDefault: Preferences?
  @Published var costs: [Provider: CostReading] = [:]
  @Published var costErrors: [Provider: String] = [:]
  @Published private(set) var refreshingUsageProviders: Set<Provider> = []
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
  @Published private(set) var demoData: DemoData?
  var demoMode: Bool { demoData != nil }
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
    guard let minutes = automaticInterval else { return "仅手动" }
    if lowPower { return "低功耗 · \(minutes) 分钟" }
    if cadence.isAdaptive && thermalPressure { return "过热降频 · \(minutes) 分钟" }
    switch cadence {
    case .agentAware: return "感知活动 · \(minutes) 分钟"
    case .adaptive: return "自适应 · \(minutes) 分钟"
    case .manual: return "仅手动"
    default: return "定时 · \(minutes) 分钟"
    }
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
  @Published var previewFailures: Set<ConnectivityTarget> = []
  var displayedFailures: Set<ConnectivityTarget> {
    previewFailures.isEmpty ? unreachableTargets : previewFailures
  }

  @Published private(set) var unreachableTargets: Set<ConnectivityTarget> = []
  private let connectivityProbe: @Sendable (ConnectivityTarget) async -> Bool
  private(set) var connectivityTask: Task<Void, Never>?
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

  init(
    defaults: UserDefaults = .standard, directory: URL? = nil,
    connectivityProbe: @escaping @Sendable (ConnectivityTarget) async -> Bool = { await $0.reachable() }
  ) {
    self.connectivityProbe = connectivityProbe
    self.defaults = defaults
    demoPreset = defaults.string(forKey: "demoPreset").flatMap(DemoPreset.init(rawValue:)) ?? .full
    let storeDirectory =
      directory
      ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("IsLandToken")
    let saved = defaults.data(forKey: "preferences.v1")
    var prefs =
      saved.flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) }
      ?? Self.loadDefaultPreferences(
        defaults: defaults,
        isFreshInstall: !FileManager.default.fileExists(atPath: storeDirectory.path))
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

  private static func loadDefaultPreferences(
    defaults: UserDefaults, isFreshInstall: Bool
  ) -> Preferences {
    if let data = defaults.data(forKey: "preferences.default.v1"),
      var custom = try? JSONDecoder().decode(Preferences.self, from: data)
    {
      custom.normalize()
      return custom
    }
    if let url = Bundle.main.url(forResource: "default-preferences", withExtension: "json"),
      let data = try? Data(contentsOf: url),
      var bundled = try? JSONDecoder().decode(Preferences.self, from: data)
    {
      bundled.normalize()
      return bundled
    }
    var prefs = Preferences()
    if isFreshInstall {
      prefs.refreshMinutes = RefreshCadence.adaptive.rawValue
    }
    prefs.normalize()
    return prefs
  }

  func saveCurrentAsDefaultPreferences() {
    var current = preferences
    current.debugMenuEnabled = false
    current.normalize()
    if let data = try? JSONEncoder().encode(current) {
      defaults.set(data, forKey: "preferences.default.v1")
    }
  }

  func setUseDefaultPreferences(_ enabled: Bool) {
    guard enabled != usingDefaultPreferences else { return }
    usingDefaultPreferences = enabled
    if enabled {
      savedPreferencesBeforeDefault = preferences
      var defaultPrefs = Self.loadDefaultPreferences(defaults: defaults, isFreshInstall: true)
      defaultPrefs.debugMenuEnabled = true
      preferences = defaultPrefs
    } else if let previous = savedPreferencesBeforeDefault {
      savedPreferencesBeforeDefault = nil
      preferences = previous
    }
  }

  func restoreDefaultPreferences() {
    usingDefaultPreferences = false
    savedPreferencesBeforeDefault = nil
    preferences = Self.loadDefaultPreferences(defaults: defaults, isFreshInstall: true)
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
    await refreshUsage(preferences.providersToFetch)
  }

  func refreshProvider(_ provider: Provider, authorizeBrowserCookies: Bool = false) async {
    if authorizeBrowserCookies {
      guard authorizingBrowserProvider != provider else { return }
      guard !refreshing, !demoMode else {
        browserChecks[provider] = "请退出演示模式并等待刷新结束后重试"
        return
      }
      browserChecks[provider] = nil
    }
    await refreshUsage([provider], authorizeBrowserCookies: authorizeBrowserCookies)
  }

  func checkConnectivity() {
    connectivityTask?.cancel()
    var targets: Set<ConnectivityTarget> = []
    if preferences.checkBaidu { targets.insert(.baidu) }
    if preferences.checkGoogle { targets.insert(.google) }
    unreachableTargets.formIntersection(targets)
    guard !demoMode, !targets.isEmpty else { return }
    let probe = connectivityProbe
    connectivityTask = Task { [weak self] in
      await withTaskGroup(of: (ConnectivityTarget, Bool).self) { group in
        for target in targets {
          group.addTask { (target, await probe(target)) }
        }
        for await (target, reachable) in group {
          guard !Task.isCancelled, let self else { return }
          if reachable {
            self.unreachableTargets.remove(target)
          } else {
            self.unreachableTargets.insert(target)
          }
        }
      }
    }
  }

  private func refreshUsage(_ providers: [Provider], authorizeBrowserCookies: Bool = false) async {
    guard !refreshing, !demoMode else { return }
    refreshing = true
    let generation = dataGeneration
    if authorizeBrowserCookies { authorizingBrowserProvider = providers.first }
    defer {
      if generation == dataGeneration {
        authorizingBrowserProvider = nil
        if !refreshingUsageProviders.isEmpty { refreshingUsageProviders = [] }
        refreshing = false
      }
    }
    guard await acquireCollection(generation: generation) else { return }
    defer { collectionBusy = false }
    let settings = preferences
    checkConnectivity()
    refreshingUsageProviders = Set(providers)
    var observedSamples = Set(samples.lazy.map(ObservationKey.init))
    await withTaskGroup(of: UsageReading.self) { group in
      for provider in providers {
        group.addTask {
          do {
            return try await UsageService.fetch(
              provider, preferences: settings, authorizeBrowserCookies: authorizeBrowserCookies)
          } catch {
            return UsageReading(
              provider: provider, source: "未连接",
              error: (error as? UsageError)?.localizedDescription ?? "采集失败，请检查平台配置。")
          }
        }
      }
      for await reading in group {
        guard generation == dataGeneration, !Task.isCancelled else {
          group.cancelAll()
          return
        }
        handleNotificationTransitions(old: readings[reading.provider], new: reading)
        if reading.error != nil, var previous = readings[reading.provider] {
          previous.error = reading.error
          readings[reading.provider] = previous
        } else {
          readings[reading.provider] = reading
        }
        if reading.error == nil {
          appendSamples(from: reading, observed: &observedSamples)
          alertIfNeeded(reading)
          remindAboutCodexDeadlines(reading)
        }
        if authorizeBrowserCookies {
          browserChecks[reading.provider] = reading.error == nil
            ? "浏览器授权流程完成，额度已刷新" : reading.error ?? "无法确认钥匙串权限"
        } else if reading.error == UsageParser.browserCookieKeychainError || reading.error == UsageParser.loginExpiredError {
          browserChecks[reading.provider] = nil
        }
        refreshingUsageProviders.remove(reading.provider)
      }
    }
    guard generation == dataGeneration, !demoMode, !Task.isCancelled else { return }
    trimHistory()
    do {
      // Keep the collection slot until the live snapshot has been written.
      try await Self.persist(samples: samples, readings: readings, in: directory)
    } catch {
      if generation == dataGeneration { notice = "本地历史保存失败，本次数据仍可查看。" }
    }
    guard generation == dataGeneration else { return }
    lastRefreshFinished = Date()
  }

  // Match Sample.id without formatting every timestamp and concatenating strings.
  private struct ObservationKey: Hashable {
    let provider: Provider
    let windowID: String
    let timestamp: TimeInterval

    init(_ sample: Sample) {
      provider = sample.provider
      windowID = sample.windowID
      timestamp = sample.date.timeIntervalSince1970
    }
  }

  private func appendSamples(from reading: UsageReading, observed: inout Set<ObservationKey>) {
    let additions = reading.windows.compactMap { window -> Sample? in
      guard let used = window.usedPercent, used.isFinite else { return nil }
      let sample = Sample(
        provider: reading.provider, windowID: window.id, date: reading.updatedAt, used: used)
      // A cached response can repeat an observation from an earlier refresh.
      return observed.insert(ObservationKey(sample)).inserted ? sample : nil
    }
    if !additions.isEmpty { samples.append(contentsOf: additions) }
  }

  private func trimHistory() {
    let cutoff = Date().addingTimeInterval(-30 * 86400)
    let ordered = zip(samples, samples.dropFirst()).allSatisfy { $0.date <= $1.date }
    let rows = ordered ? samples : samples.sorted { $0.date < $1.date }
    let first = rows.firstIndex { $0.date > cutoff } ?? rows.endIndex
    let start = max(first, rows.count - 60_000)
    if start > 0 {
      samples = Array(rows[start...])
    } else if !ordered {
      samples = rows
    }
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
      var title: String { UserFacingText.quotaTitle(window.title) }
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
  }
  func refreshCost(for provider: Provider) async {
    guard !demoMode else { return }
    costs.removeValue(forKey: provider)
    costErrors[provider] = "本地采集当前不提供 Token 与费用记录。"
  }
  func history(provider: Provider, windowID: String) -> [Sample] {
    recentHistory(for: SampleSeries(provider: provider, windowID: windowID), limit: 144)
  }

  func recentSamples(provider: Provider, limit: Int) -> [Sample] {
    let series = SampleSeries(provider: provider, windowID: nil)
    return Array(recentHistory(for: series, limit: limit).reversed())
  }

  // Preserve storage order for sparklines, even while providers finish out of order.
  private func recentHistory(for series: SampleSeries, limit: Int) -> [Sample] {
    guard limit > 0 else { return [] }
    if let cached = recentHistoryCache[series], cached.limit == limit { return cached.samples }
    var recent: [Sample] = []
    recent.reserveCapacity(min(limit, samples.count))
    for sample in samples.reversed() where sample.provider == series.provider {
      if let windowID = series.windowID, sample.windowID != windowID { continue }
      recent.append(sample)
      if recent.count == limit { break }
    }
    recent.reverse()
    recentHistoryCache[series] = (limit, recent)
    return recent
  }

  func history(provider: Provider, windowID: String, in range: Range<Date>) -> [Sample] {
    let series = SampleSeries(provider: provider, windowID: windowID)
    if sortedHistoryCache[series] == nil {
      sortedHistoryCache[series] = samples.filter {
        $0.provider == provider && $0.windowID == windowID
      }.sorted { $0.date < $1.date }
    }
    let rows = sortedHistoryCache[series] ?? []
    let start = rows.lowerBound(for: range.lowerBound)
    let end = rows.lowerBound(for: range.upperBound)
    return Array(rows[start..<end])
  }

  func setDemo(_ enabled: Bool, data: DemoData = .preset) {
    let next = enabled ? data : nil
    guard next != demoData else { return }
    if !demoMode {
      // Capture live data only once, even when switching between previews.
      dataGeneration = UUID()
      connectivityTask?.cancel()
      unreachableTargets = []
      refreshTask?.cancel()
      refreshTask = nil
      automaticRefreshTask?.cancel()
      automaticRefreshTask = nil
      authorizingBrowserProvider = nil
      refreshingUsageProviders = []
      refreshing = false
      refreshingCost = false
      nextRefresh = nil
      lastCostRefresh = nil
      liveReadings = readings
      liveSamples = samples
    }
    demoData = next
    if enabled {
      regenerateDemo()
    } else {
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
    if demoData == .preset { regenerateDemo() }
  }
  var demoTint: Color? {
    guard demoData == .preset else { return nil }
    switch demoPreset {
    case .warning: return .orange
    case .critical: return .red
    default: return nil
    }
  }
  private func regenerateDemo() {
    let generatedAt = Date()
    let useDefaults = demoData == .defaults
    let randomize = !useDefaults && demoPreset.usesRandomData
    var demoReadings: [Provider: UsageReading] = [:]
    var demoSamples: [Sample] = []
    demoReadings.reserveCapacity(Provider.allCases.count)
    demoSamples.reserveCapacity(
      Provider.allCases.reduce(0) { $0 + ($1 == .antigravity ? 6 : 2) } * 36)
    for provider in Provider.allCases {
      let windowCount = provider == .antigravity ? 6 : 2
      var randomRemaining: [Double] = []
      if randomize {
        randomRemaining.reserveCapacity(windowCount)
        while randomRemaining.count < windowCount {
          let value = Double(Int.random(in: 3...97))
          if !randomRemaining.contains(value) { randomRemaining.append(value) }
        }
      }
      func remaining(at index: Int) -> Double {
        if useDefaults { return index.isMultiple(of: 2) ? 75 : 50 }
        return randomize ? randomRemaining[index] : demoPreset.remaining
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
          let family = group == "gemini" ? "Gemini" : "Claude / GPT"
          windows.append(contentsOf: [
            QuotaWindow(
              id: "antigravity-quota-summary-\(group)-5h", title: "\(family) · 5 小时额度",
              usedPercent: 100 - remaining(at: index),
              minutes: 300, resetsAt: generatedAt.addingTimeInterval(7200)),
            QuotaWindow(
              id: "antigravity-quota-summary-\(group)-weekly", title: "\(family) · 7 天额度",
              usedPercent: 100 - remaining(at: index + 1),
              minutes: 10080, resetsAt: generatedAt.addingTimeInterval(230000)),
          ])
        }
      }
      if useDefaults {
        let side = preferences.islandConfiguration(for: provider)
        for id in side.windowIDs where !side.isCredit(id) && !windows.contains(where: { $0.id == id }) {
          let model = liveReadings[provider]?.window(id)
          windows.append(QuotaWindow(
            id: id, title: model?.title ?? id, usedPercent: 100 - remaining(at: windows.count),
            minutes: model?.minutes))
        }
      }
      var reading = UsageReading(
        provider: provider, windows: windows, updatedAt: generatedAt,
        source: useDefaults ? "默认数据" : "演示数据", plan: "DEMO")
      if useDefaults && provider == .codex { reading.credits = 750 }
      if useDefaults && provider == .copilot {
        reading.copilotCredits = .init(
          amount: 250, total: 1000, used: "250", caption: "250 / 1000", reset: nil)
      }
      demoReadings[provider] = reading
      for window in windows {
        guard let used = window.usedPercent else { continue }
        let trendStep = randomize ? Double.random(in: 0.35...1.05) : 0.7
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
  private nonisolated static func persist(
    samples: [Sample], readings: [Provider: UsageReading], in directory: URL
  ) async throws {
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let encoder = JSONEncoder()
    try encoder.encode(samples).write(
      to: directory.appendingPathComponent("history.json"), options: .atomic)
    let cachedReadings = readings.values.map { reading in
      var cached = reading
      cached.resetCredits = nil
      cached.resetCreditSummary = nil
      return cached
    }
    try encoder.encode(cachedReadings).write(
      to: directory.appendingPathComponent("readings.json"), options: .atomic)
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

private extension Array where Element == Sample {
  /// First sample at or after `date` in a chronologically sorted series.
  func lowerBound(for date: Date) -> Int {
    var low = startIndex
    var high = endIndex
    while low < high {
      let middle = low + (high - low) / 2
      if self[middle].date < date {
        low = middle + 1
      } else {
        high = middle
      }
    }
    return low
  }
}
