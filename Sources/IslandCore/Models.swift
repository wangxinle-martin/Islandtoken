import Foundation

public enum Provider: String, CaseIterable, Codable, Identifiable, Sendable {
  // Provider identifiers match CodexBar CLI.
  case codex, openai
  case azureOpenAI = "azureopenai"
  case claude, clinepass, cursor, opencode, opencodego
  case alibabaCodingPlan = "alibaba"
  case alibabaTokenPlan = "alibabatokenplan"
  case qwenCloud = "qwencloud"
  case factory, fireworks, gemini, antigravity, copilot, devin, zai, minimax, manus, kimi, kilo, kiro
  case vertexai, augment, jetbrains, moonshot, amp, t3chat, langdock, ollama, synthetic, openrouter
  case elevenlabs, warp, windsurf, zed, perplexity, mimo, doubao, sakana
  case abacusai = "abacus"
  case mistral, deepseek, deepinfra, codebuff, venice, commandcode, qoder, stepfun, bedrock, grok
  case groqcloud = "groq"
  case llmproxy, litellm, bifrost, aixy, deepgram, soniox, poe, chutes, neuralwatt, helmcode
  case clawrouter, longcat, sub2api, wayfinder, zenmux, aiand, zoommate, xai, xapi, notion, ibmbob
  case nous, muse, coderabbit, replicate, huggingface, raycast, pi, v0, typesafe, hyper, gitkraken
  case futureagi, devpass, atlascloud, vercel, llmman, xkiro, museai, lithosai, workbuddy, tavily
  case linkup, tinyapi, exa, cosmic, aerostack, sailresearch, sofya, fal, flora, parallel
  case claudeplatform, munito, traecn, chatbox, abliteration, opendesign, siliconflow, tripo
  case googledeveloper, trustedrouter, morse, meshy, higgsfield, googleaiultra, lumo
  // Decode existing local preferences and readings that reference the retired provider.
  case crof

  public static let catalog = allCases.filter { $0 != .crof }
  public var id: String { rawValue }
  public var name: String {
    Self.displayNames[self] ?? rawValue.prefix(1).uppercased() + rawValue.dropFirst()
  }
  // Display names follow the bundled CodexBar collector's provider catalog.
  private static let displayNames: [Provider: String] = [
    .cursor: "Grok Build", .googleaiultra: "Google AI Ultra", .lumo: "Proton Lumo",
    .openai: "OpenAI", .azureOpenAI: "Azure OpenAI", .clinepass: "ClinePass",
    .opencode: "OpenCode", .opencodego: "OpenCode Go", .alibabaTokenPlan: "Alibaba Token Plan",
    .qwenCloud: "Qwen Cloud", .factory: "Droid", .zai: "z.ai / GLM", .minimax: "MiniMax",
    .kimi: "Kimi Code", .vertexai: "Vertex AI", .jetbrains: "JetBrains AI",
    .moonshot: "Moonshot / Kimi Open Platform", .t3chat: "T3 Chat", .openrouter: "OpenRouter",
    .elevenlabs: "ElevenLabs", .mimo: "Xiaomi MiMo", .sakana: "Sakana AI", .abacusai: "Abacus AI",
    .deepseek: "DeepSeek", .deepinfra: "DeepInfra", .commandcode: "Command Code",
    .stepfun: "StepFun", .bedrock: "AWS Bedrock", .llmproxy: "LLM Proxy", .litellm: "LiteLLM",
    .clawrouter: "ClawRouter", .longcat: "LongCat", .sub2api: "sub2api", .zenmux: "ZenMux",
    .aiand: "ai&", .zoommate: "ZoomMate", .xai: "xAI", .xapi: "X API", .notion: "Notion AI",
    .ibmbob: "IBM Bob", .nous: "Nous Portal", .muse: "Muse Code", .coderabbit: "CodeRabbit",
    .huggingface: "Hugging Face", .v0: "v0", .typesafe: "TypeSafe", .hyper: "Charm Hyper",
    .gitkraken: "GitKraken AI", .futureagi: "Future AGI", .devpass: "DevPass",
    .atlascloud: "Atlas Cloud", .vercel: "Vercel AI Gateway", .llmman: "llmman", .xkiro: "xKiro",
    .museai: "Muse (muse.ai)", .lithosai: "LithosAI", .workbuddy: "WorkBuddy", .tinyapi: "TinyApi",
    .cosmic: "Cosmic AI", .sailresearch: "Sail Research", .fal: "fal", .flora: "FLORA",
    .claudeplatform: "Claude Platform", .traecn: "Trae CN", .chatbox: "Chatbox AI",
    .abliteration: "abliteration.ai", .opendesign: "OpenDesign", .siliconflow: "SiliconFlow",
    .googledeveloper: "Google Developer Program", .trustedrouter: "TrustedRouter",
  ]
  public var supportsLocalCollection: Bool { self == .codex || self == .claude }
  public var supportsCost: Bool { false }
  public var hint: String {
    switch self {
    case .codex, .claude: "优先使用 CodexBar，仅在找不到采集器时直连。"
    default: "通过本机安装或捆绑的 CodexBar 采集。"
    }
  }
  public var dashboard: URL? {
    Self.dashboardAddresses[self].flatMap { URL(string: $0) }
  }

