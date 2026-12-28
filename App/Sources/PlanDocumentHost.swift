import AssistantPresentation
import FeatureAssistant
import SwiftUI
import UIKit

/// One sheet for Files, Ask AI, paste and Shortcuts. The chat has a separate importer above its own sheet.
struct PlanDocumentHost<Content: View>: View {
    let container: AppContainer
    @Bindable var importer: PlanImportModel
    let blocked: Bool
    let onImport: @MainActor () async -> Void
    @ViewBuilder let content: Content
    @State private var handlingRequest = false
    @State private var showingResult = false
    @AppStorage(PlanImportModel.clipboardBannerPreferenceKey) private var clipboardBannerEnabled = false
    @AppStorage(PlanImportModel.pendingIntentKindKey) private var pendingIntent: String?
    @State private var clipboardBanner = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        content
            .onChange(of: container.pendingPlanDocuments, initial: true) { presentNext() }
            .onChange(of: pendingIntent) { if pendingIntent != nil { presentNext() } }
            .onChange(of: importer.assistantModalPresented) { presentNext() }
            .onChange(of: blocked) { presentNext() }
            .onChange(of: handlingRequest) { if !handlingRequest { presentNext() } }
            .onChange(of: importer.isReading) { if !importer.isReading { presentNext() } }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                presentNext()
                guard clipboardBannerEnabled else { return }
                clipboardBanner = UIPasteboard.general.string.map(PlanImportModel.isPlanText) ?? false
            }
            .overlay(alignment: .top) {
                if importer.isReading {
                    ProgressView("Reading plan…")
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                } else if clipboardBanner && !handlingRequest && importer.canPresentDocument {
                    Button("Reply ready to import") {
                        clipboardBanner = false
                        Task { await importer.readClipboard(UIPasteboard.general.string) }
                    }
                    .buttonStyle(.borderedProminent)
                    .padding()
                }
            }
            .sheet(isPresented: Binding(
                get: { !blocked && importer.shouldPresentPreview },
                set: { if !$0 && !blocked && importer.shouldPresentPreview { importer.cancel() } }
            ), onDismiss: previewDismissed) {
                PlanImportPreviewView(model: importer)
            }
            .alert("Could not read the plan", isPresented: Binding(
                get: { !blocked && importer.shouldPresentReadError },
                set: { if !$0 && !blocked && importer.shouldPresentReadError { importer.dismissError() } }
            )) {
                Button("OK", role: .cancel) {}
            } message: { Text(importer.errorMessage ?? "") }
            .onChange(of: importer.errorMessage) { if importer.errorMessage == nil { presentNext() } }
            .alert("Plan imported", isPresented: $showingResult) {
                Button("OK", role: .cancel) {}
            } message: { Text(importer.resultMessage ?? "") }
            .onChange(of: showingResult) { if !showingResult { presentNext() } }
    }

    private func previewDismissed() {
        if importer.resultMessage != nil {
            showingResult = true
            Task { await onImport() }
        } else {
            presentNext()
        }
    }

    private func presentNext() {
        guard scenePhase == .active, !blocked, !handlingRequest, !showingResult,
              importer.canPresentDocument else { return }
        if importer.hasDeferredInput {
            handlingRequest = true
            Task {
                defer { handlingRequest = false }
                await importer.readNextInput()
            }
        } else if let request = PlanShortcutQueue().takeNext() {
            handlingRequest = true
            Task {
                defer { handlingRequest = false }
                switch request {
                case .invalidSize: await importer.fileSizeInvalid()
                case .unreadable: await importer.fileCouldNotBeOpened()
                case .clipboard:
                    await importer.readClipboard(UIPasteboard.general.string)
                case let .file(url):
                    defer { try? FileManager.default.removeItem(at: url) }
                    await importer.readPlanFile(url, openedExternally: false)
                }
            }
        } else if let url = container.takePlanDocument() {
            handlingRequest = true
            Task {
                defer { handlingRequest = false }
                await importer.readPlanFile(url, openedExternally: true)
            }
        }
    }
}
