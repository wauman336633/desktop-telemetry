import CryptoKit
import Foundation

public struct SemanticVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public init(major: Int, minor: Int, patch: Int, prerelease: String? = nil) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
        self.prerelease = prerelease?.isEmpty == true ? nil : prerelease
    }

    public init?(parsing raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        guard !trimmed.isEmpty else { return nil }

        // ビルドメタデータ (+...) は比較対象外として除去
        if let plusIndex = trimmed.firstIndex(of: "+") {
            trimmed = String(trimmed[..<plusIndex])
        }

        let mainPart: String
        let prereleasePart: String?
        if let dashIndex = trimmed.firstIndex(of: "-") {
            mainPart = String(trimmed[..<dashIndex])
            let pre = String(trimmed[trimmed.index(after: dashIndex)...])
            prereleasePart = pre.isEmpty ? nil : pre
        } else {
            mainPart = trimmed
            prereleasePart = nil
        }

        let parts = mainPart.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.count <= 3 else { return nil }
        guard let major = Int(parts[0]), major >= 0 else { return nil }

        let minor: Int
        if parts.count >= 2 {
            guard let parsed = Int(parts[1]), parsed >= 0 else { return nil }
            minor = parsed
        } else {
            minor = 0
        }

        let patch: Int
        if parts.count == 3 {
            guard let parsed = Int(parts[2]), parsed >= 0 else { return nil }
            patch = parsed
        } else {
            patch = 0
        }

        self.major = major
        self.minor = minor
        self.patch = patch
        self.prerelease = prereleasePart
    }

    public var description: String {
        if let prerelease {
            return "\(major).\(minor).\(patch)-\(prerelease)"
        }
        return "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil):
            return false
        case (_?, nil):
            // プレリリースは同番号の正式版より古い
            return true
        case (nil, _?):
            return false
        case let (l?, r?):
            return l.localizedStandardCompare(r) == .orderedAscending
        }
    }
}

public struct GitHubReleaseAsset: Codable, Sendable, Equatable {
    public let name: String
    public let browserDownloadURL: URL
    public let size: Int?

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
    }

    public init(name: String, browserDownloadURL: URL, size: Int? = nil) {
        self.name = name
        self.browserDownloadURL = browserDownloadURL
        self.size = size
    }
}

public struct GitHubReleasePayload: Codable, Sendable, Equatable {
    public let tagName: String
    public let name: String?
    public let body: String?
    public let htmlURL: URL
    public let draft: Bool
    public let prerelease: Bool
    public let assets: [GitHubReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case draft
        case prerelease
        case assets
    }

    public init(
        tagName: String,
        name: String? = nil,
        body: String? = nil,
        htmlURL: URL,
        draft: Bool = false,
        prerelease: Bool = false,
        assets: [GitHubReleaseAsset]
    ) {
        self.tagName = tagName
        self.name = name
        self.body = body
        self.htmlURL = htmlURL
        self.draft = draft
        self.prerelease = prerelease
        self.assets = assets
    }
}

public struct AvailableUpdate: Sendable, Equatable {
    public let version: SemanticVersion
    public let tagName: String
    public let releaseNotes: String
    public let releasePageURL: URL
    public let zipAssetName: String
    public let zipDownloadURL: URL
    public let checksumsURL: URL?

    public init(
        version: SemanticVersion,
        tagName: String,
        releaseNotes: String,
        releasePageURL: URL,
        zipAssetName: String,
        zipDownloadURL: URL,
        checksumsURL: URL?
    ) {
        self.version = version
        self.tagName = tagName
        self.releaseNotes = releaseNotes
        self.releasePageURL = releasePageURL
        self.zipAssetName = zipAssetName
        self.zipDownloadURL = zipDownloadURL
        self.checksumsURL = checksumsURL
    }
}

public enum ReleaseMetadataError: Error, LocalizedError, Equatable {
    case invalidVersionTag(String)
    case missingZipAsset

    public var errorDescription: String? {
        switch self {
        case .invalidVersionTag(let tag):
            return "リリースタグのバージョン形式を解釈できません (\(tag))"
        case .missingZipAsset:
            return "リリースに更新用 .zip ファイルが見つかりません"
        }
    }
}

public enum ReleaseMetadataParser {
    public static func evaluateUpdate(
        from payload: GitHubReleasePayload,
        currentVersion: SemanticVersion
    ) throws -> AvailableUpdate? {
        guard !payload.draft, !payload.prerelease else {
            return nil
        }

        guard let remoteVersion = SemanticVersion(parsing: payload.tagName) else {
            throw ReleaseMetadataError.invalidVersionTag(payload.tagName)
        }

        guard remoteVersion > currentVersion else {
            return nil
        }

        let zipAsset = payload.assets.first { asset in
            let lower = asset.name.lowercased()
            return lower.hasSuffix(".zip") && lower.contains("arm64")
        } ?? payload.assets.first { asset in
            asset.name.lowercased().hasSuffix(".zip")
        }

        guard let zipAsset else {
            throw ReleaseMetadataError.missingZipAsset
        }

        let checksumsAsset = payload.assets.first { asset in
            let lower = asset.name.lowercased()
            return lower == "sha256sums.txt" || lower.contains("sha256")
        }

        return AvailableUpdate(
            version: remoteVersion,
            tagName: payload.tagName,
            releaseNotes: payload.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            releasePageURL: payload.htmlURL,
            zipAssetName: zipAsset.name,
            zipDownloadURL: zipAsset.browserDownloadURL,
            checksumsURL: checksumsAsset?.browserDownloadURL
        )
    }

    public static func evaluateUpdate(
        from jsonData: Data,
        currentVersion: SemanticVersion
    ) throws -> AvailableUpdate? {
        let payload = try JSONDecoder().decode(GitHubReleasePayload.self, from: jsonData)
        return try evaluateUpdate(from: payload, currentVersion: currentVersion)
    }

    /// `shasum -a 256` 形式（`<hex>  <filename>` / `<hex> *<filename>`）から対象ファイルの SHA-256 HEX を抽出する
    public static func parseChecksum(from text: String, forAssetNamed fileName: String) -> String? {
        let targetName = (fileName as NSString).lastPathComponent
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            let pieces = line.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" })
            guard pieces.count == 2 else { continue }

            let hashCandidate = String(pieces[0]).lowercased()
            guard hashCandidate.count == 64,
                  hashCandidate.allSatisfy({ $0.isHexDigit }) else {
                continue
            }

            var pathToken = String(pieces[1]).trimmingCharacters(in: .whitespaces)
            if pathToken.hasPrefix("*") {
                pathToken.removeFirst()
            }
            if pathToken.hasPrefix("./") {
                pathToken.removeFirst(2)
            }
            let baseName = (pathToken as NSString).lastPathComponent
            if baseName == targetName {
                return hashCandidate
            }
        }
        return nil
    }

    public static func sha256Hex(forFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 256 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
