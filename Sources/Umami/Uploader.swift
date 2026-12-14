import Foundation
import os

enum UploadResult: Equatable {
    case delivered, retry, rejected

    static func classify(_ status: Int) -> Self {
        switch status {
        case 200...299: return .delivered
        case 408, 425, 429, 500...599: return .retry
        case 400, 413, 422: return .rejected
        default: return .retry
        }
    }
}

protocol EventUploader {
    /// Returns a closure that cancels the upload, used when consent is withdrawn.
    @discardableResult
    func send(_ payloads: [UmamiPayload], to baseURL: URL, userAgent: String,
              completion: @escaping (UploadResult) -> Void) -> () -> Void
}

struct NetworkUploader: EventUploader {
    let session: URLSession
    private let log = Logger(subsystem: "com.hjerpbakk.umami", category: "uploader")

    @discardableResult
    func send(_ payloads: [UmamiPayload], to baseURL: URL, userAgent: String,
              completion: @escaping (UploadResult) -> Void) -> () -> Void {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/batch"))
        request.httpMethod = "POST"
        // Never attach cookies from the host app to analytics requests.
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if payloads.first?.payload.language == nil {
            // Prevent URLSession from supplying the user's preferred languages.
            request.setValue("*", forHTTPHeaderField: "Accept-Language")
        }
        do {
            request.httpBody = try JSONEncoder().encode(payloads)
        } catch {
            log.debug("encode failed: \(String(describing: error), privacy: .public)")
            completion(.rejected)
            return {}
        }
        let task = session.dataTask(with: request) { _, response, error in
            if let error {
                self.log.debug("send failed: \(String(describing: error), privacy: .public)")
                completion(.retry)
                return
            }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            completion(.classify(code))
        }
        task.resume()
        return task.cancel
    }
}
