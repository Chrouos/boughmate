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
        try await checksAgainWhenSettingsAppears(installed: installed, commit: commit)
        print("PASS update check follows the default branch for source builds and Releases for the app, and checks again when due")
    }

    /// Settings asks on every appearance: a fresh result is kept, a failure or an hour-old result is
    /// checked again, and what is on screen stays until the new answer.
    @MainActor
    private static func checksAgainWhenSettingsAppears(installed: String, commit: String) async throws {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var clock = Date(timeIntervalSince1970: 1_000_000)
        var checks = 0
        var offline = true
        var status = "identical"
        var whileFetching: (() async -> Void)?
        var setup: AppSetup!
        setup = AppSetup(defaults: defaults, buildRevision: installed, fetch: { @MainActor url in
            guard url.path.hasSuffix("/commits") else { return Data("{\"status\":\"\(status)\"}".utf8) }
            checks += 1
            await whileFetching?()
            if offline { throw URLError(.notConnectedToInternet) }
            return Data(commit.utf8)
        }, now: { clock })
        func shown() -> String {
            switch setup.updateCheck {
            case .idle: "idle"
            case .checking: "checking"
            case .failed: "failed"
            case .finished(let result): "\(result.comparison)"
            }
        }
        var seen = ""
        whileFetching = { seen = shown() }

        await setup.checkForUpdates(onlyIfNeeded: true)
        precondition(checks == 1 && seen == "checking" && shown() == "failed", "the first check shows progress")
        offline = false
        await setup.checkForUpdates(onlyIfNeeded: true)
        precondition(checks == 2 && seen == "failed" && shown() == "current", "a failure is checked again")

        clock += 3600
        await setup.checkForUpdates(onlyIfNeeded: true)
        precondition(checks == 2, "a result up to an hour old is kept")
        clock += 1
        offline = true
        await setup.checkForUpdates(onlyIfNeeded: true)
        precondition(checks == 3 && seen == "current" && shown() == "current", "a failed recheck keeps the old result")
        offline = false
        status = "ahead"
        await setup.checkForUpdates(onlyIfNeeded: true)
        precondition(checks == 4 && seen == "current" && shown() == "updateAvailable", "an old result is replaced in place")

        // The button always checks, and pressing it during a quiet recheck shows progress without a second request.
        await setup.checkForUpdates()
        precondition(checks == 5 && seen == "checking" && shown() == "updateAvailable")
        clock += 3601
        whileFetching = {
            await setup.checkForUpdates()
            seen = shown()
        }
        await setup.checkForUpdates(onlyIfNeeded: true)
        precondition(checks == 6 && seen == "checking" && shown() == "updateAvailable")
        offline = true
        whileFetching = nil
        await setup.checkForUpdates()
        precondition(shown() == "failed", "a check the person asked for says that it failed")
    }
}
