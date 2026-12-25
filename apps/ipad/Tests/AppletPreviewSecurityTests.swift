import SwiftUI
import XCTest
@preconcurrency import WebKit
@testable import Tapplet

final class AppletPreviewSecurityTests: XCTestCase {
    func testOfflineRuleListBlocksEveryLoadThenAllowsOnlyLocalSchemes() throws {
        let data = try XCTUnwrap(PreviewContentSecurity.encodedRules.data(using: .utf8))
        let rules = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        let blockTrigger = try XCTUnwrap(rules[0]["trigger"] as? [String: Any])
        let blockAction = try XCTUnwrap(rules[0]["action"] as? [String: Any])

        XCTAssertEqual(rules.count, 5)
        XCTAssertEqual(blockTrigger["url-filter"] as? String, ".*")
        XCTAssertEqual(blockAction["type"] as? String, "block")
        let localFilters = try rules.dropFirst().map { rule in
            let action = try XCTUnwrap(rule["action"] as? [String: Any])
            XCTAssertEqual(action["type"] as? String, "ignore-previous-rules")
            let trigger = try XCTUnwrap(rule["trigger"] as? [String: Any])
            return try XCTUnwrap(trigger["url-filter"] as? String)
        }
        XCTAssertEqual(Set(localFilters), Set(["^about:blank$", "^tapplet-preview://preview/", "^data:", "^blob:"]))
    }

    @MainActor
    func testOfflineRuleListCompilesAndBundledPreviewReachesReady() async throws {
        try await checkBundledPreview(takesSnapshot: false)
    }

    @MainActor
    func testEditorPreviewTakesOneSnapshotPerRevision() async throws {
        try await checkBundledPreview(takesSnapshot: true)
    }