  // Public dashboard destinations from CodexBar v0.88.3 and local provider homepages.
  private static let dashboardAddresses: [Provider: String] = [
    .kimi: "https://www.kimi.com",
    .codex: "https://chatgpt.com/settings/usage?tab=overview",
    .openai: "https://platform.openai.com/usage",
    .azureOpenAI: "https://ai.azure.com",
    .claude: "https://platform.claude.com/usage",
    .clinepass: "https://app.cline.bot/dashboard/subscription?personal=true",
    .cursor: "https://cursor.com/dashboard?tab=usage",
    .opencode: "https://opencode.ai/auth",
    .opencodego: "https://opencode.ai/auth",
    .alibabaCodingPlan: "https://modelstudio.console.alibabacloud.com/ap-southeast-1/?tab=coding-plan#/efm/coding_plan",
    .alibabaTokenPlan: "https://modelstudio.console.alibabacloud.com/ap-southeast-1/?tab=plan#/efm/subscription/token-plan",
    .qwenCloud: "https://home.qwencloud.com",
    .factory: "https://app.factory.ai/settings/billing",
    .fireworks: "https://app.fireworks.ai",
    .gemini: "https://gemini.google.com",
    .antigravity: "https://antigravity.google/",
    .copilot: "https://github.com/settings/copilot",
    .devin: "https://app.devin.ai",
    .zai: "https://z.ai/manage-apikey/coding-plan/personal/my-plan",
    .minimax: "https://platform.minimax.io/user-center/payment/coding-plan?cycle_type=3",
    .manus: "https://manus.im",
    .kilo: "https://app.kilo.ai/usage",
    .kiro: "https://app.kiro.dev/account/usage",
    .vertexai: "https://console.cloud.google.com/vertex-ai",
    .augment: "https://app.augmentcode.com/account/subscription",
    .moonshot: "https://platform.moonshot.ai/console/account",
    .amp: "https://ampcode.com/settings/usage",
    .t3chat: "https://t3.chat/settings/customization",
    .langdock: "https://app.langdock.com/settings/account/usage",
    .ollama: "https://ollama.com/settings",
    .openrouter: "https://openrouter.ai/activity",
    .elevenlabs: "https://elevenlabs.io/app/developers/usage",
    .warp: "https://docs.warp.dev/reference/cli/api-keys",
    .windsurf: "https://windsurf.com/subscription/usage",
    .perplexity: "https://www.perplexity.ai/account/usage",
    .mimo: "https://platform.xiaomimimo.com/#/console/balance",
    .doubao: "https://console.volcengine.com/ark/region:ark+cn-beijing/openManagement?LLM=%7B%7D&advancedActiveKey=subscribe",
    .sakana: "https://console.sakana.ai/billing",
    .abacusai: "https://apps.abacus.ai/chatllm/admin/compute-points-usage",
    .mistral: "https://admin.mistral.ai/organization/usage",
    .deepseek: "https://platform.deepseek.com/usage",
    .deepinfra: "https://deepinfra.com/dash",
    .codebuff: "https://www.codebuff.com/usage",
    .venice: "https://venice.ai/settings/api",
    .commandcode: "https://commandcode.ai/studio",
    .qoder: "https://qoder.com/account/usage",
    .stepfun: "https://platform.stepfun.com/plan-usage",
    .bedrock: "https://console.aws.amazon.com/bedrock",
    .grok: "https://grok.com/?_s=usage",
    .groqcloud: "https://console.groq.com/dashboard/usage",
    .aixy: "https://dash.aixy-gateway.com",
    .deepgram: "https://console.deepgram.com/project/",
    .soniox: "https://console.soniox.com",
    .poe: "https://poe.com/api/keys",
    .chutes: "https://chutes.ai",
    .neuralwatt: "https://portal.neuralwatt.com/dashboard",
    .helmcode: "https://cloud.helmcode.com/dashboard",
    .clawrouter: "https://clawrouter.openclaw.ai/dashboard/access",
    .longcat: "https://longcat.chat/platform/",
    .zenmux: "https://zenmux.ai/platform/management",
    .aiand: "https://console.aiand.com",
    .zoommate: "https://zoommate.zoom.us/#/?settings=credit-usage",
    .xai: "https://console.x.ai",
    .xapi: "https://console.x.com",
    .notion: "https://app.notion.com/",
    .ibmbob: "https://bob.ibm.com",
    .nous: "https://portal.nousresearch.com/usage",
    .muse: "https://dev.meta.ai",
    .coderabbit: "https://app.coderabbit.ai",
    .replicate: "https://replicate.com/account/billing",
    .huggingface: "https://huggingface.co/settings/billing",
    .raycast: "https://www.raycast.com/settings",
    .pi: "https://github.com/earendil-works/pi",
    .v0: "https://v0.app/settings/billing",
    .typesafe: "https://console.typesafe.ai/usage",
    .hyper: "https://hyper.charm.land",
    .gitkraken: "https://gitkraken.dev/account#ai-usage",
    .futureagi: "https://app.futureagi.com/dashboard/settings/usage-summary",
    .devpass: "https://devpass.llmgateway.io/dashboard",
    .atlascloud: "https://www.atlascloud.ai/console",
    .vercel: "https://vercel.com/d?to=%2F%5Bteam%5D%2F%7E%2Fai-gateway",
    .xkiro: "https://xkiro.com",
    .museai: "https://muse.ai/?settings_tab=general",
    .lithosai: "https://console.lithosai.cloud",
    .workbuddy: "https://www.workbuddy.cn/profile/plans-usage",
    .tavily: "https://app.tavily.com",
    .linkup: "https://app.linkup.so/organization/billing",
    .tinyapi: "https://tinyapi.rest/dashboard",
    .exa: "https://dashboard.exa.ai/api-keys",
    .cosmic: "https://app.cosmicjs.com",
    .aerostack: "https://app.aerostack.dev/settings/billing",
    .sailresearch: "https://app.sailresearch.com",
    .sofya: "https://sofya.co/dashboard",
    .fal: "https://fal.ai/dashboard/billing",
    .flora: "https://app.flora.ai",
    .parallel: "https://platform.parallel.ai",
    .claudeplatform: "https://platform.claude.com/settings/billing",
    .munito: "https://console.munito.ai",
    .traecn: "https://www.trae.cn/dashboard#usage",
    .chatbox: "https://chatboxai.app",
    .abliteration: "https://abliteration.ai",
    .opendesign: "https://open-design.ai/cloud/dashboard",
    .siliconflow: "https://cloud.siliconflow.cn",
    .tripo: "https://developers.tripo3d.ai/en/billing",
    .googledeveloper: "https://me.developers.google.com/benefits",
    .trustedrouter: "https://trustedrouter.com/console",
    .meshy: "https://www.meshy.ai/developers/keys",
    .higgsfield: "https://higgsfield.ai/me/settings",
    .googleaiultra: "https://aistudio.google.com/docs/google-ai-plan-in-other-apps",
    .lumo: "https://lumo.proton.me/docs/api#api-usage",
    .morse: "https://console.trymorse.ai",
  ]
  public var defaultColorHex: String {
    Self.defaultColors[self] ?? "#28B6A8"
  }

