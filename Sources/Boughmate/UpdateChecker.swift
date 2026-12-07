import Foundation

enum UpdateChecker {
    enum Comparison {
        case current, updateAvailable, currentContainsLatest, different, unknown

        var title: String {
            switch self {
            case .current: "建置基準已是最新"
            case .updateAvailable: "有可用更新"
            case .currentContainsLatest: "目前建置已包含最新提交"
            case .different: "目前建置與主分支已分岔"
            case .unknown: "已找到最新提交，無法比對目前建置"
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

    struct Result {
        let latest: Commit
        let comparison: Comparison
    }

    struct Commit: Decodable {
        let sha: String
        private let commit: Details

        private struct Details: Decodable {
            let message: String
            let committer: Committer
        }

        private struct Committer: Decodable {
            let date: Date
        }

        var title: String {
            commit.message.split(whereSeparator: \.isNewline).first.map(String.init) ?? String(sha.prefix(7))
        }

        var date: Date { commit.committer.date }

        var webURL: URL {
            UpdateChecker.repositoryURL.appendingPathComponent("commit").appendingPathComponent(sha)
        }
    }

    private struct CommitComparison: Decodable {
        let status: String
    }

    private static let repositoryURL = URL(string: "https://github.com/Chrouos/boughmate")!
    private static let apiURL = URL(string: "https://api.github.com/repos/Chrouos/boughmate")!
    private static let latestURL = URL(string: "https://api.github.com/repos/Chrouos/boughmate/commits?per_page=1")!

    static func check(currentRevision: String?, fetch: (URL) async throws -> Data = download) async throws -> Result {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let latestCommits = try await fetch(latestURL)
        guard let latest = try decoder.decode([Commit].self, from: latestCommits).first,
              isRevision(latest.sha) else { throw URLError(.cannotParseResponse) }
        guard let currentRevision, isRevision(currentRevision) else {
            return Result(latest: latest, comparison: .unknown)
        }
        guard currentRevision != latest.sha else { return Result(latest: latest, comparison: .current) }

        let compareURL = apiURL.appendingPathComponent("compare")
            .appendingPathComponent("\(currentRevision)...\(latest.sha)")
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
        return Result(latest: latest, comparison: comparison)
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
