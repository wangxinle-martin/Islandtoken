// Adapted from steipete/CodexBar, MIT, revision 928166f899471bbdcb72210641cdec91324d0154.
import SwiftUI

struct MetricRowHeader: View {
  let title: String
  let percentText: String
  let resetText: String?
  let isHighlighted: Bool

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 0) {
      Text(self.title)
        .font(.body)
        .fontWeight(.medium)
        .lineLimit(1)
        .truncationMode(.tail)
      Text(self.percentText)
        .font(.body)
        .fontWeight(.medium)
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.leading, 4)
        .layoutPriority(1)
      if let resetText, !resetText.isEmpty {
        Spacer(minLength: 6)
        Text(resetText)
          .font(.footnote)
          .foregroundStyle(MenuHighlightStyle.secondary(self.isHighlighted))
          .lineLimit(1)
          .fixedSize(horizontal: true, vertical: false)
          .layoutPriority(1)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