  // Default branding colors from CodexBar v0.88.3. Stored accent overrides take precedence.
  private static let defaultColors: [Provider: String] = [
    .codex: 0x49A3B0, .openai: 0x0F826E, .azureOpenAI: 0x0078D4, .claude: 0xCC7C5E,
    .clinepass: 0x5487C8, .cursor: 0xF54E00, .opencode: 0x3B82F6, .opencodego: 0x3B82F6,
    .alibabaCodingPlan: 0xFF6A00, .alibabaTokenPlan: 0xFF6A00, .qwenCloud: 0x615CED,
    .factory: 0xFF6B35, .fireworks: 0xF25B1C, .gemini: 0xAB87EA, .antigravity: 0x60BA7E,
    .copilot: 0xA855F7, .devin: 0x317CFF, .zai: 0xE85A6A, .minimax: 0xFE603C, .manus: 0x34322D,
    .kimi: 0xFE603C, .kilo: 0xF27027, .kiro: 0x9046FF, .vertexai: 0x4285F4, .augment: 0x1AA049,
    .jetbrains: 0xFF3399, .moonshot: 0x205DEB, .amp: 0xF34E3F, .t3chat: 0xF56647,
    .langdock: 0x5A4AE7, .ollama: 0x888888, .synthetic: 0x141414, .openrouter: 0x6467F2,
    .elevenlabs: 0xEBEBE6, .warp: 0x938BB4, .windsurf: 0x34E8BB, .zed: 0x084EFF,
    .perplexity: 0x20B2AA, .mimo: 0xFF6900, .doubao: 0x3370FF, .sakana: 0x2975DB,
    .abacusai: 0x814EE8, .mistral: 0xFF5229, .deepseek: 0x4D6BFE, .deepinfra: 0x2A3275,
    .codebuff: 0x00FF95, .venice: 0x3C8FDD, .commandcode: 0x8C4EDD, .qoder: 0x10B981,
    .stepfun: 0x2196F2, .bedrock: 0x01A88D, .grok: 0x10A37F, .groqcloud: 0xF56844,
    .llmproxy: 0x24B47E, .litellm: 0x4C89F0, .bifrost: 0x33C09E, .aixy: 0x123650,
    .deepgram: 0x6467F2, .soniox: 0x253772, .poe: 0x5D5CDE, .chutes: 0x3184FF,
    .neuralwatt: 0xD55934, .helmcode: 0x4934E1, .clawrouter: 0x596EF6, .longcat: 0x29E154,
    .sub2api: 0x14B8A6, .wayfinder: 0x10A37F, .zenmux: 0x6C5CE7, .aiand: 0xE25C2B,
    .zoommate: 0x0B5CFF, .xai: 0x8E8E93, .xapi: 0x71767B, .notion: 0x337EA9, .ibmbob: 0x0E61FA,
    .nous: 0xD6A55C, .muse: 0x0668E1, .coderabbit: 0xFF5C35, .replicate: 0x000000,
    .huggingface: 0xFFD21E, .raycast: 0xFF6363, .pi: 0x4D9ABF, .v0: 0x111111,
    .typesafe: 0x111111, .hyper: 0xFF60FF, .gitkraken: 0x179287, .futureagi: 0x7857FC,
    .devpass: 0x2563EB, .atlascloud: 0x5975F5, .vercel: 0xFFFFFF, .llmman: 0x6CC5B0,
    .xkiro: 0x52C99B, .museai: 0x0668E1, .lithosai: 0x6B7280, .workbuddy: 0x0DC8A6,
    .tavily: 0x78B0A1, .linkup: 0x202020, .tinyapi: 0xF97316, .exa: 0x0143D9,
    .cosmic: 0x29ABE2, .aerostack: 0x6366F1, .sailresearch: 0x2C4681, .sofya: 0xB0B820,
    .fal: 0x7C3AED, .flora: 0x111111, .parallel: 0x1D1C1A, .claudeplatform: 0xCC7C5E,
    .munito: 0x702CF6, .traecn: 0x4D7CFE, .chatbox: 0x228BE6, .abliteration: 0x1B1B1B,
    .opendesign: 0x202020, .siliconflow: 0x6E29F5, .tripo: 0xF8CF00, .googledeveloper: 0x5B8DEF,
    .meshy: 0xB3F12A,
    .higgsfield: 0xC4FF38,
    .googleaiultra: 0x4285F4,
    .lumo: 0x6D4AFF,
    .trustedrouter: 0xA9CDB9, .morse: 0x44566B,
  ].mapValues { (color: UInt32) in String(format: "#%06X", color) }
}

public enum ChartStyle: String, CaseIterable, Codable, Identifiable, Sendable {
  case ring, bar, segments, number, sparkline
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .ring: "圆环"
    case .bar: "进度条"
    case .segments: "分段"
    case .number: "数字"
    case .sparkline: "趋势"
    }
  }
}
public enum Accent: String, CaseIterable, Codable, Identifiable, Sendable {
  case provider, mint, blue, purple, orange, white
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .provider: "品牌色"
    case .mint: "薄荷绿"
    case .blue: "天空蓝"
    case .purple: "紫罗兰"
    case .orange: "琥珀橙"
    case .white: "纯白"
    }
  }
}
public enum IslandSideVisibility: String, CaseIterable, Codable, Identifiable, Sendable {
  case left, both, right
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .left: "左侧"
    case .both: "两侧"
    case .right: "右侧"
    }
  }
}
public enum RefreshAnimationStyle: String, CaseIterable, Codable, Identifiable, Sendable {
  case none = "关闭"
  case random = "随机"
  case native = "原生样式动画"
  case meteor = "流星划过"
  case glow = "发光闪烁"
  case sparkle = "呼吸闪点"
  case radar = "雷达扫描"
  case pixels = "像素汇聚"
  case waves = "能量波纹"
  case rain = "数据雨"
  case bloom = "花开"
  case snow = "下雪"
  public init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    let value = try container.decode(String.self)
    switch value {
    case "数字翻页": self = .native
    case "向右扫描", "电路脉冲", "双星环绕", "闪点", "闪电": self = .sparkle
    default:
      guard let style = Self(rawValue: value) else {
        throw DecodingError.dataCorruptedError(
          in: container, debugDescription: "Unknown refresh animation")
      }
      self = style
    }
  }
  public var id: String { rawValue }
}
public enum AppAppearance: String, CaseIterable, Codable, Identifiable, Sendable {
  case system = "跟随系统"
  case light = "日间"
  case dark = "夜间"
  public var id: String { rawValue }
}
public enum MusicWaveStyle: String, CaseIterable, Codable, Identifiable, Sendable {
  case off = "关闭"
  case random = "随机"
  case bars = "动画1"
  case reflectedBars = "动画6"
  case shortLines = "动画2"
  case reflectedLines = "动画5"
  case bouncingNotes = "动画3"
  case polyline = "动画4"
  public var id: String { rawValue }
  public var displayName: String {
    switch self {
    case .bars: "条形音频"
    case .reflectedBars: "倒映条形"
    case .shortLines: "短线音频"
    case .reflectedLines: "倒映短线"
    case .bouncingNotes: "音符跳动"
    case .polyline: "折线音频"
    case .off, .random: rawValue
    }
  }
}
public struct SideConfiguration: Codable, Equatable, Sendable {
  public var provider: Provider
  public var isVisible = true
  private var selectedIDs = ["primary"]
  public var windowIDs: [String] {
    get { selectedIDs }
    set {
      var seen = Set<String>()
      let ids = newValue.filter { !$0.isEmpty && seen.insert($0).inserted }
      selectedIDs = ids.isEmpty ? ["primary"] : ids
    }
  }
  // Compatibility for single-window callers and older configuration edits.
  public var windowID: String {
    get { windowIDs[0] }
    set { windowIDs = [newValue] }
  }
  private var selectedStyles: [ChartStyle] = [.ring]
  public var styles: [ChartStyle] {
    get { selectedStyles }
    set {
      var seen = Set<ChartStyle>()
      let unique = newValue.filter { seen.insert($0).inserted }
      if !unique.isEmpty { selectedStyles = unique }
    }
  }
  public var style: ChartStyle {
    get { styles[0] }
    set { styles = [newValue] }
  }
  private var windowStyles: [String: [ChartStyle]] = [:]

