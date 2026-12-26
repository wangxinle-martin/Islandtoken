import Foundation
import IslandCore
import LocalAuthentication
import Security

enum UsageService {
  static let browserAuthorizationFailed =
    "浏览器授权未完成。请确认已在浏览器登录，并在 macOS 钥匙串提示出现时允许访问，然后重试。"

  private static let defaultCLIPaths: [String] = {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    return [
      Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/CodexBarCLI").path,
      "/Applications/CodexBar.app/Contents/Helpers/CodexBarCLI",
      home + "/Applications/CodexBar.app/Contents/Helpers/CodexBarCLI",
      "/opt/homebrew/bin/codexbar", "/usr/local/bin/codexbar",
    ]
  }()

  static func resolveCLI(custom: String = "") -> String? {
    func isExecutable(_ path: String) -> Bool {
      var directory: ObjCBool = false
      return !path.isEmpty && FileManager.default.fileExists(atPath: path, isDirectory: &directory)
        && !directory.boolValue && FileManager.default.isExecutableFile(atPath: path)
    }
    let customPath = (custom as NSString).expandingTildeInPath
    if isExecutable(customPath) { return customPath }
    return defaultCLIPaths.first(where: isExecutable)
  }
  static func fetch(
    _ provider: Provider, preferences: Preferences, authorizeBrowserCookies: Bool = false
  ) async throws -> UsageReading {
    guard let cli = resolveCLI(custom: preferences.cliPath) else {
      if provider.supportsLocalCollection && !authorizeBrowserCookies {
        return try await direct(provider)
      }
      throw UsageError.message("未找到本地登录或 CodexBar 采集程序。")
    }
    if authorizeBrowserCookies {
      // Refresh the same helper's cache, then collect with the saved source.
      // Cookie refresh reports classified failures in JSON even on nonzero exit.
      let result = try await ProcessRunner.run(
        cli, arguments: ["cookie", "refresh", "--provider", provider.rawValue,
                         "--allow-keychain-prompt", "--format", "json"], timeout: 120)
      try validateBrowserRefresh(result, provider: provider)
    }
    return try await codexBar(provider, cli: cli)
  }

  static func validateBrowserRefresh(_ data: Data, provider: Provider) throws {
    struct Result: Decodable {
      let provider: String
      let status: String
      let message: String?
    }
    guard let rows = try? JSONDecoder().decode([Result].self, from: data),
          let row = rows.first(where: { $0.provider == provider.rawValue }) else {
      throw UsageError.message("无法确认浏览器授权结果，请检查 CodexBar 版本。")
    }
    guard row.status != "refreshed" else { return }
    // Map only recognized messages. Never surface raw helper output.
    let message = row.message?.lowercased() ?? ""
    let reason: String
    if row.status == "skipped" {
      reason = "浏览器授权已跳过，请将 Cookie 模式设为自动。"
    } else if message.contains("disabled in codexbar") {
      reason = "CodexBar 已禁用钥匙串访问，请在 CodexBar 设置中开启。"
    } else if row.status == "blocked" || message.contains("decryption was declined in keychain") {
      reason = "钥匙串访问受阻，请重新授权并在系统提示中允许访问。"
    } else if message.contains("permission was denied") {
      reason = "浏览器会话访问被拒绝，请检查访问权限。"
    } else if message.contains("could not be reached") {
      reason = "无法连接提供商，请检查网络后重试。"
    } else if message.contains("rate limited") {
      reason = "请求受到限流，将在下一刷新周期重试。"
    } else if message.contains("could not be saved") || message.contains("cache could not be read") {
      reason = "无法读写浏览器登录缓存，请检查 CodexBar 配置。"
    } else if message.contains("rejected the browser session") || message.contains("no browser session") {
      reason = provider == .workbuddy ? "未验证到有效的 WorkBuddy 网页登录，请在 Chrome 中登录后重新授权。" : UsageParser.loginExpiredError
    } else {
      reason = browserAuthorizationFailed
    }
    throw UsageError.message(reason)
  }

