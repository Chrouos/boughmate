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
        precondition(unknown.comparison == .unknown && unknown.latest.label == String(latest.prefix(7)))

        enum FetchFailure: Error { case unavailable }
        let missingComparison = try await UpdateChecker.check(currentRevision: installed) { url in
            if url.path.hasSuffix("/commits") { return Data(commit.utf8) }
            throw FetchFailure.unavailable
        }
        precondition(missingComparison.comparison == .unknown)

        // A downloaded app follows Releases: drafts are skipped, the ZIP for this Mac is offered,
        // and the build's commit is compared with the release tag.
        let releases = """
        [{"tag_name":"v0.4.0-preview.1","name":"Draft","html_url":"https://github.com/Chrouos/boughmate/releases/tag/draft",
          "published_at":null,"draft":true,"assets":[]},
         {"tag_name":"v0.3.0-preview.1","name":"Boughmate v0.3.0-preview.1",
          "html_url":"https://github.com/Chrouos/boughmate/releases/tag/v0.3.0-preview.1",
          "published_at":"2026-12-12T08:00:00Z","draft":false,
          "assets":[{"name":"Boughmate-0.3.0-preview.1-macOS-x86_64.zip","browser_download_url":"https://example.com/intel.zip"},
                    {"name":"Boughmate-0.3.0-preview.1-macOS-arm64.zip","browser_download_url":"https://example.com/arm.zip"}]}]
        """
        let release = try await UpdateChecker.check(currentRevision: installed, channel: .release(architecture: "arm64")) { url in
            if url.path.hasSuffix("/releases") { return Data(releases.utf8) }
            precondition(url.path.hasSuffix("/compare/\(installed)...v0.3.0-preview.1"), "compares with the tag")
            return Data(#"{"status":"ahead"}"#.utf8)
        }
        precondition(release.comparison == .updateAvailable && release.latest.label == "v0.3.0-preview.1")
        precondition(release.latest.downloadURL?.absoluteString == "https://example.com/arm.zip")
        precondition(release.latest.title == "Boughmate v0.3.0-preview.1")
        let sameRelease = try await UpdateChecker.check(currentRevision: installed, channel: .release(architecture: "arm64")) { url in
            if url.path.hasSuffix("/releases") { return Data(releases.utf8) }
            return Data(#"{"status":"identical"}"#.utf8)
        }
        precondition(sameRelease.comparison == .current, "a build of the released commit is up to date")
        precondition(UpdateChecker.Comparison.updateAvailable.title(for: .release(architecture: "arm64")) == "有新版本可以下載")
        print("PASS update check follows the default branch for source builds and Releases for the app")
    }
}