  public func isCredit(_ id: String) -> Bool {
    (provider == .codex && id == Self.codexCreditsID)
      || (provider == .copilot && id == Self.copilotCreditsID)
  }

  public func styles(for id: String) -> [ChartStyle] {
    windowStyles[id] ?? (isCredit(id) ? [.number] : styles)
  }

  public mutating func setStyles(_ values: [ChartStyle], for id: String) {
    var seen = Set<ChartStyle>()
    let valid = values.filter { seen.insert($0).inserted && !(isCredit(id) && $0 == .sparkline) }
    if !valid.isEmpty { windowStyles[id] = valid }
  }

  public func displayStyles(for id: String? = nil, revealed: Bool, hasQuota: Bool) -> [ChartStyle] {
    let styles = id.map { self.styles(for: $0) } ?? self.styles
    if revealed && hasQuota && !styles.contains(.number) {
      return styles + [.number]
    }
    return styles
  }
  public var accent: Accent = .provider
  public var showIcon = true
  public var showName = false
  public init(
    provider: Provider, style: ChartStyle = .ring, windowIDs: [String] = ["primary"]
  ) {
    self.provider = provider
    self.style = style
    self.windowIDs = windowIDs
  }
  public func displayWindowIDs(reading: UsageReading?) -> [String] {
    guard let reading else { return windowIDs }
    if provider == .copilot, reading.copilotCredits != nil, reading.windows.isEmpty {
      return [Self.copilotCreditsID]
    }
    let selected = Set(windowIDs)
    var known = reading.windows.compactMap { selected.contains($0.id) ? $0.id : nil }
    guard known != windowIDs else { return known }
    let knownSet = Set(known)
    for id in windowIDs where !knownSet.contains(id) {
      known.append(id)
    }
    return known
  }
  private enum CodingKeys: String, CodingKey {
    case provider, isVisible, windowID, windowIDs, style, styles, windowStyles, accent, showIcon, showName
  }
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    provider = try c.decode(Provider.self, forKey: .provider)
    isVisible = try c.decodeIfPresent(Bool.self, forKey: .isVisible) ?? true
    let legacyID = try c.decodeIfPresent(String.self, forKey: .windowID) ?? "primary"
    let rawStyle = try c.decodeIfPresent(String.self, forKey: .style) ?? "ring"
    style = ChartStyle(rawValue: rawStyle) ?? .number
    if let overrides = try c.decodeIfPresent([String: [String]].self, forKey: .windowStyles) {
      for (id, raw) in overrides {
        setStyles(raw.compactMap(ChartStyle.init(rawValue:)), for: id)
      }
    }
    if let rawStyles = try c.decodeIfPresent([String].self, forKey: .styles) {
      styles = rawStyles.compactMap(ChartStyle.init(rawValue:))
    }
    accent = try c.decodeIfPresent(Accent.self, forKey: .accent) ?? .provider
    showIcon = try c.decodeIfPresent(Bool.self, forKey: .showIcon) ?? true
    showName = try c.decodeIfPresent(Bool.self, forKey: .showName) ?? false
    if let ids = try c.decodeIfPresent([String].self, forKey: .windowIDs) {
      windowIDs = ids
    } else if rawStyle == "dualPeriod" {
      if provider == .antigravity {
        let prefix = "antigravity-quota-summary-"
        let group = legacyID == "secondary" || legacyID.hasPrefix(prefix + "3p-") ? "3p" : "gemini"
        windowIDs = [prefix + group + "-5h", prefix + group + "-weekly"]
      } else {
        windowIDs =
          ["primary", "secondary"].contains(legacyID) ? ["primary", "secondary"] : [legacyID]
      }
    } else {
      windowIDs = [legacyID]
    }
  }
  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(provider, forKey: .provider)
    try c.encode(isVisible, forKey: .isVisible)
    try c.encode(windowIDs, forKey: .windowIDs)
    try c.encode(style, forKey: .style)
    try c.encode(styles, forKey: .styles)
    if !windowStyles.isEmpty { try c.encode(windowStyles, forKey: .windowStyles) }
    try c.encode(accent, forKey: .accent)
    try c.encode(showIcon, forKey: .showIcon)
    try c.encode(showName, forKey: .showName)
  }
}
public enum DetailInteraction: String, CaseIterable, Identifiable, Sendable {
  case click, hover, none
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .click: "点击时显示详情"
    case .hover: "悬停时显示详情"
    case .none: "不显示详情"
    }
  }
}

public struct IslandProviderLayout: Codable, Equatable, Sendable {
  public var left: [Provider] = []
  public var right: [Provider] = []
  public var configurations: [Provider: SideConfiguration] = [:]

  fileprivate func configuration(for provider: Provider) -> SideConfiguration {
    configurations[provider] ?? SideConfiguration(provider: provider)
  }
}

