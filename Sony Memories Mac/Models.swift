import Foundation

enum CLIPaths {
    static let ffmpeg = "/opt/homebrew/bin/ffmpeg"
    static let exiftool = "/opt/homebrew/bin/exiftool"
    static let minExifToolVersion = (major: 13, minor: 50)
}

enum ToolHealth: Equatable {
    case ok(detail: String)
    case outdated(detail: String)
    case missing
}

enum MediaKind: String, Codable, Sendable {
    case photo
    case avchdVideo
    case otherVideo
}

struct MediaCandidate: Identifiable, Sendable {
    let id = UUID()
    let sourceURL: URL
    let filename: String
    let fileSize: Int64
    let kind: MediaKind
}

struct ManifestEntry: Codable, Hashable, Sendable {
    let filename: String
    let fileSize: Int64
    let partialHash: String
    let importedAt: Date
    let destinationRelativePath: String
}

enum MediaExtensions {
    static let photos: Set<String> = ["jpg", "jpeg", "arw", "heic"]
    static let avchd: Set<String> = ["mts", "m2ts"]
    static let otherVideo: Set<String> = ["mp4", "mov", "mpg"]

    static func classify(_ url: URL) -> MediaKind? {
        let ext = url.pathExtension.lowercased()
        if photos.contains(ext) { return .photo }
        if avchd.contains(ext) { return .avchdVideo }
        if otherVideo.contains(ext) { return .otherVideo }
        return nil
    }
}
