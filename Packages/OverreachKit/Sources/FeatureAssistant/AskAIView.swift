import AssistantPresentation
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

// Views only: layout, styling and sharing. The data and texts come from `AssistantPresentation` (ADR-0014).

/// "Ask AI" (ADR-0017): shares the training context as raw data with ChatGPT, Claude or another chat app, and
/// brings the AI's routines and exercise settings back.
public struct AskAIView: View {
    @State var model: AskAIModel
    @State private var importer: PlanImportModel
    private let chat: TrainingChatModel
    @State private var showsChat = false
    @State private var didCopy = false
    @State private var didCopyFormat = false
    @State private var isPickingFile = false
    @State var showsPreview = false
    @State private var hasClipboardReply = false
    @State private var showsAssistantPicker = false
    @AppStorage(PlanImportModel.clipboardBannerPreferenceKey) private var clipboardBannerEnabled = false

    public init(model: AskAIModel, importer: PlanImportModel, chat: TrainingChatModel) {
        self.chat = chat
        _model = State(initialValue: model)
        _importer = State(initialValue: importer)
    }

    public var body: some View {
        Form {
            if let guidance = model.fuellingGuidance, guidance.needsClinician {
                Section {
                    Text(guidance.message)
                    ForEach(guidance.reasons, id: \.self) { Text($0) }
                    Text(guidance.evidence).font(.caption)
                    Text(guidance.disclaimer).font(.caption)
                }
            } else {
                if importer.preview != nil || importer.resultMessage != nil || hasClipboardReply {
                    answerSection
                }
                if let guidance = model.fuellingGuidance {
                    Section {
                        Text(guidance.message)
                        ForEach(guidance.reasons, id: \.self) { Text($0) }
                        Text(guidance.evidence).font(.caption)
                        Text(guidance.disclaimer).font(.caption)
                    }
                }
                Section {
                    Picker("Period", selection: Binding(
                        get: { model.period },
                        set: { period in
                            didCopy = false
                            Task { await model.setPeriod(period) }
                        }
                    )) {
                        ForEach(model.periodOptions) { option in
                            Text(option.name).tag(option.value)
                        }
                    }
                    if model.isPreparing {
                        ProgressView()
                    } else if let summary = model.summary {
                        Text(summary).foregroundStyle(.secondary)
                    }
                    Picker("First request", selection: Binding(
                        get: { model.request },
                        set: { request in
                            model.setRequest(request)
                            didCopy = false
                        }
                    )) {
                        Text("None").tag(StarterRequest?.none)
                        ForEach(model.requestOptions) { option in
                            Text(option.name).tag(StarterRequest?.some(option.value))
                        }
                    }
                    if let hint = model.requestHint {
                        Text(hint).font(.footnote).foregroundStyle(.secondary)
                    }
                    if model.request == .nextBlock {
                        TextField("Training availability", text: Binding(
                            get: { model.availability },
                            set: {
                                model.setAvailability($0)
                                didCopy = false
                            }
                        ))
                    }
                    DisclosureGroup("Health metrics") {
                        ForEach(model.metricOptions) { option in
                            Toggle(option.name, isOn: Binding(
                                get: { model.metricGroups.contains(option.value) },
                                set: {
                                    model.setMetric(option.value, included: $0)
                                    didCopy = false
                                }
                            ))
                        }
                    }
                    Toggle("Include body mass", isOn: Binding(
                        get: { model.includesBodyMass },
                        set: { model.setIncludesBodyMass($0); didCopy = false }
                    ))
                    Toggle("Include cycle tracking setting", isOn: Binding(
                        get: { model.includesCycle },
                        set: {
                            model.setIncludesCycle($0)
                            didCopy = false
                        }
                    ))
                } header: {
                    Text("Prepare your report")
                } footer: {
                    Text("It goes after the data. You can change it or write your own in the chat.")
                }
                if let message = model.errorMessage {
                    InlineNotice(Text(message), tone: .critical) { Task { await model.prepare() } }
                }
                if chat.isConfigured, model.chatContext != nil {
                    Section {
                        Button("Chat with your server (Beta)", systemImage: "bubble.left.and.bubble.right") {
                            importer.assistantModalPresented = true
                            showsChat = true
                        }
                    }
                }
                Section {
                    Text(model.message == nil ? "Review the report, then confirm it to enable copying and sharing." :
                        "Report confirmed. Changes to report options require a fresh confirmation.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Preview report", systemImage: "doc.text.magnifyingglass") {
                        importer.assistantModalPresented = true
                        showsPreview = true
                    }
                        .disabled(model.previewMessage == nil)
                    if model.recommendsFile {
                        if let url = model.fileURL {
                            fileShare(url).buttonStyle(PrimaryButtonStyle())
                        }
                        InlineNotice(
                            Text("This report is long. Sharing it as a file keeps the chat app responsive."),
                            tone: .neutral
                        )
                    }
                    if let message = model.message {
                        if model.recommendsFile {
                            textShare(message)
                        } else {
                            textShare(message).buttonStyle(PrimaryButtonStyle())
                        }
                        Button {
                            copy(message)
                        } label: {
                            if didCopy {
                                Label("Copied", systemImage: "checkmark")
                            } else {
                                Label("Copy report", systemImage: "doc.on.doc")
                            }
                        }
                    }
                    if !model.recommendsFile, let url = model.fileURL {
                        fileShare(url)
                    }
                } header: {
                    Text("Share with an assistant")
                } footer: {
                    Text(
                        """
                        Your data only leaves the phone when you share it, and only with the app you choose. It \
                        includes your notes.
                        """
                    )
                }
                if importer.preview == nil, importer.resultMessage == nil, !hasClipboardReply {
                    answerSection
                }
            }
        }
        .navigationTitle("Ask AI")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            #if canImport(UIKit)
            hasClipboardReply = UIPasteboard.general.hasStrings
            #endif
            await model.prepare()
            await chat.refreshConfiguration()
        }
        .onChange(of: isPickingFile) { if !isPickingFile { importer.assistantModalPresented = false } }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.json, .plainText, .text]) { result in
            Task {
                switch result {
                case let .success(url): await importer.readPlanFile(url, openedExternally: false)
                case .failure: await importer.fileCouldNotBeOpened()
                }
            }
        }
        .sheet(isPresented: $showsChat, onDismiss: importer.assistantDismissed) {
            TrainingChatView(chat: chat, report: model)
        }
        .sheet(isPresented: $showsPreview, onDismiss: importer.assistantDismissed) {
            reportPreview
        }
    }

    private func textShare(_ message: String) -> some View {
        ShareLink(item: message) {
            Label("Share with an AI app", systemImage: "square.and.arrow.up")
        }
    }

    private func fileShare(_ url: URL) -> some View {
        ShareLink(item: url, message: Text(model.fileMessage)) {
            Label("Share as a file", systemImage: "doc")
        }
    }

    private var answerSection: some View {
        Section {
            if hasClipboardReply && importer.preview == nil {
                HStack {
                    Text("Import copied reply")
                    Spacer()
                    PasteButton(payloadType: String.self) { [importer] texts in
                        Task { @MainActor in
                            await importer.read(pasted: texts)
                            hasClipboardReply = false
                        }
                    }
                    .disabled(importer.isReading)
                    .accessibilityLabel("Import copied reply")
                }
            }
            Button {
                copyToClipboard(importer.formatGuide)
                didCopyFormat = true
            } label: {
                if didCopyFormat {
                    Label("Copied", systemImage: "checkmark")
                } else {
                    Label("Copy the reply format", systemImage: "curlybraces")
                }
            }
            Button("Import reply file…", systemImage: "folder") {
                importer.assistantModalPresented = true
                isPickingFile = true
            }
                .disabled(importer.isReading)
            Toggle("Show reply ready banner when returning to Overreach", isOn: $clipboardBannerEnabled)
            if let message = importer.errorMessage {
                InlineNotice(Text(message), tone: .critical)
            }
            if let result = importer.resultMessage {
                InlineNotice(Text(result), tone: .positive)
            }
        } header: {
            Text(importer.preview == nil ? "Import the reply" : "Review the plan reply")
        } footer: {
            Text(
                """
                Copy the reply format into the chat when you want routines or exercise settings. Then import the \
                copied answer here: you see every change before it is saved. The optional banner checks when you return.
                """
            )
        }
    }

    private func copy(_ text: String) {
        copyToClipboard(text)
        didCopy = true
    }
}

