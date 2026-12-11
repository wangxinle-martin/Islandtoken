import Combine
import Foundation
import IslandCore

private final class MemoryDefaults: UserDefaults {
  var values: [String: Data] = [:]
  var writes = 0
  override func data(forKey key: String) -> Data? { values[key] }
  override func set(_ value: Any?, forKey key: String) {
    writes += 1
    values[key] = value as? Data
  }
}

@main
struct StoreRegression {
  @MainActor static func main() async {
    func qoderPayload(source: String) -> Data {
      Data("""
        [{"provider":"qoder","source":"\(source)","usage":{"primary":{
          "usedPercent":25,"resetsAt":"2027-02-01T09:00:00Z","resetDescription":"125.5 / 502 credits"}}}]
        """.utf8)
    }
    for domain in ["qoder.com", "qoder.com.cn"] {
      let reading = try! UsageParser.codexBar(qoderPayload(source: "Edge / \(domain)"), provider: .qoder)
      precondition(reading.windows.first?.usedPercent == 25)
      precondition(reading.windows.first?.resetsAt != nil)
      precondition(reading.windows.first?.resetDescription == "125.5 / 502 credits")
      precondition(reading.source.hasSuffix(domain))
    }
    print("PASS Qoder international and China sources")
    do {
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      let cli = directory.appendingPathComponent("CodexBarCLI")
      let grant = directory.appendingPathComponent("grant")
      try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: directory) }
      let script = """
        #!/bin/sh
        if [ "$*" = 'cookie refresh --provider qoder --allow-keychain-prompt --format json' ]; then
          if [ -f "$(dirname "$0")/deny" ]; then
            echo '[{"provider":"qoder","status":"failed"}]'
            exit 1
          fi
          touch "$(dirname "$0")/grant"
          echo '[{"provider":"qoder","status":"refreshed"}]'
        elif [ "$*" = 'usage --provider qoder --format json' ]; then
          if [ -f "$(dirname "$0")/grant" ]; then
            echo '[{"provider":"qoder","source":"Edge / qoder.com.cn","usage":{"primary":{"usedPercent":25}}}]'
          else
            echo '[{"provider":"qoder","error":{"message":"Browser cookie access needs Keychain permission"}}]'
            exit 1
          fi
        fi
        """
      try! script.write(to: cli, atomically: true, encoding: .utf8)
      try! FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cli.path)
      let store = AppStore(defaults: MemoryDefaults(), directory: directory)
      store.preferences.cliPath = cli.path
      await store.refreshProvider(.qoder)
      precondition(store.readings[.qoder]?.error == UsageParser.browserCookieKeychainError)
      precondition(!FileManager.default.fileExists(atPath: grant.path))
      await store.refreshProvider(.qoder, authorizeBrowserCookies: true)
      precondition(store.readings[.qoder]?.error == nil)
      precondition(store.readings[.qoder]?.windows.first?.usedPercent == 25)
      precondition(store.samples.contains { $0.provider == .qoder && $0.used == 25 })
      try! Data().write(to: directory.appendingPathComponent("deny"))
      await store.refreshProvider(.qoder, authorizeBrowserCookies: true)
      precondition(store.readings[.qoder]?.error == UsageService.browserAuthorizationFailed)
      precondition(store.readings[.qoder]?.windows.first?.usedPercent == 25)
      precondition(store.authorizingBrowserProvider == nil)
    }
    print("PASS Qoder explicit cookie authorization and quota retry")
    do {
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: directory) }
      let config = ProviderConnection.configURL(home: directory, environment: ["CODEXBAR_CONFIG":
        directory.appendingPathComponent("config.json").path])
      try! Data(#"{"version":1,"providers":[{"id":"qoder","cookieSource":"manual","cookieHeader":"fixture"},{"id":"codex","source":"cli"}]}"#.utf8)
        .write(to: config)
      try! await ProviderConnection.setCookieMode("auto", for: .qoder, url: config)
      let object = try! JSONSerialization.jsonObject(with: Data(contentsOf: config)) as! [String: Any]
      let providers = object["providers"] as! [[String: String]]
      precondition(providers[0]["cookieSource"] == "auto")
      precondition(providers[0]["cookieHeader"] == "fixture")
      precondition(providers[1] == ["id": "codex", "source": "cli"])
      let attrs = try! FileManager.default.attributesOfItem(atPath: config.path)
      precondition(attrs[.posixPermissions] as? Int == 0o600)

      let input = Data("fixture-only".utf8)
      let fromStdin = try! await ProcessRunner.run("/bin/cat", arguments: [], input: input, requireSuccess: true)
      precondition(fromStdin == input)
      do {
        _ = try await ProcessRunner.run("/usr/bin/false", arguments: [], requireSuccess: true)
        preconditionFailure("Expected config subprocess failures to be reported")
      } catch {}
      let events = ProviderConnection.LoginEvent.decode(Data("""
        {"status":"authorization_pending","userCode":"TEST-CODE","verificationURI":"https://github.com/login/device"}
        {"status":"authorized"}
        """.utf8))
      precondition(events.first?.userCode == "TEST-CODE" && events.last?.status == "authorized")
    }
    print("PASS provider connection mode persistence, private stdin, and device login events")
    do {
      let payload = Data("""
        [{"provider":"alibabatokenplan","rateWindowLabels":{"primary":"Monthly credits"},
          "usage":{"primary":{"usedPercent":25}}}]
        """.utf8)
      let reading = try! UsageParser.codexBar(payload, provider: .alibabaTokenPlan)
      precondition(reading.windows.first?.title == "Monthly credits")
      precondition(reading.windows.first?.usedPercent == 25)
    }
    print("PASS CodexBar provider ID and quota labels")
    let defaults = MemoryDefaults()
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = AppStore(defaults: defaults, directory: directory)
    var changes = 0
    let observer = store.objectWillChange.sink { changes += 1 }
    // Reproduce SwiftUI's repeated insertion writeback, including key-path mutation.
    for _ in 0..<1000 { store.preferences.showMenuBarIcon = true }
    precondition(
      changes == 0 && defaults.writes == 0, "Unchanged bindings must not publish or persist")
    store.preferences.showMenuBarIcon = false
    precondition(changes == 1 && defaults.writes == 1, "A real change must publish once")
    for _ in 0..<1000 { store.preferences.showMenuBarIcon = false }
    precondition(changes == 1 && defaults.writes == 1)
    store.preferences.showMenuBarIcon = true
    store.preferences.clickExpand = false
    let before = changes
    for _ in 0..<1000 { store.preferences.showMenuBarIcon = false }
    precondition(
      !store.preferences.showMenuBarIcon && changes == before + 1,
      "Menu bar is independent; repeated writes must be ignored")
    for mode in DetailInteraction.allCases {
      store.preferences.detailInteraction = mode
      precondition(store.preferences.detailInteraction == mode)
      let decoded = try! JSONDecoder().decode(
        Preferences.self, from: JSONEncoder().encode(store.preferences))
      precondition(decoded.detailInteraction == mode)
    }
    let restored = AppStore(defaults: defaults, directory: directory)
    precondition(
      restored.preferences == store.preferences, "Persistence must preserve accepted settings")
    var layout = store.preferences
    layout.enabled = [.codex, .claude, .cursor]
    for provider in layout.enabled {
      layout.placeIslandProvider(provider, on: nil)
    }
    precondition(layout.islandLeftProviders.isEmpty && layout.islandRightProviders.isEmpty)
    layout.placeIslandProvider(.codex, on: .left)
    layout.placeIslandProvider(.claude, on: .right)
    layout.placeIslandProvider(.cursor, on: .right)
    precondition(layout.islandLeftProviders == [.codex])
    precondition(layout.islandRightProviders == [.claude, .cursor])
    layout.placeIslandProvider(.codex, on: .right, before: .cursor)
    precondition(layout.islandLeftProviders.isEmpty)
    precondition(layout.islandRightProviders == [.claude, .codex, .cursor])
    layout.placeIslandProvider(.claude, on: .right)
    precondition(layout.islandRightProviders == [.codex, .cursor, .claude])
    print("PASS provider placement into empty sides, after a chip, and at the end")
    store.readings[.codex] = UsageReading(
      provider: .codex,
      windows: [QuotaWindow(id: "primary", title: "Live", usedPercent: 42, minutes: 300)],
      source: "live")
    for _ in 0..<10 {
      store.refreshing = true
      store.refreshingCost = true
      store.setDemo(true)
      precondition(store.demoMode && !store.refreshing && !store.refreshingCost)
      precondition(store.readings[.codex]?.source == "演示数据")
      for preset in DemoPreset.allCases {
        let changesBeforePreset = changes
        store.setDemoPreset(preset)
        precondition(
          changes - changesBeforePreset <= 3,
          "Demo regeneration must publish one complete snapshot, not every generated sample")
        let codexRemaining = store.readings[.codex]?.windows.first?.remainingPercent
        let antigravityRemaining = store.readings[.antigravity]?.windows.last?.remainingPercent
        if preset.usesRandomData {
          precondition((3...97).contains(Int(codexRemaining ?? -1)))
          precondition((3...97).contains(Int(antigravityRemaining ?? -1)))
          let antigravityValues = store.readings[.antigravity]?.windows.compactMap(\.remainingPercent) ?? []
          precondition(
            Set(antigravityValues).count == antigravityValues.count,
            "Each demo quota must receive an independent random value")
          for provider in Provider.allCases {
            for window in store.readings[provider]?.windows ?? [] {
              let history = store.history(provider: provider, windowID: window.id)
              precondition(
                history.count == 36,
                "Each demo quota must receive a complete independent trend")
              precondition(
                history.last?.used == window.usedPercent,
                "The final demo trend value must match its quota")
            }
          }
        } else {
          precondition(codexRemaining == preset.remaining)
          precondition(antigravityRemaining == preset.remaining)
        }
      }
      store.setDemo(false)
      precondition(!store.demoMode && store.readings[.codex]?.source == "live")
      precondition(store.readings[.codex]?.windows.first?.usedPercent == 42)
    }
    let freshDefaults = MemoryDefaults()
    let freshDirectory = directory.appendingPathComponent("fresh")
    let freshStore = AppStore(defaults: freshDefaults, directory: freshDirectory)
    precondition(freshStore.preferences.refreshMinutes == RefreshCadence.adaptive.rawValue)
    freshStore.setDemo(true)
    freshStore.start()
    let storedFresh = try! JSONDecoder().decode(
      Preferences.self, from: freshDefaults.data(forKey: "preferences.v1")!)
    precondition(storedFresh.refreshMinutes == RefreshCadence.adaptive.rawValue)

    store.preferences.refreshMinutes = 0
    precondition(store.effectiveRefreshMinutes == 30)
    store.menuOpened()
    precondition(store.effectiveRefreshMinutes == 2)
    let adaptiveReload = AppStore(defaults: defaults, directory: directory)
    precondition(adaptiveReload.preferences.refreshMinutes == 0)
    store.preferences.refreshMinutes = 1
    precondition(store.effectiveRefreshMinutes == 1)
    store.preferences.lowPowerMode = .on
    precondition(store.effectiveRefreshMinutes == 30)
    store.preferences.refreshMinutes = RefreshCadence.manual.rawValue
    store.schedule(immediate: true)
    precondition(store.nextRefresh == nil && !store.refreshing)
    print("PASS adaptive interaction, fixed cadence, low power and manual scheduling")
    store.setDemo(true)  // Cancel the pending live schedule before exiting.
    print("PASS repeated demo/live switching while usage and cost refresh are busy")
    let historyStart = Date(timeIntervalSince1970: 1_700_000_000)
    store.samples = (0..<400).flatMap { offset -> [Sample] in
      let date = historyStart.addingTimeInterval(Double(offset))
      let used = Double(offset)
      return [
        Sample(
          provider: .codex, windowID: "history-target",
          date: date, used: used),
        Sample(
          provider: .claude, windowID: "history-target",
          date: date, used: used),
        Sample(
          provider: .codex, windowID: "unrelated",
          date: date, used: used),
      ]
    }
    let expectedHistory = Array(
      store.samples.filter { $0.provider == .codex && $0.windowID == "history-target" }.suffix(144)
    ).map(\.id)
    precondition(
      store.history(provider: .codex, windowID: "history-target").map(\.id) == expectedHistory,
      "History must retain the newest matching samples in chronological order")
    print("PASS bounded history query preserves recent chronological samples")

    let range = historyStart.addingTimeInterval(10)..<historyStart.addingTimeInterval(210)
    let history = store.history(provider: .codex, windowID: "history-target", in: range)
    precondition(
      history.map(\.date) == (10..<210).map { historyStart.addingTimeInterval(Double($0)) }
        && history.allSatisfy { $0.provider == .codex && $0.windowID == "history-target" },
      "History must return every matching sample in the time range, in chronological order")
    print("PASS history time filter preserves all matching samples in chronological order")
    let monitor = AgentActivityMonitor()
    let now = Date()
    let first = await monitor.observe(
      output: "42 0:00.10 /usr/local/bin/codex", providers: [.codex], now: now)
    precondition(first)
    let idle = await monitor.observe(
      output: "42 0:00.10 /usr/local/bin/codex", providers: [.codex],
      now: now.addingTimeInterval(121))
    precondition(!idle)
    let active = await monitor.observe(
      output: "42 0:00.50 /usr/local/bin/codex", providers: [.codex],
      now: now.addingTimeInterval(136))
    precondition(active)
    let unrelated = await AgentActivityMonitor().observe(
      output: "43 5:20.00 /Applications/CodexBar.app/Contents/Helpers/CodexBarCLI",
      providers: [.codex], now: now)
    precondition(!unrelated)
    print("PASS agent start, idle timeout, CPU activity and collector exclusion")
    withExtendedLifetime(observer) {}
    print("PASS repeated menu insertion writeback (3000 writes)")
    print("PASS real changes publish exactly once")
    print("PASS independent menu bar and exclusive detail modes persist")
    print("PASS accepted settings survive reload")
    let started = Date()
    let collection = Task { try await ProcessRunner.run("/bin/sleep", arguments: ["10"]) }
    try? await Task.sleep(for: .milliseconds(100))
    collection.cancel()
    do {
      _ = try await collection.value
      preconditionFailure("Cancelled collection must not return a result")
    } catch is CancellationError {
      precondition(Date().timeIntervalSince(started) < 2)
    } catch {
      preconditionFailure("Expected cancellation, got: \(error)")
    }
    print("PASS collection cancellation stops promptly")
    let previewReadings = store.readings
    store.previewRefreshAnimation()
    let previewID = store.animationPreviewID
    store.previewRefreshAnimation()
    precondition(store.animationPreviewID != previewID && store.refreshAnimationActive)
    precondition(!store.refreshing && store.readings.count == previewReadings.count)
    store.preferences.refreshAnimation = .none
    let offPreviewID = store.animationPreviewID
    store.previewRefreshAnimation()
    precondition(store.animationPreviewID == offPreviewID && !store.refreshAnimationActive)
    print("PASS repeated animation preview does not trigger collection")
  }
}