  private static func codexBar(_ provider: Provider, cli: String) async throws -> UsageReading {
    let data = try await ProcessRunner.run(
      cli, arguments: ["usage", "--provider", provider.rawValue, "--format", "json"])
    return try UsageParser.codexBar(data, provider: provider)
  }
  private static func direct(_ provider: Provider) async throws -> UsageReading {
    let localCredentials = try await Task.detached(priority: .utility) {
      try credentials(provider)
    }.value
    let endpoint =
      provider == .codex
      ? "https://chatgpt.com/backend-api/wham/usage" : "https://api.anthropic.com/api/oauth/usage"
    var request = URLRequest(url: URL(string: endpoint)!)
    request.timeoutInterval = 30
    request.setValue("Bearer \(localCredentials.accessToken)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let accountID = localCredentials.accountID {
      request.setValue(accountID, forHTTPHeaderField: "ChatGPT-Account-Id")
    }
    if provider == .claude {
      request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
      request.setValue("claude-code/2.1.121", forHTTPHeaderField: "User-Agent")
    }
    // Ephemeral session: no cookie persistence or credential-bearing URL cache.
    let configuration = URLSessionConfiguration.ephemeral
    configuration.httpCookieStorage = nil
    let session = URLSession(
      configuration: configuration, delegate: NoRedirectDelegate(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    let data: Data
    let response: URLResponse
    do { (data, response) = try await session.data(for: request) } catch {
      throw UsageError.message("网络连接失败，请检查网络或代理设置。")
    }
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard status == 200 else { throw UsageError.message(UsageParser.safeError("HTTP \(status)")) }
    var reading = try provider == .codex ? UsageParser.directCodex(data) : UsageParser.directClaude(data)
    // The quota endpoints intentionally omit profile data. Use only the email claim already
    // present in the local OAuth identity token; do not make a second profile request.
    reading.accountEmail = localCredentials.accountEmail
    if provider == .codex {
      // Reuse the same account-scoped credential snapshot as the quota request.
      var creditsRequest = request
      creditsRequest.url = URL(string: "https://chatgpt.com/backend-api/wham/rate-limit-reset-credits")
      creditsRequest.timeoutInterval = 5
      creditsRequest.cachePolicy = .reloadIgnoringLocalCacheData
      if let (creditData, response) = try? await session.data(for: creditsRequest),
        (response as? HTTPURLResponse)?.statusCode == 200
      {
        reading.resetCredits = UsageParser.codexResetCredits(creditData)
      }
      try Task.checkCancellation()
    }
    return reading
  }
  private static func credentials(_ provider: Provider) throws -> LocalCredentials {
    let environment = ProcessInfo.processInfo.environment
    let home = FileManager.default.homeDirectoryForCurrentUser
    if provider == .codex {
      let base =
        environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
        ?? home.appendingPathComponent(".codex")
      if let data = try? Data(contentsOf: base.appendingPathComponent("auth.json")),
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let tokens = root["tokens"] as? [String: Any],
        let token = tokens["access_token"] as? String, !token.isEmpty
      {
        return .init(
          accessToken: token, accountEmail: email(from: tokens["id_token"] as? String),
          accountID: tokens["account_id"] as? String)
      }
      throw UsageError.message("未找到 Codex OAuth 登录，请先运行 codex login。")
    }
    if let token = environment["CLAUDE_CODE_OAUTH_TOKEN"], !token.isEmpty {
      return .init(accessToken: token, accountEmail: email(from: token))
    }
    let base =
      environment["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
      ?? home.appendingPathComponent(".claude")
    if let data = try? Data(contentsOf: base.appendingPathComponent(".credentials.json")),
      let credentials = claudeCredentials(data)
    {
      return credentials
    }
    return try claudeKeychain(interactive: false)
  }

  static func verifyClaudeKeychain() async -> String {
    await Task.detached(priority: .userInitiated) {
      do {
        _ = try claudeKeychain(interactive: true)
        return "已验证，可读取 Claude 登录凭据"
      } catch {
        return (error as? UsageError)?.localizedDescription ?? "无法确认钥匙串权限"
      }
    }.value
  }

  private static func claudeKeychain(interactive: Bool) throws -> LocalCredentials {
    let context = LAContext()
    context.interactionNotAllowed = !interactive
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "Claude Code-credentials", kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne, kSecUseAuthenticationContext as String: context,
    ]
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    if interactive && status != errSecSuccess {
      switch status {
      case errSecUserCanceled: throw UsageError.message("已取消授权")
      case errSecItemNotFound: throw UsageError.message("未找到凭据，请先登录 Claude Code")
      case errSecAuthFailed, errSecInteractionNotAllowed: throw UsageError.message("未获授权，请解锁钥匙串后重试")
      default: throw UsageError.message("无法确认钥匙串权限")
      }
    }
    if status == errSecSuccess,
      let data = result as? Data, let credentials = claudeCredentials(data)
    {
      return credentials
    }
    throw UsageError.message("未找到可读取的 Claude 登录，请先在本机运行 claude 登录。")
  }
  private static func claudeCredentials(_ data: Data) -> LocalCredentials? {
    guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let oauth = root["claudeAiOauth"] as? [String: Any],
      let token = oauth["accessToken"] as? String, !token.isEmpty
    else { return nil }
    return .init(accessToken: token, accountEmail: email(from: oauth["idToken"] as? String))
  }
  private static func email(from identityToken: String?) -> String? {
    guard let identityToken else { return nil }
    let parts = identityToken.split(separator: ".")
    guard parts.count >= 2 else { return nil }
    var encoded = String(parts[1])
      .replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")
    encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
    guard let data = Data(base64Encoded: encoded),
      let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let value = claims["email"] as? String
    else { return nil }
    let email = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return email.contains("@") && !email.contains(" ") ? email : nil
  }
}

private struct LocalCredentials: Sendable {
  let accessToken: String
  let accountEmail: String?
  var accountID: String? = nil
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}
