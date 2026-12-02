import SwiftUI

/// A 0…10 style scale answered with one tap per value, with a word at each end. The buttons are at least 44 pt
/// and wrap onto more rows as the width or the text size grows. Display values only: the caller owns the meaning.
public struct NumberScale: View {
    private let values: [Int]
    private let selected: Int?
    private let lowLabel: String
    private let highLabel: String
    private let tone: StatusTone
    private let onSelect: (Int) -> Void

    public init(
        values: [Int], selected: Int?, lowLabel: String, highLabel: String, tone: StatusTone = .neutral,
        onSelect: @escaping (Int) -> Void
    ) {
        self.values = values
        self.selected = selected
        self.lowLabel = lowLabel
        self.highLabel = highLabel
        self.tone = tone
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(spacing: Spacing.small) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: Spacing.small)], spacing: Spacing.small) {
                ForEach(values, id: \.self) { value in
                    button(value)
                }
            }
            HStack {
                Text(lowLabel)
                Spacer()
                Text(highLabel)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
        .haptic(.selected, trigger: selected) { _, new in new != nil }
        .accessibilityElement(children: .contain)
    }

    private func button(_ value: Int) -> some View {
        let isSelected = value == selected
        return Button {
            onSelect(value)
        } label: {
            Text(value, format: .number)
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    isSelected ? tone.surface : Color.secondary.opacity(0.12), in: .rect(cornerRadius: Radius.tile)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.tile)
                        .strokeBorder(isSelected ? tone.accent : .clear, lineWidth: 2)
                }
                .contentShape(.rect(cornerRadius: Radius.tile))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(value, format: .number))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("Number scale") {
    NumberScale(values: Array(0...10), selected: 3, lowLabel: "None", highLabel: "Worst") { _ in }
        .padding()
}

#Preview("Accessibility size") {
    NumberScale(values: Array(0...10), selected: nil, lowLabel: "None", highLabel: "Worst") { _ in }
        .padding().environment(\.dynamicTypeSize, .accessibility3)
}
