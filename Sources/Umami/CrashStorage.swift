import Foundation
import UmamiCrashes

extension CrashMarkerStore {
    static func defaultFileURL(createDirectory: Bool = true) -> URL {
        EventQueue.defaultFileURL(createDirectory: createDirectory).deletingLastPathComponent()
            .appendingPathComponent("crash-marker")
    }
}