public enum RefreshLowPowerMode: String, Codable, CaseIterable, Sendable {
  case off, on, automatic
}

public enum NotificationTiming: String, Codable, CaseIterable, Sendable {
  case always, unfocused
}

public struct QuotaNotificationThresholds: Codable, Equatable, Sendable {
  public var enabled = true
  public var warning: Double = 20
  public var critical: Double = 5

  public init(enabled: Bool = true, warning: Double = 20, critical: Double = 5) {
    self.enabled = enabled
    self.warning = warning
    self.critical = critical
  }

  public func level(remaining: Double) -> Int {
    guard enabled else { return 0 }
    return remaining <= min(critical, warning) ? 2 : remaining <= warning ? 1 : 0
  }

  mutating func normalize() {
    warning = min(100, max(0, warning.isFinite ? warning : 20))
    critical = min(warning, max(0, critical.isFinite ? critical : 5))
  }
}

public enum ResetCelebration: String, CaseIterable, Codable, Identifiable, Sendable {
  case off = "关闭"
  case session = "会话"
  case weekly = "每周"
  case both = "两者"

  public var id: String { rawValue }
}

public enum CodexReminderStage: Int, Codable, Sendable {
  case day = 1
  case hour

  public init?(deadline: Date, now: Date) {
    let remaining = deadline.timeIntervalSince(now)
    guard remaining > 0, remaining <= 86_400 else { return nil }
    self = remaining <= 3_600 ? .hour : .day
  }
}

public enum PopupAnimationStyle: String, Codable, CaseIterable, Identifiable, Sendable {
  case off = "关闭"
  case pop = "弹出"

  public var id: String { rawValue }
}

public enum RefreshCadence: Int, CaseIterable, Sendable {
  case manual = -1
  case adaptive = -2
  case agentAware = 0
  case oneMinute = 1
  case twoMinutes = 2
  case fiveMinutes = 5
  case fifteenMinutes = 15
  case thirtyMinutes = 30

  public var isAdaptive: Bool { self == .adaptive || self == .agentAware }

  public func interval(
    now: Date, lastOpen: Date?, agentActive: Bool, lowPower: Bool, thermalPressure: Bool
  ) -> Int? {
    guard self != .manual else { return nil }
    if lowPower || (isAdaptive && thermalPressure) { return 30 }
    guard isAdaptive else { return rawValue }
    let elapsed = lastOpen.map { now.timeIntervalSince($0) } ?? .infinity
    if elapsed <= 5 * 60 { return 2 }
    if elapsed <= 60 * 60 || (self == .agentAware && agentActive) { return 5 }
    return elapsed < 4 * 60 * 60 ? 15 : 30
  }
}

