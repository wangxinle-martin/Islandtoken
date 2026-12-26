import Foundation

#if SWIFT_PACKAGE || canImport(XCTest)
  @testable import IslandCore
#endif

#if canImport(XCTest)
  import XCTest
#else
  // Command Line Tools omit XCTest. SwiftPM and the standalone runner share these checks.
  #if SWIFT_PACKAGE
    import Testing
  #endif
  class XCTestCase {}
  func XCTAssertEqual<T: Equatable>(
    _ lhs: T, _ rhs: T, file: StaticString = #file, line: UInt = #line
  ) {
    precondition(lhs == rhs, "Expected \(rhs), got \(lhs)", file: file, line: line)
  }
  func XCTAssertTrue(_ value: Bool, file: StaticString = #file, line: UInt = #line) {
    precondition(value, "Expected true", file: file, line: line)
  }
  func XCTAssertFalse(_ value: Bool, file: StaticString = #file, line: UInt = #line) {
    precondition(!value, "Expected false", file: file, line: line)
  }
  func XCTAssertNil<T>(_ value: T?, file: StaticString = #file, line: UInt = #line) {
    precondition(value == nil, "Expected nil", file: file, line: line)
  }
  func XCTAssertNotNil<T>(_ value: T?, file: StaticString = #file, line: UInt = #line) {
    precondition(value != nil, "Expected a value", file: file, line: line)
  }
  func XCTAssertThrowsError<T>(
    _ expression: @autoclosure () throws -> T, _ inspect: (Error) -> Void = { _ in },
    file: StaticString = #file, line: UInt = #line
  ) {
    do {
      _ = try expression()
      preconditionFailure("Expected an error", file: file, line: line)
    } catch { inspect(error) }
  }
  #if !SWIFT_PACKAGE
    @main
  #endif
  struct PortableTestRunner {
    #if SWIFT_PACKAGE
      @Test("IslandCore")
    #endif
    static func main() throws {
      let suite = UsageParserTests()
      let checks: [(String, () throws -> Void)] = [
        ("Copilot Business credits", suite.testCopilotBusinessCredits),
        ("independent quota styles", suite.testIndependentQuotaStyles),
        ("CodexBar window order, precision and dates", suite.testCodexBarWindows),
        ("weekly primary", suite.testSingleWeeklyPrimaryKeepsActualDuration),
        ("Claude null window", suite.testDirectClaudeNullAndFractionalWindow),
        ("malformed and error redaction", suite.testMalformedAndProviderFailureDoNotBecomeZero),
        ("clamped display", suite.testOutOfRangeClampsOnlyForDisplay),
        ("preference persistence", suite.testPreferencesRoundTripAndClamping),
        ("notch geometry", suite.testNotchAndAutohideHeight),
        ("notch edge placement", suite.testNotchEdgePlacement),
        ("stale and precise selection", suite.testStaleReadingAndPreciseSelection),
        ("unknown costs", suite.testCostKeepsMissingValuesMissing),
        ("dual period mapping", suite.testDualPeriodMapping),
        ("detail entry invariant", suite.testDetailEntryInvariant),
        ("legacy preferences migration", suite.testLegacyPreferencesMigration),
        ("island side visibility", suite.testIslandSideVisibility),
        ("provider layout migration and reordering", suite.testIslandProviderLayout),
        ("headline style switching", suite.testHeadlineStyleSwitching),
        ("provider display style selection", suite.testProviderDisplayStyleSelection),
        ("requested default preferences", suite.testRequestedDefaultPreferences),
        ("release versions", suite.testReleaseVersions),
        ("upstream Codex additional limits", suite.testAdditionalCodexLimits),
        ("local provider catalog", suite.testLocalProviderCatalog),
        ("popup card visibility", suite.testPopupCardVisibility),
        ("adaptive refresh policy", suite.testRefreshCadence),
        ("Codex reset credit inventory and CLI summary", suite.testCodexResetCredits),
      ]
      for (name, check) in checks {
        try check()
        print("PASS \(name)")
      }
      print("\(checks.count) tests passed.")
    }
  }
#endif

final class UsageParserTests: XCTestCase {
  func testRefreshCadence() throws {
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    let lastOpen = now.addingTimeInterval(-3 * 3600)
    func interval(_ mode: RefreshCadence, _ open: Date?, active: Bool = false,
      lowPower: Bool = false, thermal: Bool = false) -> Int?
    {
      mode.interval(now: now, lastOpen: open, agentActive: active,
                    lowPower: lowPower, thermalPressure: thermal)
    }
    XCTAssertNil(interval(.manual, now, lowPower: true))
    XCTAssertEqual(interval(.twoMinutes, nil), 2)
    XCTAssertEqual(interval(.adaptive, now), 2)
    XCTAssertEqual(interval(.adaptive, now.addingTimeInterval(-900)), 5)
    XCTAssertEqual(interval(.adaptive, lastOpen, active: true), 15)
    XCTAssertEqual(interval(.agentAware, lastOpen, active: true), 5)
    XCTAssertEqual(interval(.agentAware, nil), 30)
    XCTAssertEqual(interval(.adaptive, now, thermal: true), 30)
    XCTAssertEqual(interval(.oneMinute, now, lowPower: true), 30)
  }