/// What an AI answer would change, with the problems that block it and a correction to send back.
public struct PlanImportPreviewView: View {
    let model: PlanImportModel
    @State private var showsAssistantPicker = false
    @Environment(\.openURL) private var openURL
    @State private var didCopyCorrection = false
    @State private var isSaving = false
    @State private var note = ""
    @State private var didCopyRevision = false

    /// Offers to open a hosted chat app with the correction. Off for plans from the user's own server.
    private let offersAssistants: Bool

    public init(model: PlanImportModel, offersAssistants: Bool = true) {
        self.model = model
        self.offersAssistants = offersAssistants
    }

    public var body: some View {
        NavigationStack {
            List {
                if let preview = model.preview {
                    if !preview.issues.isEmpty || !preview.warnings.isEmpty {
                        Section {
                            ForEach(preview.issues.indices, id: \.self) { index in
                                InlineNotice(Text(preview.issues[index]), tone: .critical)
                            }
                            ForEach(preview.warnings.indices, id: \.self) { index in
                                InlineNotice(Text(preview.warnings[index]), tone: .caution)
                            }
                            if let correction = preview.correction {
                                Button {
                                    copyToClipboard(correction)
                                    didCopyCorrection = true
                                    showsAssistantPicker = offersAssistants
                                } label: {
                                    if didCopyCorrection && offersAssistants {
                                        Label(
                                            "Copy correction and return to the AI",
                                            systemImage: "arrowshape.turn.up.right"
                                        )
                                    } else {
                                        Label("Copy the correction for the AI", systemImage: "doc.on.doc")
                                    }
                                }
                            }
                        } header: {
                            if preview.canImport {
                                Text("Worth checking")
                            } else {
                                Text("Needs fixing")
                            }
                        } footer: {
                            if preview.canImport {
                                Text("You can import it as it is, or send the correction and bring the new answer.")
                            } else {
                                Text("Paste the correction into the chat and bring the new answer. Nothing was saved.")
                            }
                        }
                    }
                    if preview.modeText != nil || !preview.summary.isEmpty {
                        Section {
                            ForEach(preview.summary, id: \.self) { line in
                                Text(line)
                            }
                        } header: {
                            Text("What changes")
                        } footer: {
                            if let mode = preview.modeText {
                                Text(mode)
                            }
                        }
                    }
                    if let goal = preview.goal {
                        Section("Goal") {
                            ChangeRow(title: goal.title, detail: goal.detail, isUpdate: goal.isUpdate)
                        }
                    }
                    if !preview.routines.isEmpty {
                        Section("Routines") {
                            ForEach(preview.routines) { row in
                                ChangeRow(title: row.name, detail: row.detail, isUpdate: row.isUpdate)
                            }
                        }
                    }
                    if !preview.settings.isEmpty {
                        Section("Exercise settings") {
                            ForEach(preview.settings) { row in
                                ChangeRow(title: row.exercise, detail: row.detail, isUpdate: row.isUpdate)
                            }
                        }
                    }
                    if !preview.blocks.isEmpty {
                        Section {
                            ForEach(preview.blocks) { row in
                                ChangeRow(title: row.name, detail: row.detail, action: row.action)
                            }
                        } header: {
                            Text("Training blocks after importing")
                        } footer: {
                            Text("Train shows each block's next session.")
                        }
                    }
                    if !preview.runs.isEmpty {
                        Section {
                            ForEach(preview.runs) { row in
                                ChangeRow(title: row.day, detail: row.detail, action: row.action)
                            }
                        } header: {
                            Text("Planned runs after importing")
                        } footer: {
                            Text("Completed runs, and runs you moved or postponed, stay as they are.")
                        }
                    }
                    if let request = model.revisionPrompt(note: note) {
                        Section {
                            TextField("What should change?", text: $note, axis: .vertical)
                                .lineLimit(2...6)
                            Button {
                                copyToClipboard(request)
                                didCopyRevision = true
                            } label: {
                                if didCopyRevision {
                                    Label("Copied", systemImage: "checkmark")
                                } else {
                                    Label("Copy a request for the AI", systemImage: "doc.on.doc")
                                }
                            }
                        } header: {
                            Text("Not what you expected?")
                        } footer: {
                            Text("Asks the AI to send the whole plan again with your note. Nothing was saved.")
                        }
                    }
                }
            }
            .confirmationDialog("Copy correction and return to the AI", isPresented: $showsAssistantPicker) {
                Button("Open ChatGPT") { openAssistant(PlanImportModel.correctionAssistantURLs[0]) }
                Button("Open Claude") { openAssistant(PlanImportModel.correctionAssistantURLs[1]) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("The correction is copied. Choose the assistant app to return to.") }
            .alert("Could not save the plan", isPresented: Binding(
                get: { model.errorMessage != nil }, set: { if !$0 { model.dismissError() } }
            )) {
                Button("OK", role: .cancel) {}
            } message: { Text(model.errorMessage ?? "") }
            .interactiveDismissDisabled(isSaving)
            .navigationTitle("AI plan")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.cancel() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        isSaving = true
                        Task {
                            await model.confirm()
                            isSaving = false
                        }
                    }
                    .disabled(isSaving || !(model.preview?.canImport ?? false))
                }
            }
        }
    }

    private func openAssistant(_ value: String) {
        guard let url = URL(string: value) else { return }
        openURL(url)
    }
}

private struct ChangeRow: View {
    let title: String
    let detail: String
    let action: PlanImportModel.ChangeAction

    init(title: String, detail: String, isUpdate: Bool) {
        self.init(title: title, detail: detail, action: isUpdate ? .update : .add)
    }

    init(title: String, detail: String, action: PlanImportModel.ChangeAction) {
        self.title = title
        self.detail = detail
        self.action = action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.xSmall) {
                Text(title).bold()
                    .strikethrough(action == .remove)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Group {
                    switch action {
                    case .remove: Text("Removes")
                    case .update: Text("Updates")
                    case .add: Text("New")
                    case .keep: Text("Unchanged")
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(action == .keep ? .secondary : .primary)
            }
            Text(detail).font(.footnote).foregroundStyle(.secondary)
                .strikethrough(action == .remove)
        }
        .opacity(action == .keep ? 0.7 : 1)
        .accessibilityElement(children: .combine)
    }
}

private func copyToClipboard(_ text: String) {
    #if canImport(UIKit)
    UIPasteboard.general.string = text
    #endif
}
