import AIExchange
import Domain
import Foundation
import PresentationKit

extension PlanImportModel {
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
        resetReadState()
        errorMessage = message
        await DiagnosticAttempt(.planPreview, sink: diagnostics, now: clock).finish(.failed(reason: reason))
    }
}
