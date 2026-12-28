import AssistantPresentation
import Foundation

extension PlanImportModel {
    /// Files opened by the system need a plan header. A picked file may contain the AI's entire reply.
    public func readPlanFile(_ url: URL, openedExternally: Bool) async {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
               size <= 0 || size > Self.maximumFileBytes {
                await fileSizeInvalid()
                return
            }
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            if openedExternally {
                _ = await read(fileData: data, filenameExtension: url.pathExtension)
            } else {
                await read(fileData: data)
            }
        } catch {
            await fileCouldNotBeOpened()
        }
    }
}
