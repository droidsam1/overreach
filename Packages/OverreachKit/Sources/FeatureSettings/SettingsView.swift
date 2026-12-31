import DesignSystem
import Domain
import PresentationKit
import SettingsPresentation
import SwiftUI
import UniformTypeIdentifiers

/// Settings: Garmin connection, backup and import from Strong. Later: Health, readiness
/// thresholds, report template, and in phase 4 the AI provider, model and API key.
///
/// `Library` holds rows the App injects for other features (e.g. the exercise list), since a feature never
/// imports another feature.
public struct SettingsView<Library: View>: View {
    /// One file importer serves every picker (several `.fileImporter` modifiers on one view conflict).
    private enum FilePick {
        case strongCSV, backupFolder, backupFile

        var contentTypes: [UTType] {
            switch self {
            case .strongCSV: [.commaSeparatedText, .plainText, .text]
            case .backupFolder: [.folder]
            case .backupFile: [.json]
            }
        }
    }

    @Binding private var showsStrongImport: Bool
    @State private var importModel: ImportModel
    @State private var backupModel: BackupModel
    @State private var trainingModel: TrainingSettingsModel
    @State private var garminModel: GarminSetupModel
    @State private var diagnosticsModel: DiagnosticsModel
    @State private var isConfirmingDisconnect = false
    @State private var isPickingFile = false
    @State private var filePick: FilePick = .strongCSV
    @State private var exportURL: URL?
    private let library: Library
    @Environment(\.checkInReminder) private var checkInReminder

    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system

    public init(
        importModel: ImportModel, backupModel: BackupModel, garminModel: GarminSetupModel,
        trainingModel: TrainingSettingsModel, diagnosticsModel: DiagnosticsModel,
        showsStrongImport: Binding<Bool> = .constant(false),
        @ViewBuilder library: () -> Library
    ) {
        _showsStrongImport = showsStrongImport
        _importModel = State(initialValue: importModel)
        _backupModel = State(initialValue: backupModel)
        _trainingModel = State(initialValue: trainingModel)
        _garminModel = State(initialValue: garminModel)
        _diagnosticsModel = State(initialValue: diagnosticsModel)
        self.library = library()
    }

