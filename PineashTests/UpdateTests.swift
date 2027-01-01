@testable import Pineash
import Foundation
import Testing

struct UpdateTests {
    @Test(arguments: [
        ("1.10", "1.9", true),
        ("2.0", "2", false),
        ("2", "2.0.0", false),
        ("1.261223.19", "1.261223.9", true),
        ("1.0", "1.0.1", false),
        ("4.30", "4.30", false),
    ])
    func comparesVersionsNumerically(candidate: String, current: String, expected: Bool) {
        #expect(VersionComparison.isNewer(candidate, than: current) == expected)
    }

    @Test(arguments: [
        (nil, "1.0", InstallState.notInstalled),
        ("1.0", "1.0", .installed),
        ("1.0", "1.1", .outdated),
        ("2.0", "1.1", .installed),
    ])
    func tellsWhatIsLeftToDo(installed: String?, offered: String, expected: InstallState) {
        #expect(InstallState(installed: installed, offered: offered) == expected)
    }

    @Test func onlyTheNewestFinishedDownloadIsChecked() throws {
        let manifests = try [
            PackageManifest.sample(version: "1.9"),
            .sample(version: "1.10"),
            .sample(version: "1.11", completed: false),
            .sample(bundleID: "com.example.pinned", version: "1.0", externalVersionID: "42"),
            .sample(version: "1.2", account: "b@example.com"),
        ]
        let newest = UpdateCenter.newestDownloads(in: manifests)
        #expect(newest.map(\.package.software.version).sorted() == ["1.10", "1.2"])
    }

    @Test @MainActor func aNewVersionDoesNotMatchAnOldDownload() throws {
        let old = try PackageManifest.sample(bundleID: "com.example.match", version: "1.0")
        _ = Downloads.this.add(request: old)
        defer { Downloads.this.delete(request: old) }
        #expect(Downloads.this.downloadRequest(forArchive: .sample(bundleID: "com.example.match", version: "1.0")) == old)
        #expect(Downloads.this.downloadRequest(forArchive: .sample(bundleID: "com.example.match", version: "2.0")) == nil)
    }
}
