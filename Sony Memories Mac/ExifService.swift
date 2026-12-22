
import Foundation

enum ExifService {
    static func checkHealth() -> ToolHealth {
        let path = CLIPaths.exiftool
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return .missing
        }
        guard let output = try? run(path: path, arguments: ["-ver"]) else {
            return .missing
        }
        let ver = output.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = ver.split(separator: ".").compactMap { Int($0) }
        guard parts.count >= 2 else {
            return .outdated(detail: "Unknown (\(ver))")
        }
        let (major, minor) = (parts[0], parts[1])
        if major > CLIPaths.minExifToolVersion.major ||
            (major == CLIPaths.minExifToolVersion.major && minor >= CLIPaths.minExifToolVersion.minor) {
            return .ok(detail: "v\(ver)")
        }
        return .outdated(detail: "v\(ver) — need \(CLIPaths.minExifToolVersion.major).\(CLIPaths.minExifToolVersion.minor)+")
    }

    nonisolated static func captureDate(for url: URL) -> Date {
        let args = [
            "-s3",
            "-d", "%Y-%m-%d %H:%M:%S",
            "-DateTimeOriginal",
            "-MediaCreateDate",
            "-CreateDate",
            url.path
        ]
        if let raw = try? run(path: CLIPaths.exiftool, arguments: args) {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"

            for line in raw.split(whereSeparator: \.isNewline) {
                let candidate = line.trimmingCharacters(in: .whitespaces)
                if !candidate.isEmpty, candidate != "0000:00:00 00:00:00",
                   let parsed = formatter.date(from: candidate) {
                    return parsed
                }
            }
        }

        // Fallback: file modification date
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        return values?.contentModificationDate ?? Date()
    }

    nonisolated private static func run(path: String, arguments: [String]) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
