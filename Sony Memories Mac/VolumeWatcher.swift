import AppKit
import Combine
import Foundation

@MainActor
final class VolumeWatcher: ObservableObject {
    @Published private(set) var detectedVolumes: [URL] = []

    private var mountObserver: NSObjectProtocol?
    private var unmountObserver: NSObjectProtocol?

    init() {
        refresh()
        let nc = NSWorkspace.shared.notificationCenter
        mountObserver = nc.addObserver(
            forName: NSWorkspace.didMountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated { self.refresh() }
        }
        unmountObserver = nc.addObserver(
            forName: NSWorkspace.didUnmountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated { self.refresh() }
        }
    }

    deinit {
        let nc = NSWorkspace.shared.notificationCenter
        if let mountObserver { nc.removeObserver(mountObserver) }
        if let unmountObserver { nc.removeObserver(unmountObserver) }
    }

    func refresh() {
        let fm = FileManager.default
        let volumesRoot = URL(fileURLWithPath: "/Volumes", isDirectory: true)
        guard let items = try? fm.contentsOfDirectory(
            at: volumesRoot,
            includingPropertiesForKeys: [.isVolumeKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            detectedVolumes = []
            return
        }

        detectedVolumes = items.filter { Self.looksLikeCameraCard($0) }
    }

    static func looksLikeCameraCard(_ root: URL) -> Bool {
        let fm = FileManager.default
        let dcim = root.appendingPathComponent("DCIM", isDirectory: true)
        let stream = root.appendingPathComponent("PRIVATE/AVCHD/BDMV/STREAM", isDirectory: true)
        return fm.fileExists(atPath: dcim.path) || fm.fileExists(atPath: stream.path)
    }

    nonisolated static func discoverMedia(in root: URL) -> [MediaCandidate] {
        let fm = FileManager.default
        let targets: [URL] = [
            root.appendingPathComponent("DCIM", isDirectory: true),
            root.appendingPathComponent("PRIVATE/AVCHD/BDMV/STREAM", isDirectory: true)
        ].filter { fm.fileExists(atPath: $0.path) }

        // Fallback: if user manually picked a flat test folder or direct DCIM/STREAM folder
        let scanRoots = targets.isEmpty ? [root] : targets
        var results: [MediaCandidate] = []

        for scanRoot in scanRoots {
            guard let enumerator = fm.enumerator(
                at: scanRoot,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for case let fileURL as URL in enumerator {
                guard
                    let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                    values.isRegularFile == true,
                    let kind = MediaExtensions.classify(fileURL)
                else { continue }

                let size = Int64(values.fileSize ?? 0)
                results.append(MediaCandidate(
                    sourceURL: fileURL,
                    filename: fileURL.lastPathComponent,
                    fileSize: size,
                    kind: kind
                ))
            }
        }

        return results.sorted { $0.sourceURL.path < $1.sourceURL.path }
    }
}
