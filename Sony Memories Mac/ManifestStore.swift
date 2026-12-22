//
//  ManifestStore 2.swift
//  Sony Memories Mac
//
//  Created by Ayushmaan Singh on 21/12/26.
//


import CryptoKit
import Foundation

actor ManifestStore {
    private let fileURL: URL
    private var entries: [ManifestEntry] = []
    private var keys: Set<String> = []

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("SonyMemoriesMac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("manifest.json")
        self.loadSync()
    }

    private func loadSync() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([ManifestEntry].self, from: data) else {
            return
        }
        entries = decoded
        keys = Set(decoded.map { Self.makeKey(filename: $0.filename, size: $0.fileSize, hash: $0.partialHash) })
    }

    private static func makeKey(filename: String, size: Int64, hash: String) -> String {
        "\(filename.lowercased())|\(size)|\(hash)"
    }

    func contains(filename: String, size: Int64, hash: String) -> Bool {
        keys.contains(Self.makeKey(filename: filename, size: size, hash: hash))
    }

    func record(_ entry: ManifestEntry) throws {
        entries.append(entry)
        keys.insert(Self.makeKey(filename: entry.filename, size: entry.fileSize, hash: entry.partialHash))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(entries)
        try data.write(to: fileURL, options: [.atomic])
    }

    var count: Int { entries.count }

    static func partialHash(for url: URL, fileSize: Int64) throws -> String {
        let chunkSize = 64 * 1024
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        var sizeLE = fileSize.littleEndian
        hasher.update(data: Data(bytes: &sizeLE, count: MemoryLayout<Int64>.size))

        if fileSize <= Int64(chunkSize * 2) {
            if let data = try handle.readToEnd() {
                hasher.update(data: data)
            }
        } else {
            if let head = try handle.read(upToCount: chunkSize) {
                hasher.update(data: head)
            }
            try handle.seek(toOffset: UInt64(fileSize - Int64(chunkSize)))
            if let tail = try handle.read(upToCount: chunkSize) {
                hasher.update(data: tail)
            }
        }

        return hasher.finalize().prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}
