import Foundation

enum FfmpegError: LocalizedError {
    case failed(exitCode: Int32, stderr: String)
    var errorDescription: String? {
        switch self {
        case let .failed(code, stderr):
            return "ffmpeg exited with \(code): \(stderr)"
        }
    }
}

enum FfmpegRewrapper {
    static func checkHealth() -> ToolHealth {
        let path = CLIPaths.ffmpeg
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return .missing
        }
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["-version"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return .missing }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let firstLine = String(data: data, encoding: .utf8)?
            .split(whereSeparator: \.isNewline).first
            .map(String.init) ?? "Installed"
        return .ok(detail: firstLine.replacingOccurrences(of: "ffmpeg version ", with: ""))
    }

    nonisolated static func rewrapToMP4(input: URL, output: URL) throws{
        let fm = FileManager.default
        let tempOutput = output.deletingLastPathComponent()
            .appendingPathComponent(".\(output.deletingPathExtension().lastPathComponent).part.mp4")

        if fm.fileExists(atPath: tempOutput.path) {
            try? fm.removeItem(at: tempOutput)
        }

        let process = Process()
        let stderrPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: CLIPaths.ffmpeg)
        process.arguments = [
            "-y",
            "-hide_banner",
            "-loglevel", "error",
            "-fflags", "+genpts",          // Smooths AVCHD PTS discontinuities for 50p playback
            "-i", input.path,
            "-c:v", "copy",                // Zero video re-encoding (lossless)
            "-c:a", "aac",
            "-b:a", "192k",
            "-movflags", "+faststart",
            tempOutput.path
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderrPipe

        try process.run()
        let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            try? fm.removeItem(at: tempOutput)
            let msg = String(data: errData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown error"
            throw FfmpegError.failed(exitCode: process.terminationStatus, stderr: msg)
        }

        if fm.fileExists(atPath: output.path) {
            try fm.removeItem(at: output)
        }
        try fm.moveItem(at: tempOutput, to: output)
    }
}
