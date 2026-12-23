import XCTest
@testable import UmamiCore

final class LocalCoreTests: XCTestCase {
    func testDisposableCore() throws {
        let env = ProcessInfo.processInfo.environment
        guard let raw = env["UMAMI_TEST_PORT"], let port = UInt16(raw), port != 0,
              let site = env["UMAMI_TEST_SITE"], let uuid = UUID(uuidString: site) else {
            throw XCTSkip("Use scripts/test-ingestion.sh")
        }
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)"))
        var policy = Configuration(websiteID: uuid, hostname: "app.test", baseURL: url)
        policy.delivery = .loopback
        policy.omitLocation = true
        policy.events = ["sample": [:]]
        policy.screens = ["/core"]
        let client = AnalyticsClient(policy)
        XCTAssertFalse(client.track("sample"))
        client.updateConsent(.usage)
        client.screen("/core")
        client.track("sample")
        client.flush()
        let sent = NSPredicate { _, _ in client.isIdle }
        wait(for: [XCTNSPredicateExpectation(predicate: sent, object: nil)], timeout: 12)
        client.updateConsent(.denied)
    }
}
