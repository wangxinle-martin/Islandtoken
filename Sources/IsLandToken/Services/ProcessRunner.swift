import Darwin
import Foundation
import IslandCore

enum ProcessRunner {
  /// No shell interpolation; bounded runtime and disk output avoid pipe deadlocks.
  static func run(
    _ executable: String, arguments: [String], timeout: TimeInterval = 55,
    input: Data? = nil, requireSuccess: Bool = false,
    onOutput: (@Sendable (Data) async -> Void)? = nil
  ) async throws -> Data
  {
    let task = Task.detached(priority: .utility) {
      let fm = FileManager.default
      let directory = fm.temporaryDirectory.appendingPathComponent(
        "islandtoken-\(UUID().uuidString)")
      try fm.createDirectory(
        at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      defer { try? fm.removeItem(at: directory) }
      let file = directory.appendingPathComponent("output")
      fm.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
      let output = try FileHandle(forWritingTo: file)
      defer { try? output.close() }
      let process = Process()
      process.executableURL = URL(fileURLWithPath: executable)
      process.arguments = arguments
      process.standardOutput = output
      process.standardError = FileHandle.nullDevice
      var inputHandle: FileHandle?
      if let input {
        let inputFile = directory.appendingPathComponent("input")
        guard fm.createFile(atPath: inputFile.path, contents: input, attributes: [.posixPermissions: 0o600])
        else { throw POSIXError(.EIO) }
        inputHandle = try FileHandle(forReadingFrom: inputFile)
        // The descriptor remains available to the child; the secret has no named file.
        try fm.removeItem(at: inputFile)
      }
      defer { try? inputHandle?.close() }
      process.standardInput = inputHandle ?? FileHandle.nullDevice
      var environment = ProcessInfo.processInfo.environment
      environment["PATH"] =
        "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" + (environment["PATH"] ?? "")
      process.environment = environment
      try Task.checkCancellation()
      try process.run()
      let deadline = Date().addingTimeInterval(timeout)
      defer {
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
      }
      var observedSize = 0
      func outputSize() throws -> Int {
        // URL resource values may be cached while the CLI is still writing.
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        return (attributes[.size] as? NSNumber)?.intValue ?? 0
      }
      while process.isRunning {
        try Task.checkCancellation()
        let size = try outputSize()
        if Date() > deadline || size > 8_000_000 {
          process.terminate()
          do {
            try await Task.sleep(for: .milliseconds(150))
          } catch is CancellationError {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            process.waitUntilExit()
            throw CancellationError()
          }
          try Task.checkCancellation()
          if process.isRunning { kill(process.processIdentifier, SIGKILL) }
          process.waitUntilExit()
          try Task.checkCancellation()
          throw UsageError.message("采集超时或响应过大；请检查平台状态后重试。")
        }
        if let onOutput, size > observedSize {
          observedSize = size
          await onOutput(try Data(contentsOf: file))
        }
        try await Task.sleep(for: .milliseconds(80))
      }
      // A fast process can exit before the polling loop observes its final output size.
      try Task.checkCancellation()
      let finalSize = try outputSize()
      guard finalSize <= 8_000_000 else {
        throw UsageError.message("采集响应过大，请检查平台状态后重试。")
      }
      if requireSuccess, process.terminationStatus != 0 {
        throw UsageError.message("连接操作失败，请检查提供商设置后重试。")
      }
      let data = try Data(contentsOf: file)
      guard !data.isEmpty else { throw UsageError.message("采集程序未返回数据，请检查本机配置。") }
      return data
    }
    return try await withTaskCancellationHandler {
      try await task.value
    } onCancel: {
      task.cancel()
    }
  }
}
