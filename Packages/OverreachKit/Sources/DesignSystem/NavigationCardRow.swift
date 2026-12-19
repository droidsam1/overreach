import SwiftUI

/// The one "go to another screen" row: icon tile, title, an optional one-line detail and a chevron. It is only a
/// label: wrap it in a `NavigationLink` or `Button`. The icon takes an activity colour when the destination is one
/// activity, neutral otherwise (never a status colour). Display values only.
public struct NavigationCardRow: View {
    private let title: LocalizedStringKey
    private let symbolName: String
    private let detail: String?
    private let color: Color

    public init(title: LocalizedStringKey, symbolName: String, detail: String? = nil, activity: ActivityKind? = nil) {
        self.title = title
        self.symbolName = symbolName
        self.detail = detail
        self.color = activity?.color ?? LinkTile.iconColor
    }

    public var body: some View {
        Card(radius: Radius.tile) {
            AdaptiveStack(verticalAlignment: .center, spacing: Spacing.medium) {
                IconTile(symbolName: symbolName, color: color)
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(title).font(.headline).foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail, !detail.isEmpty {
                        Text(detail).font(.subheadline).foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
        }
        .contentShape(.rect(cornerRadius: Radius.tile))
        .accessibilityElement(children: .combine)
    }
}

#Preview("Navigation rows") {
    VStack {
        NavigationCardRow(title: "Calendar", symbolName: Symbols.history)
        NavigationCardRow(title: "Recovery", symbolName: Symbols.recovery, detail: "HRV in your usual range")
        NavigationCardRow(title: "Strength", symbolName: Symbols.strength, detail: "3 sessions", activity: .strength)
    }
    .padding()
}