    public var body: some View {
        Form {
            Section("Library") { library }
            trainingSection
            suggestionsSection
            if let checkInReminder { CheckInReminderSection(model: checkInReminder) }
            garminSection
            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppAppearance.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
            } header: {
                Text("Appearance").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
            }
            backupSection
            Section {
                NavigationLink {
                    DiagnosticsView(model: diagnosticsModel)
                } label: {
                    Label("Diagnostics", systemImage: "stethoscope")
                }
            }
            Section {
                NavigationLink {
                    strongImport
                } label: {
                    Label("Import from Strong", systemImage: "square.and.arrow.down")
                }
            }
        }
        .navigationTitle("Settings")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationDestination(isPresented: $showsStrongImport) {
            strongImport
        }
        .navigationDestination(isPresented: $diagnosticsModel.isPresented) {
            DiagnosticsView(model: diagnosticsModel, routed: true)
        }
        .confirmationDialog(
            "Restore this backup?",
            isPresented: $backupModel.isConfirmingRestore,
            titleVisibility: .visible
        ) {
            Button("Restore", role: .destructive) {
                Task {
                    await backupModel.confirmRestore()
                    await trainingModel.load()
                }
            }
            Button("Cancel", role: .cancel) { backupModel.cancelRestore() }
        } message: {
            if let message = backupModel.pendingRestoreMessage {
                Text(message)
            }
        }
        .task { await backupModel.load() }
        .task { await garminModel.load() }
        .task { await trainingModel.load() }
        .confirmationDialog(
            "Disconnect Garmin?", isPresented: $isConfirmingDisconnect, titleVisibility: .visible
        ) {
            Button("Disconnect", role: .destructive) { Task { await garminModel.disconnect() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The key is removed from this iPhone and your iCloud Keychain. What was imported stays.")
        }
        // Asked from the first-run setup ("Restore from a backup"); runs when Settings first appears too.
        .task(id: backupModel.isRequestingFolderChoice) {
            guard backupModel.isRequestingFolderChoice else { return }
            backupModel.isRequestingFolderChoice = false
            pick(.backupFolder)
        }
        .fileImporter(
            isPresented: $isPickingFile,
            allowedContentTypes: filePick.contentTypes,
            allowsMultipleSelection: false,
            onCompletion: { result in
                switch result {
                case let .success(urls):
                    if let url = urls.first { handlePicked(.success(url)) }
                    else { reportPickFailure() }
                case let .failure(error):
                    handlePicked(.failure(error))
                }
            },
            onCancellation: { handlePickerCancellation() }
        )
    }

    private var suggestionsSection: some View {
        Section {
            Toggle(trainingModel.autoAdjustTitle, isOn: Binding(
                get: { trainingModel.autoAdjustsNextSet },
                set: { enabled in Task { await trainingModel.setAutoAdjustsNextSet(enabled) } }
            ))
            Toggle(trainingModel.recordingTitle, isOn: Binding(
                get: { trainingModel.recordsRecommendations },
                set: { enabled in Task { await trainingModel.setRecordsRecommendations(enabled) } }
            ))
        } header: {
            Text(trainingModel.suggestionsTitle)
        } footer: {
            Text(trainingModel.suggestionsDetail)
        }
        .disabled(!trainingModel.canEditSettings)
    }

    private var trainingSection: some View {
        Section {
            Picker("Weight unit", selection: Binding(
                get: { trainingModel.weightUnit },
                set: { unit in Task { await trainingModel.setWeightUnit(unit) } }
            )) {
                Text("kg").tag(WeightUnit.kilograms)
                Text("lb").tag(WeightUnit.pounds)
            }
            .disabled(!trainingModel.canEditSettings)
            Toggle(trainingModel.breaksTitle, isOn: Binding(
                get: { trainingModel.countsBreaksAutomatically },
                set: { enabled in Task { await trainingModel.setCountsBreaksAutomatically(enabled) } }
            ))
            .disabled(!trainingModel.canEditSettings)
            if let error = trainingModel.errorMessage {
                InlineNotice(Text(error), tone: .critical)
            }
        } header: {
            Text(trainingModel.sectionTitle).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
        } footer: {
            Text(trainingModel.breaksDetail)
                .font(.body).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var strongImport: some View {
        Form {
            Section {
                Picker("Weights in the file", selection: $importModel.weightUnit) {
                    Text("kg").tag(WeightUnit.kilograms)
                    Text("lb").tag(WeightUnit.pounds)
                }
                .onChange(of: importModel.weightUnit) {
                    Task { await importModel.refreshPreview() }
                }
                .disabled(importModel.state == .importing)
                Button("Choose Strong CSV…", systemImage: "square.and.arrow.down") { pick(.strongCSV) }
                    .disabled(importModel.state == .importing)
                importStatus
                if let id = importModel.diagnosticAttemptID { diagnosticLink(id) }
            } footer: {
                Text("In Strong: Settings → Export data. Re-importing the same file does not create duplicates.")
            }
        }
        .navigationTitle("Import from Strong")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await importModel.loadDefaultWeightUnit() }
    }

    private func pick(_ kind: FilePick) {
        filePick = kind
        isPickingFile = true
    }

    private func handlePickerCancellation() {
        let selection = filePick
        Task {
            if selection == .strongCSV {
                await importModel.pickerCancelled()
            } else {
                await backupModel.pickerCancelled(selection == .backupFolder)
            }
        }
    }

    private func handlePicked(_ result: Result<URL, any Error>) {
        guard case let .success(url) = result else {
            if case let .failure(error) = result, (error as? CocoaError)?.code == .userCancelled {
                handlePickerCancellation()
            } else { reportPickFailure() }
            return
        }
        switch filePick {
        case .backupFolder:
            Task { await backupModel.chooseFolder(url) }
        case .strongCSV, .backupFile:
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                reportPickFailure()
                return
            }
            if filePick == .strongCSV {
                Task { await importModel.load(fileData: data) }
            } else {
                Task { await backupModel.prepareRestore(fileData: data) }
            }
        }
    }

    private func reportPickFailure() {
        switch filePick {
        case .strongCSV: Task { await importModel.fileCouldNotBeOpened() }
        case .backupFile: Task { await backupModel.fileCouldNotBeOpened() }
        case .backupFolder: Task { await backupModel.folderCouldNotBeOpened() }
        }
    }

    @ViewBuilder
    private var garminSection: some View {
        Section {
            if garminModel.isConnected {
                connectionStatus
                if let warning = garminModel.expiryWarning {
                    StatusLabel(title: warning, tone: .caution).font(.footnote)
                }
                if garminModel.isSyncing {
                    ProgressView(value: garminModel.progress?.fraction ?? 0) {
                        Text("Syncing…")
                    }
                } else if let error = garminModel.errorMessage, !garminModel.isPresented {
                    InlineNotice(Text(error), tone: .critical) { Task { await garminModel.sync() } }
                } else {
                    Button("Sync now", systemImage: "arrow.triangle.2.circlepath") {
                        Task { await garminModel.sync() }
                    }
                }
                if let summary = garminModel.summaryText {
                    Text(summary).font(.subheadline).foregroundStyle(.primary)
                }
                Button("Renew key", systemImage: "key.horizontal") { garminModel.start() }
                Button("Disconnect", systemImage: "xmark.circle", role: .destructive) {
                    isConfirmingDisconnect = true
                }
            } else {
                HStack {
                    StatusLabel(title: L10n.text("Not connected"), tone: .neutral)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44, alignment: .leading)
                Button {
                    garminModel.start()
                } label: {
                    FeatureHighlightRow(
                        symbol: "applewatch.radiowaves.left.and.right", title: Text("Connect Garmin"),
                        detail: Text("Nightly HRV, sleep score, Body Battery and more. Three steps.")
                    )
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("Garmin")
                .font(.body)
                .foregroundStyle(.primary)
        } footer: {
            Text("Uses Garmin's official Personal API with your own key. Not affiliated with Garmin.")
                .font(.body).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var connectionStatus: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            StatusBadge(title: L10n.text("Connected"), tone: .positive)
            if let lastSync = garminModel.lastSyncText {
                Text(lastSync).font(.subheadline).foregroundStyle(.primary)
            }
            if let expiry = garminModel.expiryText {
                Text(expiry).font(.subheadline).foregroundStyle(.primary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var backupSection: some View {
        Section {
            if let folder = backupModel.folderName {
                LabeledContent("Folder", value: folder)
            }
            Button(backupModel.isConfigured ? "Change folder…" : "Choose iCloud Drive folder…", systemImage: "folder") {
                pick(.backupFolder)
            }
            if let last = backupModel.lastBackupText {
                LabeledContent("Last backup", value: last)
            }
            Button("Back up now", systemImage: "arrow.up.doc") { Task { await backupModel.backUpNow() } }
                .disabled(!backupModel.isConfigured || backupModel.isWorking)
            Button("Export backup…", systemImage: "square.and.arrow.up") {
                Task { exportURL = await backupModel.exportFile() }
            }
            if let exportURL {
                ShareLink(item: exportURL) { Label("Share \(exportURL.lastPathComponent)", systemImage: "doc") }
            }
            Button("Restore backup…", systemImage: "arrow.down.doc") { pick(.backupFile) }
            if let warning = backupModel.storageWarning {
                StatusLabel(title: warning, tone: .caution)
            }
            if let message = backupModel.message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
                if let id = backupModel.diagnosticAttemptID { diagnosticLink(id) }
            }
            if let warning = backupModel.backupWarning {
                StatusLabel(title: warning, tone: .caution)
                    .font(.footnote)
            }
        } header: {
            Text("Backup").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
        } footer: {
            Text("Backs up after every session and when you leave the app. Keeps the last 14 days of copies.")
                .font(.body).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
            Text("Backups include imported Garmin activities and daily health metrics when available.")
                .font(.body).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func diagnosticLink(_ id: UUID) -> some View {
        Button("View diagnostic details") {
            diagnosticsModel.select(.attempt(id))
            Task { await diagnosticsModel.load() }
        }
    }

    @ViewBuilder
    private var importStatus: some View {
        switch importModel.state {
        case .idle:
            EmptyView()
        case .preview:
            if let preview = importModel.preview {
                LabeledContent("Sessions", value: "\(preview.sessions.count)")
                LabeledContent("Sets", value: "\(preview.setCount)")
                if !importModel.newExerciseNames.isEmpty {
                    DisclosureGroup("New exercises: \(importModel.newExerciseNames.count)") {
                        ForEach(importModel.newExerciseNames, id: \.self) { name in
                            Text(name)
                        }
                        Text("They are added as custom exercises. Assign their muscles later so their volume counts.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                if importModel.skippedLineCount > 0 {
                    InlineNotice(
                        Text("\(importModel.skippedLineCount) lines could not be read and will be skipped."),
                        tone: .caution
                    )
                }
                Button("Import") { Task { await importModel.confirm() } }
                    .bold()
                Button("Cancel", role: .cancel) { importModel.reset() }
            }
        case .importing:
            if let progress = importModel.progress {
                ProgressView(value: Double(progress.done), total: Double(progress.total)) {
                    Text("Importing… \(progress.done) of \(progress.total) sessions")
                }
            } else {
                HStack {
                    ProgressView()
                    Text("Importing…")
                }
            }
        case let .done(sessions, sets):
            InlineNotice(Text("Imported \(sessions) sessions and \(sets) sets."), tone: .positive)
            if importModel.lastImportNewExercises > 0 {
                InlineNotice(
                    Text(
                        """
                        \(importModel.lastImportNewExercises) new exercises need their muscles. \
                        Assign them in Exercises.
                        """
                    ),
                    tone: .caution
                )
            }
        case let .failed(message):
            InlineNotice(Text(message), tone: .critical)
        }
    }
}

extension SettingsView where Library == EmptyView {
    public init(
        importModel: ImportModel, backupModel: BackupModel, garminModel: GarminSetupModel,
        trainingModel: TrainingSettingsModel, diagnosticsModel: DiagnosticsModel
    ) {
        self.init(
            importModel: importModel, backupModel: backupModel, garminModel: garminModel,
            trainingModel: trainingModel, diagnosticsModel: diagnosticsModel
        ) { EmptyView() }
    }
}
