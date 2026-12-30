import Darwin
import Foundation
import IslandCore

enum ProviderConnection {
  struct Capabilities: Decodable, Sendable {
    let sourceModes: [String]
    let supportsConfigAPIKey: Bool
    let supportsConfigCookieHeader: Bool
    let loginCommand: String?
  }

  struct Configuration: Decodable, Sendable {
    var source: String? = nil
    var cookieSource: String? = nil
    var apiKey: String? = nil
    var cookieHeader: String? = nil

    var hasAPIKey: Bool { apiKey?.isEmpty == false }
    var hasCookie: Bool { cookieHeader?.isEmpty == false }
  }

  private struct Entry: Decodable {
    let provider: String
    let authentication: Capabilities?
  }

  private struct ConfigDocument: Decodable {
    struct Entry: Decodable {
      let id: String
      let configuration: Configuration

      init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        configuration = try Configuration(from: decoder)
      }

      private enum CodingKeys: String, CodingKey { case id }
    }

    let providers: [Entry]?
  }

  struct LoginEvent: Decodable, Equatable, Sendable {
    let status: String
    let userCode: String?
    let verificationURI: URL?

    static func decode(_ data: Data) -> [Self] {
      data.split(separator: 0x0A).compactMap { try? JSONDecoder().decode(Self.self, from: Data($0)) }
    }
  }

  enum Credential: String {
    case apiKey = "api-key"
    case cookie
  }

  static func browserProviders(cli: String) async throws -> Set<String> {
    let data = try await ProcessRunner.run(cli, arguments: ["config", "providers", "--json"], timeout: 10)
    return Set(try JSONDecoder().decode([Entry].self, from: data).compactMap {
      $0.authentication?.supportsConfigCookieHeader == true ? $0.provider : nil
    })
  }

  static func cookieMode(for provider: Provider) throws -> String {
    guard let data = try readConfig(configURL()) else { return "auto" }
    return try configuration(for: provider, data: data).cookieSource ?? "auto"
  }

  static func capabilities(for provider: Provider, cli: String) async throws -> Capabilities? {
    let data = try await ProcessRunner.run(cli, arguments: ["config", "providers", "--json"], timeout: 10)
    return try JSONDecoder().decode([Entry].self, from: data)
      .first { $0.provider == provider.rawValue }?.authentication
  }

  static func configuration(for provider: Provider, cli: String) async throws -> Configuration {
    let data = try await ProcessRunner.run(cli, arguments: ["config", "dump", "--json"], timeout: 10)
    return try configuration(for: provider, data: data)
  }

  private static func configuration(for provider: Provider, data: Data) throws -> Configuration {
    try JSONDecoder().decode(ConfigDocument.self, from: data).providers?
      .first { $0.id == provider.rawValue }?.configuration ?? Configuration()
  }

  static func setSource(_ source: String, for provider: Provider, cli: String) async throws {
    try await update(["set-source", "--source", source], provider: provider, cli: cli)
  }

  static func setCredential(
    _ credential: Credential, value: String, for provider: Provider, cli: String
  ) async throws {
    let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else { return }
    try await update(
      ["set-\(credential.rawValue)", "--stdin", "--no-enable"],
      provider: provider, cli: cli, input: Data(value.utf8))
  }

  static func clearCredential(_ credential: Credential, for provider: Provider, cli: String) async throws {
    try await update(["clear-credential", "--\(credential.rawValue)"], provider: provider, cli: cli)
  }

  private static func update(
    _ command: [String], provider: Provider, cli: String, input: Data? = nil
  ) async throws {
    _ = try await ProcessRunner.run(
      cli, arguments: ["config"] + command + ["--provider", provider.rawValue, "--json"],
      timeout: 10, input: input, requireSuccess: true)
  }

  static func loginCopilot(cli: String, onCode: @escaping @Sendable (LoginEvent) async -> Void) async throws {
    let data = try await ProcessRunner.run(
      cli, arguments: ["config", "login", "--provider", "copilot", "--json"],
      timeout: 920, requireSuccess: true
    ) { output in
      if let event = LoginEvent.decode(output).first(where: { $0.status == "authorization_pending" }),
        event.verificationURI?.scheme == "https"
      {
        await onCode(event)
      }
    }
    guard LoginEvent.decode(data).last?.status == "authorized" else {
      throw UsageError.message("连接操作失败，请检查提供商设置后重试。")
    }
  }

  static func setCookieMode(_ mode: String, for provider: Provider, url: URL = configURL()) async throws {
    // CodexBar's CLI only sets Manual with a header. Share its config writer's
    // persistent lock and preserve unrelated entries when switching the mode.
    try await Task.detached(priority: .utility) {
      let directory = url.deletingLastPathComponent()
      let files = FileManager.default
      try files.createDirectory(at: directory, withIntermediateDirectories: true)
      let lock = open(url.appendingPathExtension("lock").path,
        O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK, 0o600)
      guard lock >= 0 else { throw POSIXError(.EIO) }
      defer { close(lock) }
      var attributes = stat()
      guard fstat(lock, &attributes) == 0, attributes.st_uid == geteuid(),
        attributes.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
        flock(lock, LOCK_EX | LOCK_NB) == 0
      else { throw POSIXError(.EAGAIN) }

      var document: [String: Any] = ["version": 1]
      if let existing = try readConfig(url) {
        guard let object = try JSONSerialization.jsonObject(with: existing) as? [String: Any] else {
          throw CocoaError(.fileReadCorruptFile)
        }
        document = object
      }
      var entries = [[String: Any]]()
      if let existing = document["providers"] {
        guard let array = existing as? [[String: Any]] else { throw CocoaError(.fileReadCorruptFile) }
        entries = array
      }
      let index = entries.firstIndex { $0["id"] as? String == provider.rawValue } ?? entries.count
      var entry = index < entries.count ? entries[index] : ["id": provider.rawValue]
      entry["cookieSource"] = mode
      if index < entries.count { entries[index] = entry } else { entries.append(entry) }
      document["providers"] = entries

      let data = try JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys])
      let staged = directory.appendingPathComponent(".islandtoken-\(UUID().uuidString)")
      guard files.createFile(atPath: staged.path, contents: data,
        attributes: [.posixPermissions: 0o600]) else { throw POSIXError(.EIO) }
      defer { try? files.removeItem(at: staged) }
      let handle = try FileHandle(forWritingTo: staged)
      defer { try? handle.close() }
      try handle.synchronize()
      guard rename(staged.path, url.path) == 0 else { throw POSIXError(.EIO) }
    }.value
  }

  private static func readConfig(_ url: URL) throws -> Data? {
    do {
      let data = try Data(contentsOf: url)
      return data.allSatisfy { [9, 10, 13, 32].contains($0) } ? nil : data
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
      return nil
    }
  }

  static func configURL(
    home: URL = FileManager.default.homeDirectoryForCurrentUser,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) -> URL {
    if let override = environment["CODEXBAR_CONFIG"]?.trimmingCharacters(in: .whitespacesAndNewlines),
      !override.isEmpty
    {
      return URL(fileURLWithPath: (override as NSString).expandingTildeInPath)
    }
    if let xdg = environment["XDG_CONFIG_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines) {
      let expanded = (xdg as NSString).expandingTildeInPath
      if (expanded as NSString).isAbsolutePath {
        return URL(fileURLWithPath: expanded).appendingPathComponent("codexbar/config.json")
      }
    }
    let current = home.appendingPathComponent(".config/codexbar/config.json")
    let legacy = home.appendingPathComponent(".codexbar/config.json")
    if !FileManager.default.fileExists(atPath: current.path),
      FileManager.default.fileExists(atPath: legacy.path)
    {
      return legacy
    }
    return current
  }
}

enum ConnectivityTarget: Sendable {
  case baidu, google

  private static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    config.urlCache = nil
    config.timeoutIntervalForResource = 5
    return URLSession(configuration: config)
  }()

  func reachable() async -> Bool {
    let host = self == .baidu ? "www.baidu.com" : "www.google.com"
    var request = URLRequest(url: URL(string: "https://\(host)/")!)
    request.httpMethod = "HEAD"
    // Even an HTTP error confirms connectivity if the target itself responded.
    guard let (_, response) = try? await Self.session.data(for: request),
      let http = response as? HTTPURLResponse
    else { return false }
    return http.url?.host == host && http.url?.scheme == "https"
  }
}
