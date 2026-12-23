import XCTest

final class PrivacyManifestTests: XCTestCase {
    /// The app adds what its own configuration sends. A type declared here would show in every app's privacy report.
    func testManifestDeclaresOnlyWhatEachConfigurationSends() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/UmamiCore/PrivacyInfo.xcprivacy")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        let types = try XCTUnwrap((plist as? [String: Any])?["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        XCTAssertEqual(types.compactMap { $0["NSPrivacyCollectedDataType"] as? String },
                       ["NSPrivacyCollectedDataTypeProductInteraction"])
        XCTAssertEqual(types.first?["NSPrivacyCollectedDataTypeLinked"] as? Bool, false)
    }
}