public struct Preferences: Codable, Equatable, Sendable {
  public var left = SideConfiguration(
    provider: .claude, style: .ring, windowIDs: ["primary", "secondary"])
  public var right = SideConfiguration(
    provider: .codex, style: .number, windowIDs: ["primary", "secondary"])
  public var enabled: [Provider] = [.claude, .codex]
  public var remaining = true
  public var alwaysShow = true
  public var hoverExpand = true
  public var clickExpand = false
  public var showMenuBarIcon = true
  public var showIsland = true
  public var openDashboardOnLaunch = true
  public var debugMenuEnabled = false
  public var islandSideVisibility: IslandSideVisibility = .both
  private var islandLayout: IslandProviderLayout?
  public var refreshMinutes = 5
  public var checkBaidu = true
  public var checkGoogle = true
  public var refreshOnOpen = false
  public var lowPowerMode: RefreshLowPowerMode = .off
  public var sideWidth: Double = 124
  public var screenID = "auto"
  public var verticalOffset: Double = 0
  public var horizontalOffset: Double = 0
  public var alerts = true
  public var warningPercent: Double = 20
  public var criticalPercent: Double = 5
  public var cliPath = ""
  public var notifications = false
  public var notificationTiming: NotificationTiming = .always
  public var notifyLowQuota = true
  public var notifyQuotaReset = false
  public var notifyUpcomingCodexReset = false
  public var notifyCodexResetCreditExpiry = false
  public var notificationSound = false
  public var notifyLoginExpiry = false
  public var notifySessionDepletion = false
  public var notifyPace = false
  public var notificationScreenText = false
  public var sessionNotificationThresholds = QuotaNotificationThresholds()
  public var weeklyNotificationThresholds = QuotaNotificationThresholds()
  public var celebrateReset = true
  public var resetCelebration: ResetCelebration = .both
  public var absoluteResetTime = true
  public var refreshDigitFlip = true
  public var refreshMeteor = true
  public var refreshAnimation: RefreshAnimationStyle = .random
  public var popupAnimation: PopupAnimationStyle = .pop
  public var appearance: AppAppearance = .system
  public var musicWaveStyle: MusicWaveStyle = .off
  public var providerColors: [String: String] = [:]
  private var popupCardOverrides: [String: Bool] = [:]
  public init() {}
  private enum CodingKeys: String, CodingKey {
    case left, right, enabled, remaining, alwaysShow, hoverExpand, clickExpand, showMenuBarIcon,
      showIsland, openDashboardOnLaunch, islandSideVisibility, islandLayout, debugMenuEnabled
    case refreshMinutes, sideWidth, screenID, verticalOffset, horizontalOffset, alerts, warningPercent,
      criticalPercent, cliPath, notifications, celebrateReset, absoluteResetTime,
      refreshDigitFlip, refreshMeteor, refreshAnimation, providerColors,
      musicWaveStyle, popupCardOverrides, refreshOnOpen, lowPowerMode, checkBaidu, checkGoogle
    case notificationTiming, notifyLowQuota, notifyQuotaReset, notificationSound, popupAnimation, appearance
    case notifyUpcomingCodexReset, notifyCodexResetCreditExpiry
    case notifyLoginExpiry, notifySessionDepletion, notifyPace, notificationScreenText,
      sessionNotificationThresholds, weeklyNotificationThresholds, resetCelebration
  }
  public init(from decoder: Decoder) throws {
    self.init()
    let c = try decoder.container(keyedBy: CodingKeys.self)
    left = try c.decodeIfPresent(SideConfiguration.self, forKey: .left) ?? left
    right = try c.decodeIfPresent(SideConfiguration.self, forKey: .right) ?? right
    enabled = try c.decodeIfPresent([Provider].self, forKey: .enabled) ?? enabled
    remaining = try c.decodeIfPresent(Bool.self, forKey: .remaining) ?? remaining
    alwaysShow = try c.decodeIfPresent(Bool.self, forKey: .alwaysShow) ?? alwaysShow
    hoverExpand = try c.decodeIfPresent(Bool.self, forKey: .hoverExpand) ?? hoverExpand
    clickExpand = try c.decodeIfPresent(Bool.self, forKey: .clickExpand) ?? clickExpand
    showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? showMenuBarIcon
    debugMenuEnabled = try c.decodeIfPresent(Bool.self, forKey: .debugMenuEnabled) ?? debugMenuEnabled
    showIsland = try c.decodeIfPresent(Bool.self, forKey: .showIsland) ?? showIsland
    openDashboardOnLaunch =
      try c.decodeIfPresent(Bool.self, forKey: .openDashboardOnLaunch) ?? openDashboardOnLaunch
    islandSideVisibility =
      try c.decodeIfPresent(IslandSideVisibility.self, forKey: .islandSideVisibility)
      ?? islandSideVisibility
    islandLayout = try c.decodeIfPresent(IslandProviderLayout.self, forKey: .islandLayout)
    refreshMinutes = try c.decodeIfPresent(Int.self, forKey: .refreshMinutes) ?? refreshMinutes
    checkBaidu = try c.decodeIfPresent(Bool.self, forKey: .checkBaidu) ?? checkBaidu
    checkGoogle = try c.decodeIfPresent(Bool.self, forKey: .checkGoogle) ?? checkGoogle
    refreshOnOpen = try c.decodeIfPresent(Bool.self, forKey: .refreshOnOpen) ?? refreshOnOpen
    lowPowerMode = (try? c.decodeIfPresent(RefreshLowPowerMode.self, forKey: .lowPowerMode)) ?? lowPowerMode
    sideWidth = try c.decodeIfPresent(Double.self, forKey: .sideWidth) ?? sideWidth
    screenID = try c.decodeIfPresent(String.self, forKey: .screenID) ?? screenID
    verticalOffset = try c.decodeIfPresent(Double.self, forKey: .verticalOffset) ?? verticalOffset
    horizontalOffset = try c.decodeIfPresent(Double.self, forKey: .horizontalOffset) ?? horizontalOffset
    alerts = try c.decodeIfPresent(Bool.self, forKey: .alerts) ?? alerts
    warningPercent = try c.decodeIfPresent(Double.self, forKey: .warningPercent) ?? warningPercent
    criticalPercent =
      try c.decodeIfPresent(Double.self, forKey: .criticalPercent) ?? criticalPercent
    cliPath = try c.decodeIfPresent(String.self, forKey: .cliPath) ?? cliPath
    notifications = try c.decodeIfPresent(Bool.self, forKey: .notifications) ?? notifications
    notificationTiming = (try? c.decodeIfPresent(NotificationTiming.self, forKey: .notificationTiming))
      ?? notificationTiming
    notifyLowQuota = try c.decodeIfPresent(Bool.self, forKey: .notifyLowQuota) ?? alerts
    notifyQuotaReset = try c.decodeIfPresent(Bool.self, forKey: .notifyQuotaReset) ?? notifyQuotaReset
    notifyUpcomingCodexReset = try c.decodeIfPresent(Bool.self, forKey: .notifyUpcomingCodexReset)
      ?? notifyUpcomingCodexReset
    notifyCodexResetCreditExpiry = try c.decodeIfPresent(Bool.self, forKey: .notifyCodexResetCreditExpiry)
      ?? notifyCodexResetCreditExpiry
    notificationSound = try c.decodeIfPresent(Bool.self, forKey: .notificationSound) ?? notificationSound
    notifyLoginExpiry = try c.decodeIfPresent(Bool.self, forKey: .notifyLoginExpiry) ?? notifyLoginExpiry
    notifySessionDepletion = try c.decodeIfPresent(Bool.self, forKey: .notifySessionDepletion) ?? notifySessionDepletion
    notifyPace = try c.decodeIfPresent(Bool.self, forKey: .notifyPace) ?? notifyPace
    notificationScreenText = try c.decodeIfPresent(Bool.self, forKey: .notificationScreenText) ?? notificationScreenText
    let legacyThresholds = QuotaNotificationThresholds(warning: warningPercent, critical: criticalPercent)
    sessionNotificationThresholds = try c.decodeIfPresent(QuotaNotificationThresholds.self, forKey: .sessionNotificationThresholds)
      ?? legacyThresholds
    weeklyNotificationThresholds = try c.decodeIfPresent(QuotaNotificationThresholds.self, forKey: .weeklyNotificationThresholds)
      ?? legacyThresholds
    popupAnimation = (try? c.decodeIfPresent(PopupAnimationStyle.self, forKey: .popupAnimation))
      ?? popupAnimation
    celebrateReset = try c.decodeIfPresent(Bool.self, forKey: .celebrateReset) ?? celebrateReset
    resetCelebration = (try? c.decodeIfPresent(ResetCelebration.self, forKey: .resetCelebration))
      ?? (celebrateReset ? .both : .off)
    absoluteResetTime =
      try c.decodeIfPresent(Bool.self, forKey: .absoluteResetTime) ?? absoluteResetTime
    refreshDigitFlip =
      try c.decodeIfPresent(Bool.self, forKey: .refreshDigitFlip) ?? refreshDigitFlip
    refreshMeteor = try c.decodeIfPresent(Bool.self, forKey: .refreshMeteor) ?? refreshMeteor
    refreshAnimation =
      try c.decodeIfPresent(RefreshAnimationStyle.self, forKey: .refreshAnimation)
      ?? (refreshDigitFlip ? .native : refreshMeteor ? .meteor : .sparkle)
    providerColors = try c.decodeIfPresent([String: String].self, forKey: .providerColors) ?? providerColors
    appearance =
      (try? c.decodeIfPresent(AppAppearance.self, forKey: .appearance)) ?? appearance
    popupCardOverrides = try c.decodeIfPresent([String: Bool].self, forKey: .popupCardOverrides) ?? [:]
    let legacyMusic = try decoder.container(keyedBy: LegacyMusicKeys.self)
    let wasEnabled = try legacyMusic.decodeIfPresent(Bool.self, forKey: .musicWaveEnabled)
    if wasEnabled != false, let style = try c.decodeIfPresent(String.self, forKey: .musicWaveStyle) {
      switch style {
      case "跃动音符", "节拍涟漪", "条形音频可视化", "条形音频":
        musicWaveStyle = .bars
      case "倒映条形":
        musicWaveStyle = .reflectedBars
      case "短线音频":
        musicWaveStyle = .shortLines
      case "倒映短线":
        musicWaveStyle = .reflectedLines
      case "音符跳动":
        musicWaveStyle = .bouncingNotes
      case "折线音频":
        musicWaveStyle = .polyline
      default:
        musicWaveStyle = MusicWaveStyle(rawValue: style) ?? .off
      }
    }
    normalize()
  }
  private enum LegacyMusicKeys: String, CodingKey {
    case musicWaveEnabled
  }

