import AppKit
import Charts
import IslandCore
import SwiftUI

enum AppResourceBundle {
  static let bundle: Bundle =
    Bundle.main.resourceURL.flatMap {
      Bundle(url: $0.appendingPathComponent("IsLandToken_IsLandToken.bundle"))
    } ?? Bundle.module
}

extension Provider {
  var color: Color {
    Color(hex: defaultColorHex)
  }
  var islandName: String { self == .antigravity ? "Anti" : name }
}
extension Preferences {
  func providerColor(_ provider: Provider) -> Color { Color(hex: colorHex(for: provider)) }
}
extension Color {
  init(hex: String) {
    let value = Preferences.normalizedHex(hex)
    let hexValue = UInt64(value.dropFirst(), radix: 16) ?? 0x28B6A8
    self.init(
      red: Double((hexValue >> 16) & 0xFF) / 255,
      green: Double((hexValue >> 8) & 0xFF) / 255,
      blue: Double(hexValue & 0xFF) / 255)
  }
  var hexString: String {
    let color = NSColor(self).usingColorSpace(.sRGB) ?? .systemTeal
    return String(
      format: "#%02X%02X%02X", Int((color.redComponent * 255).rounded()),
      Int((color.greenComponent * 255).rounded()), Int((color.blueComponent * 255).rounded()))
  }
}
extension Accent {
  func color(for provider: Provider, preferences: Preferences? = nil) -> Color {
    switch self {
    case .provider: preferences?.providerColor(provider) ?? provider.color
    case .mint: .mint
    case .blue: .cyan
    case .purple: .purple
    case .orange: .orange
    case .white: .white
    }
  }
}

/// Compact vector mark shared by every UI entry point that represents the
/// Island. Its flared top shoulders and rounded lower body mirror the live
/// Island surface instead of using the generic SF Symbols capsule.
struct IslandIcon: View {
  static let image: NSImage = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
    .flatMap { NSImage(contentsOf: $0) } ?? NSApp.applicationIconImage
  static let menuBarImage: NSImage = {
    let size = NSSize(width: 22, height: 16)
    let image = NSImage(size: size, flipped: false) { rect in
      // Outer Island capsule silhouette (template monochrome, matching macOS menu bar icons).
      let pillRect = NSRect(x: 1, y: 2.5, width: 20, height: 11)
      let pill = NSBezierPath(roundedRect: pillRect, xRadius: 5.5, yRadius: 5.5)
      NSColor.labelColor.setFill()
      pill.fill()

      // Cut out left quota ring + right audio bars using clear blend mode so the
      // menu bar template mask renders crisp negative-space details.
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current?.compositingOperation = .clear
      NSColor.black.setStroke()
      NSColor.black.setFill()

      let ring = NSBezierPath(ovalIn: NSRect(x: 4.5, y: 5.0, width: 6.0, height: 6.0))
      ring.lineWidth = 1.65
      ring.stroke()

      let barHeights: [CGFloat] = [3.6, 6.2, 4.4]
      for (index, barHeight) in barHeights.enumerated() {
        let x = 13.0 + CGFloat(index) * 2.2
        let y = rect.midY - barHeight / 2
        let bar = NSBezierPath(
          roundedRect: NSRect(x: x, y: y, width: 1.35, height: barHeight),
          xRadius: 0.675, yRadius: 0.675)
        bar.fill()
      }
      NSGraphicsContext.restoreGraphicsState()
      return true
    }
    image.isTemplate = true
    return image
  }()

  let size: CGFloat

  var body: some View {
    Image(nsImage: Self.image)
      .renderingMode(.original)
      .resizable()
      .scaledToFit()
      .frame(width: size, height: size)
      .accessibilityHidden(true)
  }
}

struct ProviderIcon: View {
  let provider: Provider
  var size: CGFloat = 22
  var color: Color? = nil
  private static var images: [String: NSImage] = [:]

  private static func image(for provider: Provider) -> NSImage? {
    let resource = providerIconResource(provider)
    if let image = images[resource] { return image }
    guard Provider.catalog.contains(provider),
      let url = AppResourceBundle.bundle.url(forResource: resource, withExtension: "svg"),
      let image = NSImage(contentsOf: url)
    else { return nil }
    image.isTemplate = true
    images[resource] = image
    return image
  }

  private static func providerIconResource(_ provider: Provider) -> String {
    // Four catalog entries share another provider's template in CodexBar.
    switch provider {
    case .openai, .azureOpenAI: Provider.codex.rawValue
    case .alibabaTokenPlan: Provider.alibabaCodingPlan.rawValue
    case .moonshot: Provider.kimi.rawValue
    default: provider.rawValue
    }
  }

  var body: some View {
    Group {
      if let image = Self.image(for: provider) {
        Image(nsImage: image).resizable().scaledToFit()
      } else {
        Image(systemName: "sparkle").resizable().scaledToFit()
      }
    }
    .foregroundStyle(color ?? provider.color)
    .frame(width: size, height: size)
    .accessibilityLabel(provider.name)
  }
}

