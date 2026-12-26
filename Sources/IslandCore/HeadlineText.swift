import Foundation

extension SideConfiguration {
  public static let codexCreditsID = "codex-credits"
  public static let copilotCreditsID = "copilot-seat-credits"

  public func creditLabel(for id: String, reading: UsageReading?) -> String? {
    if provider == .copilot, id == Self.copilotCreditsID {
      return reading?.copilotCredits?.used ?? "—"
    }
    guard provider == .codex, id == Self.codexCreditsID else { return nil }
    guard let balance = reading?.credits, balance.isFinite else { return "—" }
    return balance.rounded().formatted(.number.precision(.fractionLength(0)))
  }

  public func headlineText(reading: UsageReading?, remaining: Bool, revealed: Bool) -> String {
    displayWindowIDs(reading: reading).map { id in
      if let label = creditLabel(for: id, reading: reading) { return label }
      let number =
        reading?.window(id)?.percent(remaining: remaining).map {
          String(format: "%.0f", $0)
        } ?? "—"
      return number + (revealed ? "%" : "")
    }.joined(separator: "|")
  }
}
