// Adapted from steipete/CodexBar, MIT, revision 928166f899471bbdcb72210641cdec91324d0154.
import CoreGraphics
import IslandCore

enum UsageMenuCardLayout {
  static let horizontalPadding: CGFloat = 20
  /// Cards use a smaller internal inset; the containing row supplies the rest
  /// at the outer edges. Two cards therefore meet with a precise 15pt gutter.
  static let popupOuterHorizontalInset: CGFloat = 12.5
  /// Baseline slot width per provider column (the 580pt two-column popup / 2).
  /// The expanded popup grows by one slot per provider so every column stays
  /// visible instead of being hidden behind a horizontal scroll viewport.
  static let columnWidth: CGFloat = 290
  static let cardHorizontalPadding: CGFloat = 7.5
  static let popupBottomSafetyPadding: CGFloat = 14
  /// The interactive row is centered inside this fixed region. Keep the
  /// corner-clearance outside it so changing card content cannot move buttons.
  /// A compact 36pt native-control lane keeps the footer visually light while
  /// retaining room for the 13pt AppKit button labels and first-click target.
  static let actionAreaContentHeight: CGFloat = 36
  static let actionAreaReservedHeight: CGFloat = actionAreaContentHeight + popupBottomSafetyPadding
  static let headerOnlyVerticalPadding: CGFloat = 4
  static let headerContentSpacing: CGFloat = 4
  static let sectionTopPadding: CGFloat = 4
  static let usageSectionTopPadding: CGFloat = 6
  static let sectionBottomPadding: CGFloat = 4
  static let headerLineSpacing: CGFloat = 2
  static let headerColumnSpacing: CGFloat = 12

  static var postHeaderDividerContentSpacing: CGFloat {
    // Reproduces Overview's header-bottom + usage-top gap so full cards align.
    sectionBottomPadding + usageSectionTopPadding
  }

  /// One column per island provider; only a screen narrower than the cards
  /// may cap the width, in which case the popup scrolls instead of hiding columns.
  static func expandedPopupWidth(
    providerCount: Int, compactWidth: CGFloat, screenWidth: CGFloat, baseline: CGFloat
  ) -> CGFloat {
    let cardsWidth = columnWidth * CGFloat(max(1, providerCount))
    let availableWidth = max(0, screenWidth - 2 * CGFloat(IslandGeometry.screenEdgeInset))
    return min(availableWidth, max(compactWidth, baseline, cardsWidth))
  }
}
