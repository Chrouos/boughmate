import Foundation

@main
enum UpdateCheck {
    static func main() async throws {
        let latest = String(repeating: "a", count: 40)
        let installed = String(repeating: "b", count: 40)
        let commit = """
        [{"sha":"\(latest)","commit":{"message":"Latest change\\n\\nDetails","committer":{"date":"2026-12-07T12:00:00Z"}}}]
        """
        let current = try await UpdateChecker.check(currentRevision: latest) { url in
            precondition(url.path == "/repos/Chrouos/boughmate/commits")
            precondition(url.query == "per_page=1")
            return Data(commit.utf8)
        }
        precondition(current.comparison == .current)
        precondition(current.latest.title == "Latest change")

        for (status, expected) in [("ahead", UpdateChecker.Comparison.updateAvailable),
                                   ("behind", .currentContainsLatest), ("diverged", .different)] {
            let result = try await UpdateChecker.check(currentRevision: installed) { url in
                if url.path.hasSuffix("/commits") { return Data(commit.utf8) }
                precondition(url.path.hasSuffix("/compare/\(installed)...\(latest)"))
                return Data("{\"status\":\"\(status)\"}".utf8)
            }
            precondition(result.comparison == expected)
        }

        let unknown = try await UpdateChecker.check(currentRevision: nil) { url in
            precondition(url.path.hasSuffix("/commits"))
            return Data(commit.utf8)
        }
        precondition(unknown.comparison == .unknown && unknown.latest.sha == latest)

        enum FetchFailure: Error { case unavailable }
        let missingComparison = try await UpdateChecker.check(currentRevision: installed) { url in
            if url.path.hasSuffix("/commits") { return Data(commit.utf8) }
            throw FetchFailure.unavailable
        }
        precondition(missingComparison.comparison == .unknown)
        print("PASS update check uses the default branch and compares source build revisions")
    }
}
