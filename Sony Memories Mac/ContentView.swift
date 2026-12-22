import AppKit
import SwiftUI

struct ContentView: View {
    @StateObject private var watcher = VolumeWatcher()
    @StateObject private var coordinator = ImportCoordinator()

    @State private var selectedSource: URL?
    @State private var destination: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // CLI Engine Status
            HStack(spacing: 16) {
                ToolBadge(name: "ffmpeg", health: coordinator.ffmpegHealth)
                ToolBadge(name: "exiftool", health: coordinator.exifHealth)
                Spacer()
                Text("Manifest: \(coordinator.manifestCount) items")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Recheck Tools") { coordinator.checkTools() }
                    .controlSize(.small)
            }
            .padding(10)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))

            // Source Card / Folder
            GroupBox("Source (DSC-WX150 SD Card or Folder)") {
                HStack {
                    if let first = watcher.detectedVolumes.first {
                        Picker("Detected", selection: $selectedSource) {
                            Text("Select…").tag(URL?.none)
                            ForEach(watcher.detectedVolumes, id: \.self) { vol in
                                Text(vol.lastPathComponent).tag(Optional(vol))
                            }
                        }
                        .onAppear {
                            if selectedSource == nil { selectedSource = first }
                        }
                    } else {
                        Text(selectedSource?.path ?? "No SD card detected in /Volumes")
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    Button("Choose Folder…") {
                        if let url = pickFolder(title: "Choose SD Card or Media Folder") {
                            selectedSource = url
                        }
                    }
                    Button("Refresh") { watcher.refresh() }
                }
                .padding(.vertical, 4)
            }

            // Destination
            GroupBox("Destination Root (YYYY/YYYY-MM-DD)") {
                HStack {
                    Text(destination?.path ?? "Not selected")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(destination == nil ? .secondary : .primary)
                    Spacer()
                    Button("Choose…") {
                        if let url = pickFolder(title: "Choose Destination Folder") {
                            destination = url
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            // Actions
            HStack {
                Toggle("Dry Run (no files written)", isOn: $coordinator.dryRun)
                Spacer()
                Button(coordinator.dryRun ? "Run Dry Test" : "Import New Media") {
                    guard let src = selectedSource, let dst = destination else { return }
                    Task { await coordinator.runImport(source: src, destination: dst) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedSource == nil || destination == nil || coordinator.isRunning)
            }

            // Progress
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: coordinator.progress)
                Text(coordinator.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Log
            GroupBox("Activity Log") {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(coordinator.logs.enumerated()), id: \.offset) { idx, line in
                                Text(line)
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                                    .id(idx)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(4)
                    }
                    .frame(minHeight: 160)
                    .onChange(of: coordinator.logs.count) { _, newCount in
                        if newCount > 0 { proxy.scrollTo(newCount - 1, anchor: .bottom) }
                    }
                }
            }
        }
        .padding(16)
    }

    private func pickFolder(title: String) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }
}

private struct ToolBadge: View {
    let name: String
    let health: ToolHealth

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.caption)
        }
    }

    private var color: Color {
        switch health {
        case .ok: return .green
        case .outdated: return .orange
        case .missing: return .red
        }
    }

    private var label: String {
        switch health {
        case let .ok(detail): return "\(name): \(detail)"
        case let .outdated(detail): return "\(name): \(detail)"
        case .missing: return "\(name): missing"
        }
    }
}
