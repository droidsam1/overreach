import Foundation

public enum StoredRecordWarning {
    public static func message(count skipped: Int) -> String? {
        guard skipped > 0 else { return nil }
        return L10n.format(
            "{1} stored records could not be read and were skipped. The originals remain on this device.", skipped
        )
    }
}