struct QuotaGauge: View {
  var value: Double?
  var style: ChartStyle
  var color: Color
  var samples: [Sample] = []
  var remaining = true
  var compact = false
  var alertColor: Color? = nil
  var body: some View {
    Group {
      switch style {
      case .ring:
        let lineWidth: CGFloat = compact ? 3 : 6
        let size: CGFloat = compact ? IslandHeadlineMetrics.height : 78
        ZStack {
          Circle().strokeBorder(color.opacity(0.38), lineWidth: lineWidth)
          Circle().inset(by: lineWidth / 2).trim(from: 0, to: (value ?? 0) / 100).stroke(
            color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
          ).rotationEffect(.degrees(-90))
          if !compact {
            Text(label).font(.system(size: 23, weight: .semibold, design: .rounded))
              .monospacedDigit()
          } else if let alertColor {
            Circle().fill(alertColor).frame(width: 4, height: 4)
          }
        }.frame(width: size, height: size)
      case .number:
        Text(label).font(.system(size: compact ? 13 : 39, weight: .medium, design: .rounded))
          .monospacedDigit().foregroundStyle(color)
      case .bar:
        VStack(alignment: .leading, spacing: 10) {
          if !compact {
            Text(label).font(.system(size: 32, weight: .medium, design: .rounded)).monospacedDigit()
          }
          GeometryReader { geometry in
            let width = geometry.size.width
            let filledWidth = width * (value ?? 0) / 100
            ZStack(alignment: .leading) {
              Capsule().fill(color.opacity(0.38))
              Capsule().fill(color).frame(width: filledWidth)
              if let alertColor {
                barAlertDot(color: alertColor)
                  .position(
                    x: min(max(filledWidth, 1.5), width - 1.5),
                    y: geometry.size.height / 2)
              }
            }
          }.frame(height: compact ? 5 : 7)
        }.frame(width: compact ? IslandHeadlineMetrics.barWidth : 110)
      case .segments:
        let filledSegments = (value ?? 0) / 10
        VStack(alignment: .leading, spacing: 10) {
          if !compact {
            Text(label).font(.system(size: 32, weight: .medium, design: .rounded)).monospacedDigit()
          }
          HStack(spacing: compact ? 2 : 4) {
            ForEach(0..<10) { index in
              let isFilled = Double(index) < filledSegments
              let isLastFilled = isFilled && Double(index + 1) >= filledSegments
              let segmentColor = color.opacity(isFilled ? 1 : 0.38)
              RoundedRectangle(cornerRadius: 2).fill(
                isLastFilled ? alertColor ?? segmentColor : segmentColor)
            }
          }.frame(width: compact ? IslandHeadlineMetrics.segmentsWidth : 110, height: compact ? 12 : 19)
        }
      case .sparkline:
        let width: CGFloat = compact ? IslandHeadlineMetrics.trendWidth : 110
        VStack(alignment: .leading, spacing: 6) {
          if !compact {
            Text(label).font(.system(size: 30, weight: .medium, design: .rounded)).monospacedDigit()
          }
          if samples.count > 1 {
            let timeLabel = T("时间")
            let quotaLabel = T("额度")
            Chart(samples) { sample in
              let value = remaining ? 100 - sample.used : sample.used
              AreaMark(
                x: .value(timeLabel, sample.date),
                y: .value(quotaLabel, value)
              ).foregroundStyle(color.opacity(0.30))
              LineMark(
                x: .value(timeLabel, sample.date),
                y: .value(quotaLabel, value)
              ).foregroundStyle(color).interpolationMethod(.linear)
            }.chartPlotStyle { $0.background(color.opacity(0.14)) }.chartYScale(domain: 0...100)
              .chartXAxis(.hidden).chartYAxis(.hidden).frame(width: width, height: compact ? 16 : 28)
          } else {
            Rectangle().fill(color.opacity(0.2)).frame(width: width, height: 1)
            if !compact { Text(T("等待更多采样")).font(.caption2).foregroundStyle(.secondary) }
          }
        }
      }
    }.accessibilityLabel(value == nil ? T("额度未知") : T("%@ %@", T(remaining ? "剩余" : "已用"), label))
  }
  private func barAlertDot(color: Color) -> some View {
    Circle()
      .fill(color)
      .overlay { Circle().strokeBorder(.black, lineWidth: 0.5) }
      .frame(width: 3, height: 3)
  }

  private var label: String { value.map { String(format: "%.0f%%", $0) } ?? "—" }
}

struct StatusDot: View {
  var good: Bool
  var body: some View { Circle().fill(good ? Color.mint : Color.orange).frame(width: 5, height: 5) }
}

struct ResetLabel: View {
  var window: QuotaWindow?
  var fontSize: CGFloat = 10
  var absolute = false
  var body: some View {
    TimelineView(.periodic(from: .now, by: 60)) { timeline in
      Text(text(now: timeline.date)).font(.system(size: fontSize)).foregroundStyle(.secondary)
        .lineLimit(1)
    }
  }
  func text(now: Date) -> String {
    guard let reset = window?.resetsAt else { return T(window?.resetDescription ?? "未提供重置时间") }
    if absolute { return UserFacingText.resetTime(reset) }
    let seconds = reset.timeIntervalSince(now)
    if seconds <= 0 { return T("等待刷新重置状态") }
    let hours = Int(seconds / 3600)
    let minutes = max(1, Int(seconds / 60) % 60)
    return hours >= 24
      ? T("%d 天 %d 小时后重置", hours / 24, hours % 24)
      : hours > 0 ? T("%d 小时 %d 分后重置", hours, minutes) : T("%d 分钟后重置", minutes)
  }
}

struct Surface<Content: View>: View {
  @ViewBuilder var content: Content
  var body: some View {
    content.padding(20).frame(maxWidth: .infinity, alignment: .leading)
      .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      // `primary` adapts to both light and dark settings. The previous white
      // glass edge disappeared against a light translucent window background.
      .overlay(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .stroke(.primary.opacity(0.24), lineWidth: 1))
      .shadow(color: .primary.opacity(0.06), radius: 1, y: 1)
  }
}
