// CodexBar MIT, 928166f899471bbdcb72210641cdec91324d0154.
import IslandCore
import SwiftUI

struct CopilotCreditsRow: View {
  let credits: UsageReading.CopilotCredits

  var body: some View {
    LabeledContent(T("已用额度")) {
      VStack(alignment: .trailing, spacing: 3) {
        Text(credits.caption).monospacedDigit()
        if let reset = credits.reset {
          Text(reset).font(.caption).foregroundStyle(.secondary)
        }
      }
    }
  }
}

struct CodexCreditBalanceContent: View {
  let balance: Double
  let tint: Color

  private var scale: Double {
    let roundedScale = pow(10, ceil(log10(max(1_000, balance))))
    return roundedScale.isFinite ? roundedScale : balance
  }

  var body: some View {
    let scale = self.scale
    let formattedBalance = balance.formatted()
    let balanceLabel = T("余额：%@", formattedBalance)
    VStack(alignment: .leading, spacing: 5) {
      Text(T("额度")).font(.body.weight(.medium))
      ProgressView(value: max(0, balance), total: scale)
        .tint(tint)
        .accessibilityLabel(T("额度"))
        .accessibilityValue(balanceLabel)
      LabeledContent(
        T("%@ 剩余", formattedBalance),
        value: T("刻度 %@", scale.formatted(.number.notation(.compactName))))
        .font(.caption)
      Divider()
      LabeledContent(T("额外用量"), value: balanceLabel)
        .font(.body.weight(.medium))
    }
  }
}

struct CodexResetCreditPresentationItem: Equatable {
  let expiryText: String
  let compactExpiryText: String
}

struct CodexResetCreditsPresentation: Equatable {
  let text: String
  let items: [CodexResetCreditPresentationItem]

  init?(reading: UsageReading?, now: Date) {
    guard let reading, reading.provider == .codex, reading.error == nil else { return nil }
    let count: Int
    let expiries: [Date?]
    if let inventory = reading.resetCredits {
      expiries = inventory.map(\.expiresAt)
        .filter { $0.map { $0 > now } ?? true }
        .sorted { ($0 ?? .distantFuture) < ($1 ?? .distantFuture) }
      count = expiries.count
    } else if let summary = reading.resetCreditSummary,
      summary.nextExpiresAt.map({ $0 > now }) ?? true
    {
      count = summary.available
      expiries = summary.nextExpiresAt.map { [$0] } ?? []
    } else {
      return nil
    }
    text = T("%d 次可用", count)
    items = expiries.map {
      let expiry = $0.map(UserFacingText.resetCreditTime) ?? T("无到期时间")
      return .init(expiryText: expiry, compactExpiryText: expiry)
    }
  }

  var expirySummaryText: String {
    let visibleItems = self.items.prefix(4).map(\.compactExpiryText)
    let hiddenCount = self.items.count - visibleItems.count
    let suffix = hiddenCount > 0 ? ["+\(hiddenCount)"] : []
    return (visibleItems + suffix).joined(separator: " · ")
  }

  var helpText: String {
    self.items.enumerated().map { index, item in
      "\(index + 1). \(item.expiryText)"
    }.joined(separator: "\n")
  }

  var accessibilityLabel: String {
    [L("Limit Reset Credits"), self.text, self.helpText]
      .filter { !$0.isEmpty }
      .joined(separator: ", ")
  }

}

struct CodexResetCreditsContent: View {
  let presentation: CodexResetCreditsPresentation
  @Environment(\.menuItemHighlighted) private var isHighlighted

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(L("Limit Reset Credits"))
        .font(.body)
        .fontWeight(.medium)
        .lineLimit(1)
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(self.presentation.text)
          .font(.footnote.weight(.semibold))
          .foregroundStyle(MenuHighlightStyle.primary(self.isHighlighted))
          .lineLimit(1)
          .layoutPriority(1)
        Spacer(minLength: 8)
        if !presentation.items.isEmpty {
          HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "clock")
              .font(.caption2)
            Text(self.presentation.expirySummaryText)
              .font(.caption)
              .foregroundStyle(MenuHighlightStyle.secondary(self.isHighlighted))
              .lineLimit(1)
              .minimumScaleFactor(0.8)
          }
          .foregroundStyle(MenuHighlightStyle.secondary(self.isHighlighted))
          .accessibilityHidden(true)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .help(self.presentation.helpText)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(self.presentation.accessibilityLabel)
  }
}
