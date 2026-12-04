import Foundation
import Testing
@testable import Emebal

@MainActor
@Suite("UpdateChecker")
struct UpdateCheckerTests {
    @Test func comparesVersions() {
        #expect(UpdateChecker.isNewer("0.8.0", than: "0.7.0"))
        #expect(UpdateChecker.isNewer("0.10.0", than: "0.9.1"))
        #expect(UpdateChecker.isNewer("1.0", than: "0.99.9"))
        #expect(UpdateChecker.isNewer("0.7.1", than: "0.7"))
        #expect(!UpdateChecker.isNewer("0.7.0", than: "0.7.0"))
        #expect(!UpdateChecker.isNewer("0.7", than: "0.7.0"))
        #expect(!UpdateChecker.isNewer("0.6.9", than: "0.7.0"))
        // Running from the source: never offer an update.
        #expect(!UpdateChecker.isNewer("0.8.0", than: "dev"))
        #expect(!UpdateChecker.isNewer("garbage", than: "0.7.0"))
    }

    @Test func readsGitHubsAnswer() throws {
        let data = Data(#"{"tag_name": "v0.8.0", "html_url": "https://github.com/ArnaudDerosin/emebal/releases/tag/v0.8.0", "name": "0.8.0"}"#.utf8)
        let release = try UpdateChecker.release(from: data)
        #expect(release.version == "0.8.0")
        #expect(release.url.absoluteString == "https://github.com/ArnaudDerosin/emebal/releases/tag/v0.8.0")
    }

    @Test func opensOnlyGitHubPages() {
        let data = Data(#"{"tag_name": "v9.9.9", "html_url": "https://example.com/emebal.zip"}"#.utf8)
        #expect(throws: (any Error).self) { try UpdateChecker.release(from: data) }
    }
}

@Suite("Release notes")
struct ReleaseNotesTests {
    @Test func readsTheChangelogsMarkdown() {
        let notes = """
        ### Added

        - **Updates:** once a day, Emebal asks GitHub
          whether a newer version is out.
        - Text Size shows each size.

        ### Fixed

        - Chinese is no longer shown twice.

        ### Install

        Download **Emebal-0.8.0.zip** below.
        """
        #expect(ReleaseNotes.blocks(of: notes) == [
            .title("Added"),
            .item("**Updates:** once a day, Emebal asks GitHub whether a newer version is out."),
            .item("Text Size shows each size."),
            .title("Fixed"),
            .item("Chinese is no longer shown twice."),
        ])
    }
}