  public var detailEntryCount: Int {
    [clickExpand, hoverExpand, showMenuBarIcon].filter { $0 }.count
  }
  private var resolvedIslandLayout: IslandProviderLayout {
    if let islandLayout { return islandLayout }
    var layout = IslandProviderLayout()
    layout.configurations[left.provider] = left
    if right.provider != left.provider || right.isVisible {
      layout.configurations[right.provider] = right
    }
    if left.isVisible { layout.left = [left.provider] }
    if right.isVisible && !layout.left.contains(right.provider) { layout.right = [right.provider] }
    if islandSideVisibility == .left {
      layout.left += layout.right
      layout.right = []
    } else if islandSideVisibility == .right {
      layout.right = layout.left + layout.right
      layout.left = []
    }
    return layout
  }

  public var islandLeftProviders: [Provider] { resolvedIslandLayout.left.filter { enabled.contains($0) } }
  public var islandRightProviders: [Provider] { resolvedIslandLayout.right.filter { enabled.contains($0) } }

  public func islandConfiguration(for provider: Provider) -> SideConfiguration {
    resolvedIslandLayout.configuration(for: provider)
  }

  public mutating func setIslandConfiguration(_ configuration: SideConfiguration) {
    var layout = resolvedIslandLayout
    layout.configurations[configuration.provider] = configuration
    islandLayout = layout
  }

  @discardableResult
  public mutating func placeIslandProvider(
    _ provider: Provider, on side: IslandSideVisibility?, before target: Provider? = nil
  ) -> Bool {
    guard enabled.contains(provider), side != .both, provider != target else { return false }
    var layout = resolvedIslandLayout
    layout.left.removeAll { $0 == provider }
    layout.right.removeAll { $0 == provider }
    if side == .left {
      layout.left.insert(provider, at: target.flatMap { layout.left.firstIndex(of: $0) } ?? layout.left.count)
    } else if side == .right {
      layout.right.insert(provider, at: target.flatMap { layout.right.firstIndex(of: $0) } ?? layout.right.count)
    }
    islandLayout = layout
    return true
  }

  public mutating func swapIslandSides() {
    var layout = resolvedIslandLayout
    let left = layout.left
    layout.left = layout.right
    layout.right = left
    islandLayout = layout
  }

  public var visibleIslandSides: [SideConfiguration] {
    let layout = resolvedIslandLayout
    return (layout.left + layout.right).compactMap { provider in
      enabled.contains(provider) ? layout.configuration(for: provider) : nil
    }
  }
  public var islandHeadlinePlacement: IslandSideVisibility? {
    let layout = resolvedIslandLayout
    let hasLeft = layout.left.contains(where: enabled.contains)
    let hasRight = layout.right.contains(where: enabled.contains)
    if hasLeft && hasRight { return .both }
    if hasLeft { return .left }
    if hasRight { return .right }
    return nil
  }
  public var isIslandVisible: Bool { showIsland && islandHeadlinePlacement != nil }
  public var detailInteraction: DetailInteraction {
    get { hoverExpand ? .hover : (clickExpand ? .click : .none) }
    set {
      clickExpand = newValue == .click
      hoverExpand = newValue == .hover
    }
  }
  public func showsPopupCard(for provider: Provider) -> Bool {
    popupCardOverrides[provider.rawValue]
      ?? visibleIslandSides.contains { $0.provider == provider }
  }
  public mutating func setShowsPopupCard(_ visible: Bool, for provider: Provider) {
    popupCardOverrides[provider.rawValue] = visible
  }
  public var popupProviders: [Provider] {
    // Island cards are visible by default. Other enabled providers must opt in.
    var seen = Set<Provider>()
    let island = visibleIslandSides.map(\.provider).filter {
      seen.insert($0).inserted && popupCardOverrides[$0.rawValue] != false
    }
    let additional = enabled.filter {
      popupCardOverrides[$0.rawValue] == true && seen.insert($0).inserted
    }
    return island + additional
  }

  public var providersToFetch: [Provider] {
    Provider.allCases
      .filter { enabled.contains($0) }
      .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
  }
  public func colorHex(for provider: Provider) -> String {
    providerColors[provider.rawValue] ?? provider.defaultColorHex
  }
  public mutating func setColorHex(_ value: String, for provider: Provider) {
    let normalized = Self.normalizedHex(value)
    if normalized == provider.defaultColorHex {
      providerColors.removeValue(forKey: provider.rawValue)
    } else {
      providerColors[provider.rawValue] = normalized
    }
  }
  public static func normalizedHex(_ value: String) -> String {
    let digits = value.trimmingCharacters(in: .whitespacesAndNewlines)
      .uppercased()
      .replacingOccurrences(of: "#", with: "")
    guard digits.count == 6, digits.allSatisfy({ $0.isHexDigit }) else { return "#28B6A8" }
    return "#\(digits)"
  }
  public mutating func normalize() {
    // Legacy configurations could enable both triggers. Prefer their hover choice.
    if hoverExpand { clickExpand = false }
    // Hidden island entry points are unreachable; preserve the menu bar route.
    refreshMinutes = (RefreshCadence(rawValue: refreshMinutes) ?? .fiveMinutes).rawValue
    sideWidth = min(180, max(104, sideWidth.isFinite ? sideWidth : 124))
    verticalOffset = min(80, max(0, verticalOffset.isFinite ? verticalOffset : 0))
    horizontalOffset = min(1000, max(-1000, horizontalOffset.isFinite ? horizontalOffset : 0))
    warningPercent = min(50, max(5, warningPercent.isFinite ? warningPercent : 20))
    sessionNotificationThresholds.normalize()
    weeklyNotificationThresholds.normalize()
    criticalPercent = min(50, max(1, criticalPercent.isFinite ? criticalPercent : 5))
    // The island can only display providers that have been explicitly enabled.
    // Preserve legacy side selections by enabling them during migration.
    var available = Set(enabled)
    if islandLayout == nil {
      available.insert(left.provider)
      available.insert(right.provider)
    }
    enabled = Provider.allCases.filter(available.contains)
    if var layout = islandLayout {
      layout.left = layout.left.filter { available.remove($0) != nil }
      layout.right = layout.right.filter { available.remove($0) != nil }
      islandLayout = layout
    }
    if !isIslandVisible { showMenuBarIcon = true }
    providerColors = providerColors.reduce(into: [:]) { colors, entry in
      guard let provider = Provider(rawValue: entry.key) else { return }
      let color = Self.normalizedHex(entry.value)
      if color != provider.defaultColorHex { colors[provider.rawValue] = color }
    }
  }
}

