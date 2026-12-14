import UmamiCrashes
import XCTest
@testable import Umami

final class DeploymentTests: XCTestCase {
    func testRefusalGrantAndAccountChangeWithMinimalMemoryBuffer() throws {
        defer {
            MockURLProtocol.handler = nil
            MockURLProtocol.lastBody = nil
            MockURLProtocol.lastRequest = nil
            CrashWatcher.paused = false
        }
        let config = Configuration(websiteId: "test", host: "app", baseURL: URL(string: "https://x.test")!,
                                   flushInterval: 3600, maxQueueSize: 10, batchSize: 10,
                                   includeDeviceMetadata: false)
        let queue = EventQueue(fileURL: nil, maxSize: 10)
        let client = UmamiClient(config: config, deviceInfo: .omitted, visitorId: VisitorID(), queue: queue,
                                 uploader: NetworkUploader(session: MockURLProtocol.session()),
                                 defaults: UserDefaults(suiteName: "test.\(UUID())")!, reportCrashes: false)
        client.start(enabledAtLaunch: false)
        client.track("refused")
        client.flush()
        client.drainForTesting()
        XCTAssertTrue(queue.count == 0)
        XCTAssertNil(MockURLProtocol.lastRequest)
        client.setEnabled(true)
        client.setVisitorID("first")
        client.track("private")
        client.setEnabled(false)
        client.setVisitorID("second")
        client.setEnabled(true)
        client.track("allowed", ["platform": "iOS", "app_version": "1"])
        let exp = expectation(description: "only the consented request")
        MockURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data())
        }
        client.onUploadFinished = { _ in exp.fulfill() }
        client.flush()
        wait(for: [exp], timeout: 2)
        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertFalse(request.httpShouldHandleCookies)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept-Language"), "*")
        let data = try XCTUnwrap(MockURLProtocol.lastBody)
        let batch = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertEqual(batch.count, 1)
        let event = try XCTUnwrap(batch.first?["payload"] as? [String: Any])
        XCTAssertEqual(event["name"] as? String, "allowed")
        XCTAssertNotNil(UUID(uuidString: event["id"] as? String ?? ""))
        XCTAssertEqual(event["data"] as? [String: String], ["platform": "iOS", "app_version": "1"])
    }
}
