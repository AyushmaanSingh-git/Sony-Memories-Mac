import Foundation
import Combine

@MainActor
final class ImportCoordinator: ObservableObject {
    @Published var isRunning = false
    @Published var dryRun = false
    @Published var progress: Double = 0
    @Published var statusText = "Idle"
    @Published var logs: [String] = []
    @Published var ffmpegHealth: ToolHealth = .missing
    @Published var exifHealth: ToolHealth = .missing
    @Published var manifestCount = 0

    private let manifest = ManifestStore()

    init() {
        checkTools()
        Task { manifestCount = await manifest.count }
    }

    func checkTools() {
        ffmpegHealth = FfmpegRewrapper.checkHealth()
        exifHealth = ExifService.checkHealth()
    }

    func log(_ message: String) {
        let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logs.append("[\(stamp)] \(message)")
    }

    func runImport(source: URL, destination: URL) async {
        guard !isRunning else { return }
        isRunning = true
        progress = 0
        defer { isRunning = false }

        log(dryRun ? "Starting DRY RUN from \(source.path)" : "Starting import from \(source.path)")
        statusText = "Scanning media…"

        let candidates = await Task.detached(priority: .userInitiated) {
            VolumeWatcher.discoverMedia(in: source)
        }.value

        guard !candidates.isEmpty else {
            statusText = "No supported media found."
            log("No photos or AVCHD clips found under \(source.path).")
            return
        }

        log("Found \(candidates.count) candidate file(s).")
        var imported = 0
        var skipped = 0
        var failed = 0

        for (index, item) in candidates.enumerated() {
            statusText = "Processing \(index + 1)/\(candidates.count): \(item.filename)"

            do {
                let hash = try await Task.detached(priority: .utility) {
                    try ManifestStore.partialHash(for: item.sourceURL, fileSize: item.fileSize)
                }.value

                if await manifest.contains(filename: item.filename, size: item.fileSize, hash: hash) {
                    skipped += 1
                    log("SKIP (duplicate): \(item.filename)")
                    progress = Double(index + 1) / Double(candidates.count)
                    continue
                }

                let captureDate = await Task.detached(priority: .utility) {
                    ExifService.captureDate(for: item.sourceURL)
                }.value

                let (destURL, relPath) = Self.destinationURL(
                    root: destination,
                    date: captureDate,
                    sourceFilename: item.filename,
                    rewrapToMP4: item.kind == .avchdVideo
                )

                if dryRun {
                    let verb = item.kind == .avchdVideo ? "REWRAP" : "COPY"
                    log("DRY-RUN \(verb): \(item.filename) -> \(relPath)")
                    imported += 1
                } else {
                    try FileManager.default.createDirectory(
                        at: destURL.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )

                    if item.kind == .avchdVideo {
                        log("REWRAP 50p: \(item.filename) -> \(relPath)")
                        try await Task.detached(priority: .userInitiated) {
                            try FfmpegRewrapper.rewrapToMP4(input: item.sourceURL, output: destURL)
                        }.value
                    } else {
                        log("COPY: \(item.filename) -> \(relPath)")
                        try FileManager.default.copyItem(at: item.sourceURL, to: destURL)
                    }

                    let entry = ManifestEntry(
                        filename: item.filename,
                        fileSize: item.fileSize,
                        partialHash: hash,
                        importedAt: Date(),
                        destinationRelativePath: relPath
                    )
                    try await manifest.record(entry)
                    manifestCount = await manifest.count
                    imported += 1
                }
            } catch {
                failed += 1
                log("ERROR (\(item.filename)): \(error.localizedDescription)")
            }

            progress = Double(index + 1) / Double(candidates.count)
        }

        statusText = "Done — \(imported) \(dryRun ? "planned" : "imported"), \(skipped) skipped, \(failed) failed"
        log(statusText)
    }

    private static func destinationURL(
        root: URL,
        date: Date,
        sourceFilename: String,
        rewrapToMP4: Bool
    ) -> (URL, String) {
        let yearFmt = DateFormatter()
        yearFmt.locale = Locale(identifier: "en_US_POSIX")
        yearFmt.dateFormat = "yyyy"

        let dayFmt = DateFormatter()
        dayFmt.locale = Locale(identifier: "en_US_POSIX")
        dayFmt.dateFormat = "yyyy-MM-dd"

        let year = yearFmt.string(from: date)
        let day = dayFmt.string(from: date)
        let folder = root.appendingPathComponent(year, isDirectory: true)
            .appendingPathComponent(day, isDirectory: true)

        let base = URL(fileURLWithPath: sourceFilename).deletingPathExtension().lastPathComponent
        let ext = rewrapToMP4 ? "mp4" : URL(fileURLWithPath: sourceFilename).pathExtension

        var candidateName = "\(base).\(ext)"
        var target = folder.appendingPathComponent(candidateName)
        var counter = 1
        while FileManager.default.fileExists(atPath: target.path) {
            candidateName = "\(base)_\(counter).\(ext)"
            target = folder.appendingPathComponent(candidateName)
            counter += 1
        }
        return (target, "\(year)/\(day)/\(candidateName)")
    }
}
