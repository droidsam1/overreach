import Domain
import Foundation

@main
enum ReplayCommand {
    static let usage =
        "Usage: recommendation-replay BACKUP.json [--muscle-balance OUTPUT.csv]"
        + " [--circadian OUTPUT.csv] [--prospective PROTOCOL.json]"

    struct Failure: Error, Equatable {
        let message: String
        var status: Int32 = 1
    }

    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments == ["--help"] {
            print(usage)
            return
        }
        do {
            print(try report(arguments: arguments) { try Data(contentsOf: URL(fileURLWithPath: $0)) })
        } catch {
            let failure = error as? Failure ?? Failure(message: "Could not build the report.")
            FileHandle.standardError.write(Data((failure.message + "\n").utf8))
            exit(failure.status)
        }
    }

    /// The whole report, or a failure whose message repeats no path or file content.
    static func report(arguments: [String], read: (String) throws -> Data) throws -> String {
        let options: [String: ReplayOutput] = ["--muscle-balance": .muscleBalance, "--circadian": .circadian]
        var backupPath: String?
        var prospectivePath: String?
        var outputPaths: [ReplayOutput: String] = [:]
        var remaining = arguments[...]
        while let argument = remaining.popFirst() {
            if argument == "--prospective", prospectivePath == nil, let path = remaining.popFirst() {
                prospectivePath = path
            } else if let kind = options[argument], outputPaths[kind] == nil, let path = remaining.popFirst() {
                outputPaths[kind] = path
            } else if !argument.hasPrefix("--"), backupPath == nil {
                backupPath = argument
            } else {
                throw Failure(message: usage, status: 2)
            }
        }
        guard let backupPath else { throw Failure(message: usage, status: 2) }

        let backup: BackupDocument
        do {
            backup = try BackupCodec.decode(read(backupPath))
        } catch {
            throw Failure(message: "Could not read the backup. Check the file and backup format.")
        }
        var report = PilotCounts(sessions: backup.sessions).report
        for kind in ReplayOutput.allCases {
            guard let path = outputPaths[kind] else { continue }
            do {
                let lines = try kind.lines(of: read(path))
                report += "\n\n## \(kind.title)\n\n```csv\n\(lines.joined(separator: "\n"))\n```"
            } catch {
                throw Failure(message: "Could not read the \(kind.title.lowercased()) output. Pass its saved CSV.")
            }
        }
        if let prospectivePath {
            do {
                let input = try JSONDecoder().decode(ProspectiveInput.self, from: read(prospectivePath))
                report += "\n\n" + (try ProspectiveCounts(input: input, backup: backup)).report
            } catch {
                throw Failure(message: "Could not read the prospective protocol. Check consent, dates and identities.")
            }
        }
        return report
    }
}