public struct QuotaWindow: Codable, Identifiable, Equatable, Sendable {
  public var id: String
  public var title: String
  public var usedPercent: Double?
  public var minutes: Int?
  public var resetsAt: Date?
  public var resetDescription: String?
  public var nextRegenPercent: Double?
  public var remainingTokens: Double?
  public init(
    id: String, title: String, usedPercent: Double?, minutes: Int? = nil, resetsAt: Date? = nil,
    resetDescription: String? = nil, remainingTokens: Double? = nil, nextRegenPercent: Double? = nil
  ) {
    self.id = id
    self.title = title
    self.usedPercent = usedPercent
    self.minutes = minutes
    self.resetsAt = resetsAt
    self.resetDescription = resetDescription
    self.remainingTokens = remainingTokens
    self.nextRegenPercent = nextRegenPercent
  }
  public var remainingPercent: Double? {
    percent(remaining: true)
  }
  public func percent(remaining: Bool) -> Double? {
    guard let usedPercent, usedPercent.isFinite else { return nil }
    return min(100, max(0, remaining ? 100 - usedPercent : usedPercent))
  }
}
public struct ResetCredit: Codable, Sendable {
  public var expiresAt: Date?
  public init(expiresAt: Date?) { self.expiresAt = expiresAt }
}
public struct ResetCreditSummary: Codable, Sendable {
  public let available: Int
  public let nextExpiresAt: Date?
}
public struct ProviderPrepaidBalance: Codable, Sendable {
  public let amount: Double
  public let currencyCode: String
}

public struct UsageReading: Codable, Sendable {
  public var provider: Provider
  public var windows: [QuotaWindow]
  public var updatedAt: Date
  public var source: String
  public var plan: String?
  public var accountEmail: String?
  public var accountLabel: String?
  public var displayAccount: String? {
    for case let value? in [accountEmail, accountLabel] {
      let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
      if !name.isEmpty { return name }
    }
    return nil
  }
  public struct CopilotCredits: Codable, Equatable, Sendable {
    public var amount: Double?
    public var total: Double?
    public let used: String
    public let caption: String
    public let reset: String?

    public init(amount: Double?, total: Double?, used: String, caption: String, reset: String?) {
      self.amount = amount
      self.total = total
      self.used = used
      self.caption = caption
      self.reset = reset
    }
  }
  public var copilotCredits: CopilotCredits?
  public var credits: Double?
  public var prepaidBalance: ProviderPrepaidBalance?
  public var error: String?
  public var resetCredits: [ResetCredit]?
  public var resetCreditSummary: ResetCreditSummary?
  public init(
    provider: Provider, windows: [QuotaWindow] = [], updatedAt: Date = Date(), source: String,
    plan: String? = nil, credits: Double? = nil, error: String? = nil
  ) {
    self.provider = provider
    self.windows = windows
    self.updatedAt = updatedAt
    self.source = source
    self.plan = plan
    self.credits = credits
    self.error = error
  }
  public var popupWindows: [QuotaWindow] {
    windows
  }

  public func window(_ id: String) -> QuotaWindow? { windows.first { $0.id == id } }
  public func stale(now: Date = Date(), refreshMinutes: Int) -> Bool {
    error != nil || now.timeIntervalSince(updatedAt) > Double(refreshMinutes * 120)
  }
}
public struct Sample: Codable, Identifiable, Sendable {
  public var provider: Provider
  public var windowID: String
  public var date: Date
  public var used: Double
  public var id: String { "\(provider.rawValue)-\(windowID)-\(date.timeIntervalSince1970)" }
  public init(provider: Provider, windowID: String, date: Date, used: Double) {
    self.provider = provider
    self.windowID = windowID
    self.date = date
    self.used = used
  }
}
public struct DailyCost: Codable, Identifiable, Sendable {
  public var date: String
  public var totalTokens: Int?
  public var totalCost: Double?
  public var id: String { date }
}
public struct CostReading: Codable, Sendable {
  public var provider: String
  public var sessionTokens: Int?
  public var sessionCostUSD: Double?
  public var last30DaysTokens: Int?
  public var last30DaysCostUSD: Double?
  public var daily: [DailyCost]?
}

public enum IslandGeometry {
  public static let screenEdgeInset = 24.0

  public static func menuHeight(safeTop: Double, visibleDelta: Double, statusBar: Double) -> Double
  {
    let measured = visibleDelta - 1
    if measured > 0 { return safeTop > 0 ? min(measured, safeTop) : min(measured, 48) }
    return safeTop > 0 ? safeTop : max(24, statusBar)
  }

  /// Returns the screen-local leading edge for an Island whose internal notch
  /// spacer must begin at `notchLeft` when the user has not applied an offset.
  /// Keeping this edge as the source of truth avoids centering arithmetic that
  /// can introduce a half-pixel mismatch on asymmetric, one-sided layouts.
  public static func islandLeft(
    notchLeft: Double,
    leadingContentWidth: Double,
    horizontalOffset: Double,
    screenWidth: Double,
    islandWidth: Double,
    edgeInset: Double = IslandGeometry.screenEdgeInset
  ) -> Double {
    let desired = notchLeft - leadingContentWidth + horizontalOffset
    let minimum = edgeInset
    let maximum = screenWidth - islandWidth - edgeInset
    // Match the previous centered fallback when the Island is wider than the
    // usable screen width. Normal layout constrains it before reaching here.
    guard maximum >= minimum else { return (screenWidth - islandWidth) / 2 }
    return min(maximum, max(minimum, desired))
  }
}
