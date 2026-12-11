import Foundation

/// Compares this copy with GitHub. A source build follows the default branch; a downloaded app
/// follows Releases, since a newer commit means nothing to someone who can only install a ZIP.
enum UpdateChecker {
    enum Channel: Equatable {
        case source
        /// A packaged app; `architecture` picks the matching ZIP, such as `arm64`.
        case release(architecture: String)

        /// The packaged app runs from a `.app` bundle; a source build runs bare from `.build/`.
        static var current: Channel {
            Bundle.main.bundleURL.pathExtension == "app" ? .release(architecture: machineArchitecture) : .source
        }

        private static var machineArchitecture: String {
            #if arch(arm64)
            "arm64"
            #else
            "x86_64"
            #endif
        }
    }

    enum Comparison {
        case current, updateAvailable, currentContainsLatest, different, unknown

        func title(for channel: Channel) -> String {
            switch (self, channel) {
            case (.current, .source): "建置基準已是最新"
            case (.current, .release): "已是最新版本"
            case (.updateAvailable, .source): "有可用更新"
            case (.updateAvailable, .release): "有新版本可以下載"
            case (.currentContainsLatest, .source): "目前建置已包含最新提交"
            case (.currentContainsLatest, .release): "目前的版本比最新發行版還新"
            case (.different, .source): "目前建置與主分支已分岔"
            case (.different, .release): "目前的版本不在發行版的歷史上"
            case (.unknown, .source): "已找到最新提交，無法比對目前建置"
            case (.unknown, .release): "已找到最新版本，無法比對目前的版本"
            }
        }
    }

    enum State {
        case idle, checking, finished(Result), failed

        var isChecking: Bool {
            if case .checking = self { return true }
            return false
        }
    }

    /// The newest commit or release, in the form Settings shows either one.
    struct Latest {
        let title: String
        /// The short commit or the release tag.
        let label: String
        let date: Date
        let pageURL: URL
        /// The ZIP for this Mac, when the release has one.
        let downloadURL: URL?
        /// What compare/ takes to find it: a commit or a tag.
        fileprivate let reference: String
    }

    struct Result {
        let channel: Channel
        let latest: Latest
        let comparison: Comparison
    }

    private struct Commit: Decodable {
        let sha: String
        let commit: Details

        struct Details: Decodable {
            let message: String
            let committer: Committer
        }

        struct Committer: Decodable {
            let date: Date
        }
    }

    private struct Release: Decodable {
        let tag_name: String
        let name: String?
        let html_url: URL
        let published_at: Date?
        let draft: Bool
        let assets: [Asset]

        struct Asset: Decodable {
            let name: String
            let browser_download_url: URL
        }
    }

    private struct CommitComparison: Decodable {
        let status: String
    }

    private static let repositoryURL = URL(string: "https://github.com/Chrouos/boughmate")!
    private static let apiURL = URL(string: "https://api.github.com/repos/Chrouos/boughmate")!
    private static let latestURL = URL(string: "https://api.github.com/repos/Chrouos/boughmate/commits?per_page=1")!
    /// Newest first, pre-releases included: every release so far is a preview.
    private static let releasesURL = URL(string: "https://api.github.com/repos/Chrouos/boughmate/releases?per_page=5")!

    static func check(currentRevision: String?, channel: Channel = .source,
                      fetch: (URL) async throws -> Data = download) async throws -> Result {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let found: Latest
        switch channel {
        case .source: found = try await latestCommit(fetch: fetch, decoder: decoder)
        case .release(let architecture):
            found = try await latestRelease(architecture: architecture, fetch: fetch, decoder: decoder)
        }
        guard let currentRevision, isRevision(currentRevision) else {
            return Result(channel: channel, latest: found, comparison: .unknown)
        }
        guard currentRevision != found.reference else {
            return Result(channel: channel, latest: found, comparison: .current)
        }

        let compareURL = apiURL.appendingPathComponent("compare")
            .appendingPathComponent("\(currentRevision)...\(found.reference)")
        let comparison: Comparison
        do {
            let data = try await fetch(compareURL)
            switch try decoder.decode(CommitComparison.self, from: data).status {
            case "ahead": comparison = .updateAvailable
            case "behind": comparison = .currentContainsLatest
            case "diverged": comparison = .different
            case "identical": comparison = .current
            default: comparison = .unknown
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            comparison = .unknown
        }
        return Result(channel: channel, latest: found, comparison: comparison)
    }

    private static func latestCommit(fetch: (URL) async throws -> Data, decoder: JSONDecoder) async throws -> Latest {
        guard let commit = try decoder.decode([Commit].self, from: try await fetch(latestURL)).first,
              isRevision(commit.sha) else { throw URLError(.cannotParseResponse) }
        let title = commit.commit.message.split(whereSeparator: \.isNewline).first.map(String.init)
            ?? String(commit.sha.prefix(7))
        return Latest(title: title, label: String(commit.sha.prefix(7)), date: commit.commit.committer.date,
                      pageURL: repositoryURL.appendingPathComponent("commit").appendingPathComponent(commit.sha),
                      downloadURL: nil, reference: commit.sha)
    }

    private static func latestRelease(architecture: String, fetch: (URL) async throws -> Data,
                                      decoder: JSONDecoder) async throws -> Latest {
        guard let release = try decoder.decode([Release].self, from: try await fetch(releasesURL))
            .first(where: { !$0.draft }) else { throw URLError(.cannotParseResponse) }
        let zip = release.assets.first { $0.name.hasSuffix("-macOS-\(architecture).zip") }
        return Latest(title: release.name ?? release.tag_name, label: release.tag_name,
                      date: release.published_at ?? .now, pageURL: release.html_url,
                      downloadURL: zip?.browser_download_url, reference: release.tag_name)
    }

    private static func isRevision(_ revision: String) -> Bool {
        revision.utf8.count == 40 && revision.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private static func download(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Boughmate", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
