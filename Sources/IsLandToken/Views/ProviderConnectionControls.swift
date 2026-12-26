import IslandCore
import SwiftUI

struct ProviderConnectionControls: View {
  @ObservedObject var store: AppStore
  let provider: Provider
  @State private var capabilities: ProviderConnection.Capabilities?
  @State private var configuration = ProviderConnection.Configuration()
  @State private var loaded = false
  @State private var status: String?
  @State private var keyDraft = ""
  @State private var cookieDraft = ""
  @State private var operation: Task<Void, Never>?
  @State private var loginEvent: ProviderConnection.LoginEvent?

  private var cli: String? { UsageService.resolveCLI(custom: store.preferences.cliPath) }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      if let cli, let capabilities {
        connectionFields(cli, capabilities: capabilities)
          .disabled(operation != nil || store.demoMode)
        if let loginEvent, let url = loginEvent.verificationURI, let code = loginEvent.userCode {
          HStack {
            Text(code).font(.body.monospaced()).textSelection(.enabled)
            Link(T("打开 GitHub 授权页"), destination: url)
              .settingsPointingHand()
            Button(T("取消登录")) { operation?.cancel() }
              .settingsPointingHand()
          }
        } else if operation != nil {
          ProgressView().controlSize(.small)
          if provider == .copilot {
            Button(T("取消登录")) { operation?.cancel() }
          }
        }
      } else if !loaded {
        ProgressView().controlSize(.small)
      }
      if let status {
        Text(T(status)).font(.caption).foregroundStyle(.secondary)
      }
    }
    .task(id: cli) { await load() }
    .onDisappear { operation?.cancel() }
  }

  @ViewBuilder
  private func connectionFields(_ cli: String, capabilities: ProviderConnection.Capabilities) -> some View {
    let sources = ["auto", "oauth", "cli", "web", "api", "local"]
      .filter(capabilities.sourceModes.contains)
    if sources.count > 1 {
      choices(T("数据源"), options: sources, current: configuration.source ?? "auto") { source in
        perform(cli) { try await ProviderConnection.setSource(source, for: provider, cli: cli) }
      }
    }
    if capabilities.supportsConfigAPIKey {
      credentialRow(T("API Key"), value: $keyDraft, configured: configuration.hasAPIKey,
        kind: .apiKey, cli: cli)
    }
    if capabilities.supportsConfigCookieHeader {
      let mode = configuration.cookieSource ?? "auto"
      choices(T("Cookie 模式"), options: ["auto", "manual", "off"], current: mode) { choice in
        perform(cli) { try await ProviderConnection.setCookieMode(choice, for: provider) }
      }
      if mode == "manual" {
        credentialRow(T("手动 Cookie"), value: $cookieDraft, configured: configuration.hasCookie,
          kind: .cookie, cli: cli)
        if provider == .qoder {
          Text(T("Qoder 中国站请粘贴包含 qoder.com.cn 的单行 cURL 请求。"))
            .font(.caption).foregroundStyle(.secondary)
        }
      }
      if mode == "auto" {
        KeychainRetryButton(store: store, provider: provider, title: T("授权浏览器并刷新"))
      }
    }
    if provider == .copilot, capabilities.loginCommand != nil {
      Button(T("登录 GitHub")) {
        perform(cli, githubLogin: true) {
          status = "正在请求 GitHub 设备码…"
          try await ProviderConnection.loginCopilot(cli: cli) { event in
            await MainActor.run {
              guard !Task.isCancelled, loginEvent == nil, let url = event.verificationURI,
                let code = event.userCode, !code.isEmpty else { return }
              loginEvent = event
              let clipboard = NSPasteboard.general
              clipboard.prepareForNewContents(with: .currentHostOnly)
              status = clipboard.setString(code, forType: .string)
                ? "设备码已复制，请在 GitHub 授权页粘贴。"
                : "请在 GitHub 授权页输入上方设备码，完成后将自动刷新。"
              if url.host?.lowercased() == "github.com", url.path == "/login/device" {
                NSWorkspace.shared.open(url)
              }
            }
          }
          loginEvent = nil
          status = "GitHub 已授权。"
        }
      }
      .settingsPointingHand()
    }
    if sources.count <= 1, !capabilities.supportsConfigAPIKey, !capabilities.supportsConfigCookieHeader,
      capabilities.loginCommand == nil
    {
      Text(T("使用此提供商的本机登录或环境配置。")).foregroundStyle(.secondary)
    }
  }

  private func choices(
    _ title: String, options: [String], current: String, select: @escaping (String) -> Void
  ) -> some View {
    let selection = Binding(get: { current }, set: { if $0 != current { select($0) } })
    return SettingsOptionGroup(title: title) {
      ForEach(options, id: \.self) { option in
        TileChoice(selection: selection, value: option) {
          Text(optionTitle(option))
        }
      }
    }
  }

  private func optionTitle(_ option: String) -> String {
    switch option {
    case "auto": T("自动")
    case "manual": T("手动")
    case "off": T("关闭")
    case "web": T("网页")
    case "local": T("本机")
    default: option.uppercased()
    }
  }

  private func credentialRow(
    _ title: String, value: Binding<String>, configured: Bool,
    kind: ProviderConnection.Credential, cli: String
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(title)
        if configured { Text(T("已配置")).font(.caption).foregroundStyle(.secondary) }
      }
      HStack {
        SecureField(title, text: value)
          .textFieldStyle(.roundedBorder)
        Button(T("保存")) {
          let secret = value.wrappedValue
          perform(cli) {
            try await ProviderConnection.setCredential(kind, value: secret, for: provider, cli: cli)
            value.wrappedValue = ""
          }
        }
        .settingsPointingHand()
        .disabled(value.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if configured {
          Button(T("清除")) {
            perform(cli) { try await ProviderConnection.clearCredential(kind, for: provider, cli: cli) }
          }
          .settingsPointingHand()
        }
      }
    }
  }

  private func load() async {
    loaded = false
    capabilities = nil
    status = nil
    defer { if !Task.isCancelled { loaded = true } }
    guard let cli else {
      status = "未找到 CodexBar 采集程序。"
      return
    }
    do {
      capabilities = try await ProviderConnection.capabilities(for: provider, cli: cli)
      if capabilities != nil {
        configuration = try await ProviderConnection.configuration(for: provider, cli: cli)
      } else {
        status = "当前采集程序未提供此提供商的连接选项。"
      }
    } catch is CancellationError {
    } catch {
      capabilities = nil
      status = "无法读取连接设置。"
    }
  }

  private func perform(_ cli: String, githubLogin: Bool = false, action: @escaping @MainActor () async throws -> Void) {
    operation = Task {
      status = nil
      defer {
        loginEvent = nil
        operation = nil
      }
      do {
        try await action()
        if githubLogin {
          configuration = (try? await ProviderConnection.configuration(for: provider, cli: cli)) ?? configuration
          await store.refreshProvider(provider)
          return
        }
        configuration = try await ProviderConnection.configuration(for: provider, cli: cli)
        status = "连接设置已保存。"
        await store.refreshProvider(provider)
      } catch is CancellationError {
        status = nil
      } catch {
        status = "连接操作失败，请检查提供商设置后重试。"
      }
    }
  }
}
