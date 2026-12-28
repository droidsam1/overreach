import SwiftUI

/// What the after-workout questions show, as display values. Every answer is optional.
public struct SessionFeedbackContent {
    public let title: String
    public let question: String
    public let scaleHint: String
    public let choices: [Int]
    public let selected: Int?
    /// A stored effort that is not one of `choices`, such as 7.5.
    public let savedText: String?
    public let notesTitle: String
    public let saveNotesTitle: String
    public let canSaveNotes: Bool
    public let checkInTitle: String
    public let errorMessage: String?
    public let isReady: Bool

    public init(
        title: String, question: String, scaleHint: String, choices: [Int], selected: Int?, savedText: String?,
        notesTitle: String, saveNotesTitle: String, canSaveNotes: Bool, checkInTitle: String,
        errorMessage: String?, isReady: Bool
    ) {
        self.title = title
        self.question = question
        self.scaleHint = scaleHint
        self.choices = choices
        self.selected = selected
        self.savedText = savedText
        self.notesTitle = notesTitle
        self.saveNotesTitle = saveNotesTitle
        self.canSaveNotes = canSaveNotes
        self.checkInTitle = checkInTitle
        self.errorMessage = errorMessage
        self.isReady = isReady
    }
}

extension EnvironmentValues {
    /// Today's check-in, composed by the App so a report can open it without importing another feature.
    @Entry public var dailyCheckInSheet: (@MainActor @Sendable () -> AnyView)? = Optional.none
}

/// Session effort on a 1–10 scale, session notes and a way to today's check-in. A `List` section.
public struct SessionFeedbackSection: View {
    private let content: SessionFeedbackContent
    @Binding private var notes: String
    private let select: (Int) -> Void
    private let saveNotes: () -> Void
    @Environment(\.dailyCheckInSheet) private var checkInSheet
    @State private var showsCheckIn = false

    public init(
        content: SessionFeedbackContent, notes: Binding<String>, select: @escaping (Int) -> Void,
        saveNotes: @escaping () -> Void
    ) {
        self.content = content
        _notes = notes
        self.select = select
        self.saveNotes = saveNotes
    }

    public var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(content.question).font(.subheadline.weight(.semibold))
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 44), spacing: Spacing.small)], spacing: Spacing.small
                ) {
                    ForEach(content.choices, id: \.self) { value in choice(value) }
                }
                Text(content.scaleHint).font(.footnote).foregroundStyle(.secondary)
                if let saved = content.savedText {
                    Text(saved).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .disabled(!content.isReady)
            TextField(content.notesTitle, text: $notes, axis: .vertical)
                .lineLimit(1...4)
                .disabled(!content.isReady)
            if content.canSaveNotes {
                Button(content.saveNotesTitle, action: saveNotes)
            }
            if checkInSheet != nil {
                // The sheet sits on the button: on the section it would attach to every row.
                Button(content.checkInTitle, systemImage: "face.smiling") { showsCheckIn = true }
                    .sheet(isPresented: $showsCheckIn) { checkInSheet?() }
            }
            if let error = content.errorMessage {
                InlineNotice(Text(error), tone: .critical)
            }
        } header: {
            Text(content.title)
        }
    }

    private func choice(_ value: Int) -> some View {
        let isSelected = content.selected == value
        return Button {
            select(value)
        } label: {
            Text(value.formatted())
                .font(.body.monospacedDigit().weight(isSelected ? .bold : .regular))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    isSelected ? Color.accentColor : Color.secondary.opacity(0.15),
                    in: .rect(cornerRadius: Radius.tile)
                )
        }
        // Without this style, a tap anywhere in a list row triggers every button in it.
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