  func testPopupCardVisibility() throws {
    var prefs = try JSONDecoder().decode(Preferences.self, from: Data("{}".utf8))
    prefs.normalize()
    XCTAssertEqual(prefs.popupProviders, [.claude, .codex])
    prefs.enabled.append(.qoder)
    XCTAssertFalse(prefs.showsPopupCard(for: .qoder))
    prefs.setShowsPopupCard(true, for: .qoder)
    prefs.setShowsPopupCard(false, for: .codex)
    let restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(prefs))
    XCTAssertEqual(restored.popupProviders, [.claude, .qoder])
    XCTAssertTrue(restored.visibleIslandSides.contains { $0.provider == .codex })
    XCTAssertTrue(restored.providersToFetch.contains(.codex))
    prefs.enabled.removeAll { $0 == .qoder }
    XCTAssertEqual(prefs.popupProviders, [.claude])
    prefs.enabled = [.qoder, .codex, .claude, .qoder]
    prefs.setShowsPopupCard(true, for: .codex)
    XCTAssertEqual(prefs.popupProviders, [.claude, .codex, .qoder])
  }

  func testCodexBarWindows() throws {
    let input = Data("""
      {"provider":"codex","rateWindowLabels":{"primary":"","secondary":"Week"},"usage":{
        "updatedAt":"2024-01-01T00:00:00Z",
        "primary":{"windowMinutes":300,"usedPercent":12.375,"resetsAt":"2024-01-01T08:00:00.125+08:00"},
        "secondary":{"usedPercent":0,"isSyntheticPlaceholder":true},
        "extraRateWindows":[
          {"id":"primary","window":{"usedPercent":99}},
          {"id":"model","window":null},
          {"id":"model","window":{"usedPercent":3.5,"resetsAt":"invalid"}},
          {"id":"model","window":{"usedPercent":100}},
          {"id":"unknown","usageKnown":false,"window":{"usedPercent":0}}
        ]}}
      """.utf8)
    let reading = try UsageParser.codexBar(input, provider: .codex)
    XCTAssertEqual(reading.windows.map(\.id), ["primary", "secondary", "model", "unknown"])
    XCTAssertEqual(reading.windows.map(\.title), ["5 小时额度", "Week", "model", "unknown"])
    XCTAssertEqual(reading.windows.map(\.usedPercent), [12.375, nil, 3.5, nil])
    XCTAssertEqual(reading.updatedAt, Date(timeIntervalSince1970: 1_704_067_200))
    XCTAssertEqual(reading.window("primary")?.resetsAt, reading.updatedAt + 0.125)
    XCTAssertNil(reading.window("model")?.resetsAt)
  }

  func testCodexResetCredits() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    XCTAssertNil(CodexReminderStage(deadline: now, now: now))
    XCTAssertNil(CodexReminderStage(deadline: now + 86_401, now: now))
    XCTAssertEqual(CodexReminderStage(deadline: now + 86_400, now: now), .day)
    XCTAssertEqual(CodexReminderStage(deadline: now + 3_601, now: now), .day)
    XCTAssertEqual(CodexReminderStage(deadline: now + 3_600, now: now), .hour)
    let data = Data("""
      {"credits":[
        {"id":"future","reset_type":"codex_rate_limits","status":"available","expires_at":1800003600},
        {"id":"future","reset_type":"codex_rate_limits","status":"available","expires_at":1800003600},
        {"id":"expired","reset_type":"codex_rate_limits","status":"available","expires_at":1800000000},
        {"id":"used","reset_type":"codex_rate_limits","status":"redeemed","expires_at":null},
        {"id":"invalid","reset_type":"codex_rate_limits","status":"available","expires_at":"invalid"},
        {"id":"permanent","reset_type":"codex_rate_limits","status":"available","expires_at":null}
      ]}
      """.utf8)
    let credits = UsageParser.codexResetCredits(data, now: now)
    XCTAssertEqual(credits?.count, 2)
    XCTAssertEqual(credits?.first?.expiresAt, now.addingTimeInterval(3600))
    XCTAssertNil(credits?.last?.expiresAt)
    XCTAssertNil(UsageParser.codexResetCredits(Data("{}".utf8), now: now))
    XCTAssertEqual(UsageParser.codexResetCredits(Data(#"{"credits":[]}"#.utf8), now: now)?.count, 0)

    let cli = Data("""
      [{"provider":"codex","source":"oauth","usage":{},
        "credits":{"remaining":112.4},
        "resetCredits":{"available":3,"nextExpiresAt":"2027-02-01T09:00:00Z"}}]
      """.utf8)
    let reading = try UsageParser.codexBar(cli, provider: .codex)
    XCTAssertEqual(reading.credits, 112.4)
    XCTAssertEqual(reading.resetCreditSummary?.available, 3)
    XCTAssertEqual(
      reading.resetCreditSummary?.nextExpiresAt,
      ISO8601DateFormatter().date(from: "2027-02-01T09:00:00Z"))
    XCTAssertNil(reading.resetCredits)
    let zero = Data(#"{"rate_limit":{},"credits":{"has_credits":false,"unlimited":false,"balance":"0"}}"#.utf8)
    XCTAssertEqual(try UsageParser.directCodex(zero).credits, 0)
    let deficit = Data(#"{"rate_limit":{},"credits":{"unlimited":false,"balance":"-2.5"}}"#.utf8)
    XCTAssertEqual(try UsageParser.directCodex(deficit).credits, -2.5)
    let unknown = Data(#"{"rate_limit":{},"credits":{"has_credits":true,"unlimited":false,"balance":null}}"#.utf8)
    XCTAssertNil(try UsageParser.directCodex(unknown).credits)
    let prepaid = Data(#"{"provider":"openai","usage":{"providerCost":{"balance":0,"currencyCode":"USD","used":12,"limit":100}}}"#.utf8)
    let wallet = try UsageParser.codexBar(prepaid, provider: .openai)
    XCTAssertEqual(wallet.prepaidBalance?.amount, 0)
    XCTAssertEqual(wallet.prepaidBalance?.currencyCode, "USD")
    XCTAssertTrue(wallet.windows.isEmpty)
    let workspace = Data(#"{"provider":"codex","usage":{"providerCost":{"balance":90.5,"currencyCode":"Credits"}}}"#.utf8)
    XCTAssertEqual(try UsageParser.codexBar(workspace, provider: .codex).credits, 90.5)
    let unavailable = Data(#"{"provider":"codex","usage":{"providerCost":{"balance":0,"currencyCode":"Credits","balanceIsUnavailable":true}}}"#.utf8)
    XCTAssertNil(try UsageParser.codexBar(unavailable, provider: .codex).credits)
  }

  func testLocalProviderCatalog() throws {
    XCTAssertEqual(Provider(rawValue: "azureopenai"), .azureOpenAI)
    XCTAssertEqual(Provider(rawValue: "alibaba"), .alibabaCodingPlan)
    XCTAssertEqual(Provider(rawValue: "clawrouter"), .clawrouter)
    XCTAssertTrue(Provider.allCases.contains(.openai))
    XCTAssertTrue(Provider.allCases.contains(.ibmbob))
    XCTAssertEqual(Provider.catalog.count, 120)
    XCTAssertEqual(Provider.googleaiultra.name, "Google AI Ultra")
    XCTAssertEqual(Provider.lumo.name, "Proton Lumo")
    XCTAssertEqual(Provider.meshy.defaultColorHex, "#B3F12A")
    XCTAssertEqual(Provider.higgsfield.defaultColorHex, "#C4FF38")
    XCTAssertTrue(Provider.catalog.contains(.morse))
    XCTAssertEqual(Provider.morse.defaultColorHex, "#44566B")
    XCTAssertEqual(Provider.codex.defaultColorHex, "#49A3B0")
    var colors = Preferences()
    colors.setColorHex("#123456", for: .codex)
    XCTAssertEqual(colors.colorHex(for: .codex), "#123456")
    colors.setColorHex(Provider.codex.defaultColorHex, for: .codex)
    XCTAssertNil(colors.providerColors[Provider.codex.rawValue])
    XCTAssertTrue(Provider.catalog.contains(.trustedrouter))
    XCTAssertTrue(Provider.catalog.contains(.googledeveloper))
    XCTAssertFalse(Provider.catalog.contains(.crof))
    XCTAssertEqual(try JSONDecoder().decode(Provider.self, from: Data(#""crof""#.utf8)), .crof)
    XCTAssertTrue(Provider.codex.supportsLocalCollection)
    XCTAssertTrue(Provider.claude.supportsLocalCollection)
    XCTAssertFalse(Provider.perplexity.supportsLocalCollection)
    var preferences = Preferences()
    preferences.enabled = [.claude, .codex, .perplexity]
    preferences.normalize()
    XCTAssertTrue(preferences.providersToFetch.contains(.perplexity))
    XCTAssertEqual(preferences.providersToFetch, [.claude, .codex, .perplexity])
  }
  func testReleaseVersions() {
    XCTAssertTrue(AppVersion.isNewer("0.10.0", than: "0.9.9"))
    XCTAssertFalse(AppVersion.isNewer("0.2.0", than: "0.2.0"))
    XCTAssertFalse(AppVersion.isNewer("0.1.9", than: "0.2.0"))
    XCTAssertFalse(AppVersion.isNewer("0.3.0-beta", than: "0.2.0"))
    XCTAssertNil(AppVersion.components("broken"))
    XCTAssertNil(AppVersion.components("+1.2.3"))
    XCTAssertNil(AppVersion.components("1..3"))
  }

  func testAdditionalCodexLimits() throws {
    let data = Data(
      #"{"rate_limit":{"primary_window":{"used_percent":12,"limit_window_seconds":18000}},"additional_rate_limits":[{"limit_name":"Codex Spark","rate_limit":{"primary_window":{"used_percent":35,"limit_window_seconds":18000,"reset_at":0},"secondary_window":{"used_percent":61,"limit_window_seconds":604800}}},{"limit_name":"Reserve","metered_feature":"gpt-reserve","rate_limit":{"secondary_window":{"used_percent":9,"limit_window_seconds":604800}}}]}"#
        .utf8)
    let reading = try UsageParser.directCodex(data)
    XCTAssertEqual(reading.windows.count, 4)
    XCTAssertEqual(reading.window("codex-spark")?.usedPercent, 35)
    XCTAssertNil(reading.window("codex-spark")?.resetsAt)
    XCTAssertEqual(reading.window("codex-spark-weekly")?.minutes, 10080)
    XCTAssertEqual(reading.window("codex-gpt-reserve")?.title, "Reserve")
    let workspace = Data("""
      {
        "plan_type": "enterprise",
        "rate_limit": null,
        "additional_rate_limits": [{
          "limit_name": "Reserve", "metered_feature": "gpt-reserve",
          "rate_limit": {
            "primary_window": {"used_percent": 8, "limit_window_seconds": 18000},
            "secondary_window": {"used_percent": 9, "limit_window_seconds": 604800}
          }
        }],
        "spend_control": {
          "reached": false,
          "individual_limit": {"used_percent": 26, "reset_at": 1800003600}
        }
      }
      """.utf8)
    let updated = try UsageParser.directCodex(workspace)
    XCTAssertEqual(updated.windows.count, 3)
    XCTAssertEqual(updated.window("codex-gpt-reserve")?.usedPercent, 8)
    XCTAssertEqual(updated.window("codex-gpt-reserve-secondary")?.usedPercent, 9)
    let spendLimit = updated.window("codex-workspace-spend-limit")
    XCTAssertEqual(spendLimit?.remainingPercent, 74)
    XCTAssertEqual(spendLimit?.resetsAt, Date(timeIntervalSince1970: 1_800_003_600))

    let empty = Data(#"{"plan_type":"enterprise","rate_limit":null,"credits":null}"#.utf8)
    XCTAssertTrue(try UsageParser.directCodex(empty).windows.isEmpty)

  }
  func testProviderDisplayStyleSelection() throws {
    var preferences = Preferences()
    var codex = try JSONDecoder().decode(
      SideConfiguration.self, from: Data(#"{"provider":"codex","style":"number"}"#.utf8))
    XCTAssertEqual(codex.styles, [.number])

    codex.styles = [.ring, .bar, .ring]
    codex.styles = []
    XCTAssertEqual(codex.displayStyles(revealed: false, hasQuota: true), [.ring, .bar])
    XCTAssertEqual(codex.displayStyles(revealed: true, hasQuota: false), [.ring, .bar])
    codex.styles.append(.number)
    XCTAssertEqual(codex.displayStyles(revealed: true, hasQuota: true), [.ring, .bar, .number])
    preferences.setIslandConfiguration(codex)

    let restored = try JSONDecoder().decode(
      Preferences.self, from: JSONEncoder().encode(preferences))
    XCTAssertEqual(restored.islandConfiguration(for: .codex).styles, [.ring, .bar, .number])
    XCTAssertEqual(restored.islandConfiguration(for: .claude).styles, [.ring])
  }
  func testCopilotBusinessCredits() throws {
    let data = Data("""
      {"provider":"copilot","usage":{"details":[{"title":"Credits","rows":[
        {"id":"copilot-seat-credits","label":"Credits used","value":"1562",
         "usageValue":1562,"secondaryValue":"1月1日 08:00"}
      ]}]}}
      """.utf8)
    let reading = try UsageParser.codexBar(data, provider: .copilot)
    let side = SideConfiguration(provider: .copilot, style: .ring)
    XCTAssertEqual(reading.copilotCredits?.reset, "1月1日 08:00")
    XCTAssertTrue(reading.windows.isEmpty)
    XCTAssertEqual(side.headlineText(reading: reading, remaining: true, revealed: true), "1562")
    XCTAssertEqual(side.headlineText(reading: reading, remaining: false, revealed: false), "1562")
  }
  func testIndependentQuotaStyles() throws {
    var side = SideConfiguration(provider: .codex, style: .bar)
    side.setStyles([.ring, .number], for: "primary")
    side.setStyles([.segments], for: "secondary")
    side.windowIDs = ["secondary"]
    let data = try JSONEncoder().encode(side)
    var restored = try JSONDecoder().decode(SideConfiguration.self, from: data)
    restored.windowIDs = ["primary", "secondary"]
    XCTAssertEqual(restored.styles(for: "primary"), [.ring, .number])
    XCTAssertEqual(restored.styles(for: "secondary"), [.segments])
    XCTAssertEqual(restored.styles(for: "extra"), [.bar])
    XCTAssertEqual(restored.styles(for: SideConfiguration.codexCreditsID), [.number])
  }
  func testHeadlineStyleSwitching() {
    let reading = UsageReading(
      provider: .codex,
      windows: [
        QuotaWindow(id: "primary", title: "5h", usedPercent: 77, minutes: 300),
        QuotaWindow(id: "secondary", title: "week", usedPercent: 72, minutes: 10080),
      ], source: "test")
    var side = SideConfiguration(provider: .codex, style: .number)
    for style in ChartStyle.allCases {
      side.style = style
      side.windowIDs = ["primary", "secondary"]
      XCTAssertEqual(side.headlineText(reading: reading, remaining: true, revealed: false), "23|28")
      XCTAssertEqual(
        side.headlineText(reading: reading, remaining: true, revealed: true), "23%|28%")
      side.windowIDs = ["secondary", "missing", "primary", "secondary"]
      XCTAssertEqual(side.windowIDs, ["secondary", "missing", "primary"])
      XCTAssertEqual(side.displayWindowIDs(reading: reading), ["primary", "secondary", "missing"])
      XCTAssertEqual(
        side.headlineText(reading: reading, remaining: false, revealed: false), "77|72|—")
      side.windowID = "secondary"
      XCTAssertEqual(side.headlineText(reading: reading, remaining: true, revealed: false), "28")
    }
    side.windowIDs = []
    XCTAssertEqual(side.windowIDs, ["primary"])
  }

  func testIslandSideVisibility() throws {
    var prefs = Preferences()
    XCTAssertEqual(prefs.islandSideVisibility, .both)
    prefs.islandSideVisibility = .left
    let left = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(prefs))
    XCTAssertEqual(left.islandSideVisibility, .left)
    prefs.islandSideVisibility = .right
    let right = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(prefs))
    XCTAssertEqual(right.islandSideVisibility, .right)

    XCTAssertEqual(
      IslandHeadlineInsets.resolve(for: .left, isMinimum: true),
      IslandHeadlineInsets(leading: 22, trailing: 0))
    XCTAssertEqual(
      IslandHeadlineInsets.resolve(for: .both, isMinimum: true),
      IslandHeadlineInsets(leading: 22, trailing: 22))
    XCTAssertEqual(
      IslandHeadlineInsets.resolve(for: .right, isMinimum: true),
      IslandHeadlineInsets(leading: 0, trailing: 22))
    for placement in IslandSideVisibility.allCases {
      XCTAssertEqual(
        IslandHeadlineInsets.resolve(for: placement, isMinimum: false), .zero)
    }
  }
  func testIslandProviderLayout() throws {
    let legacy = Data(#"{"left":{"provider":"claude","style":"bar"},"right":{"provider":"codex"},"islandSideVisibility":"right"}"#.utf8)
    var prefs = try JSONDecoder().decode(Preferences.self, from: legacy)
    XCTAssertEqual(prefs.islandLeftProviders, [])
    XCTAssertEqual(prefs.islandRightProviders, [.claude, .codex])
    XCTAssertEqual(prefs.islandConfiguration(for: .claude).style, .bar)

    XCTAssertTrue(prefs.placeIslandProvider(.codex, on: .right, before: .claude))
    XCTAssertEqual(prefs.islandRightProviders, [.codex, .claude])
    XCTAssertTrue(prefs.placeIslandProvider(.claude, on: .left))
    XCTAssertEqual(prefs.islandRightProviders, [.codex])
    XCTAssertEqual(prefs.islandLeftProviders, [.claude])
    XCTAssertFalse(prefs.placeIslandProvider(.cursor, on: .left))
    var configuration = prefs.islandConfiguration(for: .claude)
    configuration.style = .number
    prefs.setIslandConfiguration(configuration)
    let restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(prefs))
    XCTAssertEqual(restored, prefs)
    XCTAssertEqual(restored.islandConfiguration(for: .claude).style, .number)

    prefs.placeIslandProvider(.claude, on: nil)
    prefs.placeIslandProvider(.codex, on: nil)
    prefs.showMenuBarIcon = false
    prefs.normalize()
    XCTAssertTrue(prefs.visibleIslandSides.isEmpty)
    XCTAssertFalse(prefs.isIslandVisible)
    XCTAssertTrue(prefs.showMenuBarIcon)
  }

  func testRequestedDefaultPreferences() {
    let preferences = Preferences()
    XCTAssertEqual(preferences.left.provider, .claude)
    XCTAssertEqual(preferences.left.style, .ring)
    XCTAssertEqual(preferences.left.windowIDs, ["primary", "secondary"])
    XCTAssertEqual(preferences.right.provider, .codex)
    XCTAssertEqual(preferences.right.style, .number)
    XCTAssertEqual(preferences.right.windowIDs, ["primary", "secondary"])
    XCTAssertEqual(preferences.enabled, [.claude, .codex])
    XCTAssertEqual(preferences.islandSideVisibility, .both)
    XCTAssertTrue(preferences.hoverExpand)
    XCTAssertFalse(preferences.clickExpand)
    XCTAssertTrue(preferences.remaining)
    XCTAssertTrue(preferences.absoluteResetTime)
    XCTAssertEqual(preferences.refreshAnimation, .random)
    XCTAssertTrue(preferences.openDashboardOnLaunch)
    XCTAssertTrue(preferences.showMenuBarIcon)
  }
  func testDetailEntryInvariant() {
    for mask in 0..<8 {
      var prefs = Preferences()
      prefs.clickExpand = mask & 1 != 0
      prefs.hoverExpand = mask & 2 != 0
      prefs.showMenuBarIcon = mask & 4 != 0
      prefs.normalize()
      XCTAssertFalse(prefs.clickExpand && prefs.hoverExpand)
      if mask != 0 {
        XCTAssertEqual(prefs.clickExpand, mask & 1 != 0 && mask & 2 == 0)
        XCTAssertEqual(prefs.hoverExpand, mask & 2 != 0)
        XCTAssertEqual(prefs.showMenuBarIcon, mask & 4 != 0)
      }
      prefs.showIsland = false
      prefs.normalize()
      XCTAssertTrue(prefs.showMenuBarIcon)
    }
  }
  func testLegacyPreferencesMigration() throws {
    var prefs = Preferences()
    prefs.right.provider = .antigravity
    prefs.left.style = .number
    prefs.left.windowIDs = ["primary", "secondary"]
    prefs.hoverExpand = true
    var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(prefs)) as! [String: Any]
    old.removeValue(forKey: "clickExpand")
    old.removeValue(forKey: "showMenuBarIcon")
    let restored = try JSONDecoder().decode(
      Preferences.self, from: JSONSerialization.data(withJSONObject: old))
    XCTAssertEqual(restored.right.provider, .antigravity)
    XCTAssertEqual(restored.left.style, .number)
    XCTAssertEqual(restored.left.windowIDs, ["primary", "secondary"])
    for (provider, id, expected) in [
      ("codex", "primary", ["primary", "secondary"]),
      (
        "antigravity", "secondary",
        ["antigravity-quota-summary-3p-5h", "antigravity-quota-summary-3p-weekly"]
      ),
    ] {
      let legacy = "{\"provider\":\"\(provider)\",\"windowID\":\"\(id)\",\"style\":\"dualPeriod\"}"
      let migrated = try JSONDecoder().decode(SideConfiguration.self, from: Data(legacy.utf8))
      XCTAssertEqual(migrated.style, .number)
      XCTAssertEqual(migrated.windowIDs, expected)
      let roundTrip = try JSONDecoder().decode(
        SideConfiguration.self, from: JSONEncoder().encode(migrated))
      XCTAssertEqual(roundTrip, migrated)
    }
    let single = try JSONDecoder().decode(
      SideConfiguration.self,
      from: Data(#"{"provider":"codex","windowID":"model-x","style":"ring"}"#.utf8))
    XCTAssertEqual(single.windowIDs, ["model-x"])
    XCTAssertEqual(single.style, .ring)
    XCTAssertTrue(restored.hoverExpand)
    XCTAssertFalse(restored.clickExpand)
    XCTAssertTrue(restored.showMenuBarIcon)
  }
  func testDualPeriodMapping() {
    let reading = UsageReading(
      provider: .codex,
      windows: [
        QuotaWindow(id: "primary", title: "week", usedPercent: 24, minutes: 10080),
        QuotaWindow(id: "secondary", title: "session", usedPercent: 75, minutes: 300),
      ], source: "test")
    let pair = DualPeriodQuota(reading: reading, selectedWindowID: "primary")
    XCTAssertEqual(pair.label(remaining: true), "25/76%")
    XCTAssertEqual(pair.label(remaining: false), "75/24%")
    var weeklyOnly = reading
    weeklyOnly.windows.removeLast()
    XCTAssertEqual(
      DualPeriodQuota(reading: weeklyOnly, selectedWindowID: "primary").label(remaining: true),
      "—/76%")
    let anti = UsageReading(
      provider: .antigravity,
      windows: [
        QuotaWindow(id: "antigravity-quota-summary-gemini-5h", title: "Gemini", usedPercent: 75),
        QuotaWindow(
          id: "antigravity-quota-summary-gemini-weekly", title: "Gemini", usedPercent: 24),
        QuotaWindow(id: "antigravity-quota-summary-3p-weekly", title: "Claude", usedPercent: 90),
      ], source: "test")
    var popup = anti
    popup.windows.insert(QuotaWindow(id: "primary", title: "Gemini", usedPercent: 75), at: 0)
    popup.windows.insert(QuotaWindow(id: "secondary", title: "Claude", usedPercent: 90), at: 1)
    XCTAssertEqual(popup.popupWindows, popup.windows)
    popup.windows.removeLast()
    XCTAssertEqual(popup.popupWindows, popup.windows)
    popup.windows.removeLast(2)
    XCTAssertEqual(popup.popupWindows, popup.windows)
    XCTAssertEqual(
      DualPeriodQuota(reading: anti, selectedWindowID: "primary").label(remaining: true), "25/76%")
    XCTAssertEqual(
      DualPeriodQuota(reading: anti, selectedWindowID: "secondary").label(remaining: true), "—/10%")
  }
  private func data(_ value: String) -> Data { Data(value.utf8) }
  func testSingleWeeklyPrimaryKeepsActualDuration() throws {
    let reading = try UsageParser.directCodex(
      data(
        """
        {"plan_type":"pro","rate_limit":{"primary_window":{"used_percent":72,"limit_window_seconds":604800,"reset_at":1790000000},"secondary_window":null}}
        """))
    XCTAssertEqual(reading.windows.count, 1)
    XCTAssertEqual(reading.windows[0].title, "7 天额度")
    XCTAssertEqual(reading.windows[0].remainingPercent, 28)
    XCTAssertNil(reading.window("secondary"))
  }
  func testDirectClaudeNullAndFractionalWindow() throws {
    let reading = try UsageParser.directClaude(
      data(
        """
        {"five_hour":{"utilization":0.5,"resets_at":"2026-09-07T10:00:00Z"},"seven_day":null}
        """))
    XCTAssertEqual(reading.windows.count, 1)
    XCTAssertEqual(reading.windows[0].remainingPercent, 99.5)
  }
  func testMalformedAndProviderFailureDoNotBecomeZero() {
    XCTAssertThrowsError(try UsageParser.directCodex(data("{}")))
    XCTAssertThrowsError(try UsageParser.directClaude(data("{}")))
  }
  func testOutOfRangeClampsOnlyForDisplay() {
    let exhausted = QuotaWindow(id: "primary", title: "test", usedPercent: 150)
    XCTAssertEqual(exhausted.usedPercent, 150)
    XCTAssertEqual(exhausted.remainingPercent, 0)
    XCTAssertEqual(exhausted.percent(remaining: false), 100)
    XCTAssertNil(QuotaWindow(id: "a", title: "test", usedPercent: .nan).remainingPercent)
  }
  func testPreferencesRoundTripAndClamping() throws {
    var preferences = Preferences()
    preferences.left = SideConfiguration(provider: .antigravity, style: .segments)
    preferences.right.windowID = "model-claude"
    preferences.refreshMinutes = 1
    preferences.sideWidth = 300
    preferences.horizontalOffset = -125
    preferences.criticalPercent = 99
    preferences.normalize()
    XCTAssertEqual(preferences.refreshMinutes, 1)
    XCTAssertEqual(preferences.sideWidth, 180)
    XCTAssertEqual(preferences.horizontalOffset, -125)
    let legacy = try JSONDecoder().decode(Preferences.self, from: data("{}"))
    XCTAssertEqual(legacy.horizontalOffset, 0)
    XCTAssertEqual(legacy.notificationTiming, .always)
    XCTAssertEqual(legacy.popupAnimation, .pop)
    XCTAssertTrue(legacy.notifyLowQuota)
    XCTAssertFalse(legacy.notifyQuotaReset)
    let oldThresholds = try JSONDecoder().decode(Preferences.self, from: data(#"{"warningPercent":35,"criticalPercent":10,"celebrateReset":false}"#))
    XCTAssertEqual(oldThresholds.sessionNotificationThresholds.level(remaining: 30), 1)
    XCTAssertEqual(oldThresholds.weeklyNotificationThresholds.level(remaining: 10), 2)
    XCTAssertEqual(oldThresholds.resetCelebration, .off)
    XCTAssertFalse(legacy.notifyUpcomingCodexReset)
    XCTAssertFalse(legacy.notifyCodexResetCreditExpiry)
    let legacyNotifications = try JSONDecoder().decode(
      Preferences.self, from: data(#"{"notifications":true,"alerts":false}"#))
    XCTAssertFalse(legacyNotifications.notifyLowQuota)
    preferences.notificationTiming = .unfocused
    preferences.notifyQuotaReset = true
    preferences.notifyUpcomingCodexReset = true
    preferences.notifyCodexResetCreditExpiry = true
    preferences.notificationSound = true
    preferences.popupAnimation = .off
    let restoredNotifications = try JSONDecoder().decode(
      Preferences.self, from: JSONEncoder().encode(preferences))
    XCTAssertEqual(restoredNotifications.notificationTiming, .unfocused)
    XCTAssertTrue(restoredNotifications.notifyQuotaReset)
    XCTAssertTrue(restoredNotifications.notifyUpcomingCodexReset)
    XCTAssertTrue(restoredNotifications.notifyCodexResetCreditExpiry)
    XCTAssertTrue(restoredNotifications.notificationSound)
    XCTAssertEqual(restoredNotifications.popupAnimation, .off)
    let oldMusicPreferences = try JSONDecoder().decode(
      Preferences.self, from: data(#"{"musicWaveStyle":"频谱波形","musicWaveEnabled":false}"#))
    XCTAssertEqual(oldMusicPreferences.musicWaveStyle, .off)
    let legacyStyles: [(String, MusicWaveStyle)] = [
      ("旋律线", .off), ("频谱波形", .off), ("跃动音符", .bars), ("节拍涟漪", .bars),
      ("条形音频可视化", .bars), ("条形音频", .bars), ("倒映条形", .reflectedBars),
      ("短线音频", .shortLines), ("倒映短线", .reflectedLines),
      ("音符跳动", .bouncingNotes),
    ]
    for (oldStyle, expected) in legacyStyles {
      let saved = try JSONEncoder().encode(["musicWaveStyle": oldStyle])
      let restored = try JSONDecoder().decode(Preferences.self, from: saved)
      XCTAssertEqual(restored.musicWaveStyle, expected)
    }
    let disabledBars = try JSONDecoder().decode(
      Preferences.self, from: data(#"{"musicWaveStyle":"条形音频","musicWaveEnabled":false}"#))
    XCTAssertEqual(disabledBars.musicWaveStyle, .off)
    for style in MusicWaveStyle.allCases {
      preferences.musicWaveStyle = style
      let restored = try JSONDecoder().decode(
        Preferences.self, from: JSONEncoder().encode(preferences))
      XCTAssertEqual(restored.musicWaveStyle, style)
    }
    var invalid = Preferences()
    invalid.horizontalOffset = .infinity
    invalid.normalize()
    XCTAssertEqual(invalid.horizontalOffset, 0)
    XCTAssertEqual(preferences.criticalPercent, 50)
    preferences.warningPercent = 5
    preferences.normalize()
    XCTAssertEqual(preferences.criticalPercent, 50)
    preferences.setColorHex("#49A3B0", for: .antigravity)
    XCTAssertEqual(preferences.colorHex(for: .antigravity), "#49A3B0")
    preferences.setColorHex("invalid", for: .codex)
    XCTAssertEqual(preferences.colorHex(for: .codex), "#28B6A8")
    let restored = try JSONDecoder().decode(
      Preferences.self, from: JSONEncoder().encode(preferences))
    XCTAssertEqual(restored, preferences)
    XCTAssertTrue(restored.providersToFetch.contains(.antigravity))
  }
  func testNotchAndAutohideHeight() {
    XCTAssertEqual(IslandGeometry.menuHeight(safeTop: 38, visibleDelta: 39, statusBar: 24), 38)
    XCTAssertEqual(IslandGeometry.menuHeight(safeTop: 38, visibleDelta: 25, statusBar: 24), 24)
    XCTAssertEqual(IslandGeometry.menuHeight(safeTop: 38, visibleDelta: 0, statusBar: 24), 38)
    XCTAssertEqual(IslandGeometry.menuHeight(safeTop: 0, visibleDelta: 0, statusBar: 24), 24)
  }
  func testNotchEdgePlacement() {
    let notchLeft = 790.0
    let notchRight = 1010.0
    let screenWidth = 1800.0

    let leftIsland = IslandGeometry.islandLeft(
      notchLeft: notchLeft, leadingContentWidth: 136, horizontalOffset: 0,
      screenWidth: screenWidth, islandWidth: 356)
    XCTAssertEqual(leftIsland + 136 + (notchRight - notchLeft), notchRight)

    let rightIsland = IslandGeometry.islandLeft(
      notchLeft: notchLeft, leadingContentWidth: 0, horizontalOffset: 0,
      screenWidth: screenWidth, islandWidth: 356)
    XCTAssertEqual(rightIsland, notchLeft)

    let bothIsland = IslandGeometry.islandLeft(
      notchLeft: notchLeft, leadingContentWidth: 120, horizontalOffset: 0,
      screenWidth: screenWidth, islandWidth: 480)
    XCTAssertEqual(bothIsland + 120, notchLeft)
    XCTAssertEqual(bothIsland + 120 + (notchRight - notchLeft), notchRight)

    let shifted = IslandGeometry.islandLeft(
      notchLeft: notchLeft, leadingContentWidth: 136, horizontalOffset: 16,
      screenWidth: screenWidth, islandWidth: 356)
    XCTAssertEqual(shifted, leftIsland + 16)
  }
  func testStaleReadingAndPreciseSelection() {
    let reading = UsageReading(
      provider: .codex, windows: [QuotaWindow(id: "primary", title: "weekly", usedPercent: 5)],
      updatedAt: Date(timeIntervalSince1970: 1), source: "test")
    XCTAssertTrue(reading.stale(refreshMinutes: 5))
    XCTAssertNil(reading.window("secondary"))
  }
  func testCostKeepsMissingValuesMissing() throws {
    let reading = try JSONDecoder().decode(
      CostReading.self,
      from: data(
        "{\"provider\":\"codex\",\"sessionTokens\":12345,\"daily\":[{\"date\":\"2026-09-07\",\"totalTokens\":12345}]}"
      ))
    XCTAssertEqual(reading.sessionTokens, 12345)
    XCTAssertNil(reading.sessionCostUSD)
    XCTAssertNil(reading.daily?.first?.totalCost)
  }
}
