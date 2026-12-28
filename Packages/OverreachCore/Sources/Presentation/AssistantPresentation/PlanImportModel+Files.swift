import AIExchange
import Domain
import Foundation
import PresentationKit

extension PlanImportModel {
    /// The report, chat or file picker currently owns the presentation above Ask AI.
    public func assistantDismissed() { assistantModalPresented = false }

    /// A read may finish after another sheet took over. Keep its outcome until dismissal.
    public var shouldPresentPreview: Bool { !assistantModalPresented && preview != nil }
    public var shouldPresentReadError: Bool { !assistantModalPresented && preview == nil && errorMessage != nil }

    public var canPresentDocument: Bool { !assistantModalPresented && !waitingForReview }

    /// A picker or paste callback already in flight can arrive while a different plan is loading.
    enum DeferredInput {
        case text(String)
        case failure(String, DiagnosticFailure)
    }

    var waitingForReview: Bool { isReading || preview != nil || errorMessage != nil }

    public var hasDeferredInput: Bool { !deferredInputs.isEmpty }

    /// The presenter calls this after dismissal so two replies never share a preview.
    public func readNextInput() async {
        guard !waitingForReview, hasDeferredInput else { return }
        switch deferredInputs.removeFirst() {
        case let .text(text): await read(text: text)
        case let .failure(message, reason): await fileFailure(message, reason: reason)
        }
    }

    /// Reads clipboard text only in response to an explicit paste or Shortcut action.
    public func readClipboard(_ text: String?) async {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            await read(text: "")
            return
        }
        await read(text: text)
    }

    public static func isPlanText(_ text: String) -> Bool {
        if case .success = PlanMessageReader.read(text) { return true }
        return false
    }

    static func diagnosticFailure(for planned: PlanImport) -> DiagnosticFailure? {
        for issue in planned.issues {
            if case .unknownRoutine = issue { return .missingRoutine }
            if case let .unreadable(failure) = issue {
                switch failure {
                case .noJSON, .invalid: return .decoding
                default: return .invalidPlan
                }
            }
        }
        return planned.canImport ? nil : .invalidPlan
    }

    /// Explicitly picked files, like native plan documents, can contain prose around the JSON.
    public func read(fileData: Data) async {
        _ = await read(fileData: fileData, filenameExtension: Self.defaultPlanExtension)
    }

    /// Reads an opened document only when its extension and JSON header identify it as an Overreach plan.
    public func read(fileData: Data, filenameExtension: String) async -> Bool {
        guard !fileData.isEmpty, fileData.count <= Self.maximumFileBytes else {
            await fileSizeInvalid()
            return false
        }
        guard let text = String(data: fileData, encoding: .utf8) else {
            await fileCouldNotBeOpened()
            return false
        }
        guard Self.isPlanDocument(text, filenameExtension: filenameExtension) else {
            let message = L10n.text(
                "This file is not an Overreach plan. Choose a .overreach file or JSON with its format."
            )
            await fileFailure(message, reason: .invalidPlan)
            return false
        }
        await read(text: text)
        return true
    }

    public static func isPlanDocument(_ text: String, filenameExtension: String) -> Bool {
        guard ["overreach", "json", "txt"].contains(filenameExtension.lowercased()),
              let data = text.data(using: .utf8), data.count <= maximumFileBytes else { return false }
        if filenameExtension.lowercased() == "overreach" { return true }
        struct Header: Decodable { let format: String? }
        guard let header = try? JSONDecoder().decode(Header.self, from: data),
              let format = header.format else { return false }
        return format.hasPrefix("overreach.")
    }

    public func fileCouldNotBeOpened() async {
        await fileFailure(L10n.text("Could not open that file."), reason: .decoding)
    }

    public func fileSizeInvalid() async {
        await fileFailure(L10n.text("Choose a non-empty plan file smaller than 1 MB."), reason: .invalidPlan)
    }

    private func fileFailure(_ message: String, reason: DiagnosticFailure) async {
        guard !waitingForReview else {
            deferredInputs.append(.failure(message, reason))
            return
        }
        isReading = true
        defer { isReading = false }
        resetReadState()
        errorMessage = message
        await DiagnosticAttempt(.planPreview, sink: diagnostics, now: clock).finish(.failed(reason: reason))
    }
}