    @MainActor
    private func checkBundledPreview(takesSnapshot: Bool) async throws {
        let storageDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: storageDirectory) }
        let store = TappletStore(
            storageDirectory: storageDirectory,
            bundle: Bundle(for: TappletStore.self)
        )
        let source = try XCTUnwrap(store.examples.first?.source)
        var loadState = PreviewLoadState.loading
        var presentableError: String?
        var snapshots: [Data] = []
        let ready = expectation(description: "Bundled preview reaches ready after offline rules install")
        let coordinator = AppletPreviewWebView.Coordinator(
            state: Binding(
                get: { loadState },
                set: {
                    loadState = $0
                    if $0 == .ready { ready.fulfill() }
                }
            ),
            presentableError: Binding(
                get: { presentableError },
                set: { presentableError = $0 }
            ),
            onSnapshot: takesSnapshot ? { snapshots.append($0) } : nil,
            assets: []
        )
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(
            coordinator.handler,
            forURLScheme: AssetSchemeHandler.scheme
        )
        let webView = SnapshotCountingWebView(
            frame: CGRect(x: 0, y: 0, width: 1024, height: 768),
            configuration: configuration
        )
        coordinator.view = webView
        webView.navigationDelegate = coordinator

        coordinator.installProtection(in: configuration.userContentController)
        coordinator.load(source)

        // The first web view in the test process cold-starts WebKit's helper
        // processes, which takes over 10 s on a slow CI runner.
        await fulfillment(of: [ready], timeout: 30)
        XCTAssertEqual(loadState, .ready)
        XCTAssertNil(presentableError)
        XCTAssertEqual(webView.snapshotCount, takesSnapshot ? 1 : 0)
        XCTAssertEqual(snapshots.count, takesSnapshot ? 1 : 0)
        coordinator.load(source)
        XCTAssertEqual(webView.snapshotCount, takesSnapshot ? 1 : 0, "Updating with the same revision must not take another snapshot")
        withExtendedLifetime(webView) {}
    }

    @MainActor
    func testDismissedProtectionFailureIsNotPresentedAgainForTheSameRevision() async throws {
        let storageDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: storageDirectory) }
        let store = TappletStore(
            storageDirectory: storageDirectory,
            bundle: Bundle(for: TappletStore.self)
        )
        let source = try XCTUnwrap(store.examples.first?.source)
        var loadState = PreviewLoadState.loading
        var presentableError: String?
        let failed = expectation(description: "Protection fails when its content controller is gone")
        failed.assertForOverFulfill = false
        let coordinator = AppletPreviewWebView.Coordinator(
            state: Binding(
                get: { loadState },
                set: {
                    loadState = $0
                    if case .failed = $0 { failed.fulfill() }
                }
            ),
            presentableError: Binding(
                get: { presentableError },
                set: { presentableError = $0 }
            ),
            onSnapshot: nil,
            assets: []
        )

        // The controller is released at once, so installing the rule list fails closed.
        coordinator.installProtection(in: WKUserContentController())
        coordinator.load(source)
        await fulfillment(of: [failed], timeout: 10)
        XCTAssertNotNil(presentableError)

        presentableError = nil // The teacher dismisses the alert, which updates the view.
        coordinator.load(source)

        XCTAssertNil(presentableError, "A dismissed preview error must not reappear for the same revision")
        if case .failed = loadState {} else { XCTFail("The preview must stay blocked") }
    }

    func testProtectionReadinessFailsClosedUntilRuleListIsInstalled() {
        XCTAssertFalse(PreviewProtectionReadiness.compiling.permitsLoading)
        XCTAssertTrue(PreviewProtectionReadiness.installed.permitsLoading)
        XCTAssertFalse(PreviewProtectionReadiness.failed("compile failed").permitsLoading)
    }

    @MainActor
    func testNavigationPolicyOnlyAllowsInitialManagedMainFrameNavigation() throws {
        let managed = try XCTUnwrap(URL(string: "tapplet-preview://preview/"))
        let external = try XCTUnwrap(URL(string: "https://example.com/collect"))

        XCTAssertTrue(PreviewContentSecurity.allowsNavigation(to: managed, isMainFrame: true, isFormSubmission: false))
        XCTAssertTrue(PreviewContentSecurity.allowsNavigation(to: URL(string: "about:blank"), isMainFrame: true, isFormSubmission: false))
        XCTAssertFalse(PreviewContentSecurity.allowsNavigation(to: external, isMainFrame: true, isFormSubmission: false))
        XCTAssertFalse(PreviewContentSecurity.allowsNavigation(to: URL(string: "tapplet-preview://other/"), isMainFrame: true, isFormSubmission: false))
        XCTAssertFalse(PreviewContentSecurity.allowsNavigation(to: managed, isMainFrame: false, isFormSubmission: false))
        XCTAssertFalse(PreviewContentSecurity.allowsNavigation(to: managed, isMainFrame: true, isFormSubmission: true))
        XCTAssertFalse(PreviewContentSecurity.allowsNavigation(to: nil, isMainFrame: true, isFormSubmission: false))
    }

    @MainActor
    func testPreviewReloadsWhenWebKitEndsItsProcessDuringARevision() async throws {
        let store = TappletStore(
            storageDirectory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString),
            bundle: Bundle(for: TappletStore.self)
        )
        let first = try XCTUnwrap(store.examples.first?.source)
        var second = first
        second.revision.id = "process-ended-r2"
        second.html = "<!doctype html><html><body><h1>Second revision</h1></body></html>"
        var loadState = PreviewLoadState.loading
        var ready: XCTestExpectation? = expectation(description: "First revision is ready")
        let coordinator = AppletPreviewWebView.Coordinator(
            state: Binding(get: { loadState }, set: {
                loadState = $0
                if $0 == .ready { ready?.fulfill(); ready = nil }
            }),
            presentableError: .constant(nil),
            onSnapshot: nil,
            assets: []
        )
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(coordinator.handler, forURLScheme: AssetSchemeHandler.scheme)
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1024, height: 768), configuration: configuration)
        coordinator.view = webView
        webView.navigationDelegate = coordinator
        coordinator.installProtection(in: configuration.userContentController)
        coordinator.load(first)
        await fulfillment(of: [try XCTUnwrap(ready)], timeout: 30)

        // Under memory pressure WebKit ends the content process without
        // calling didFail; the preview must not stay loading.
        let reloaded = expectation(description: "Second revision is ready after the process ends")
        ready = reloaded
        coordinator.load(second)
        webView.perform(NSSelectorFromString("_killWebContentProcess"))
        await fulfillment(of: [reloaded], timeout: 30)
        let text = try await webView.evaluateJavaScript("document.body.innerText") as? String
        XCTAssertEqual(text?.trimmingCharacters(in: .whitespacesAndNewlines), "Second revision")
    }
}

@MainActor
private final class SnapshotCountingWebView: WKWebView {
    private(set) var snapshotCount = 0

    override func takeSnapshot(
        with snapshotConfiguration: WKSnapshotConfiguration?,
        completionHandler: @escaping @MainActor @Sendable (UIImage?, (any Error)?) -> Void
    ) {
        snapshotCount += 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        completionHandler(image, nil)
    }
}
