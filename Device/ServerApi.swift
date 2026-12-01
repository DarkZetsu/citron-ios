import Foundation
import UIKit

/// Server API — mirrors Android ServerApi.kt.
/// Submits diagnostic reports to {API_BASE_URL}/reports.
enum ServerApi {
    static let app = "citron-ios"
    static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    static let osVersion = UIDevice.current.systemVersion

    /// Submit a diagnostic report. Mirrors submitDiagnosticReport():
    /// POST {API_BASE_URL}/reports with JSON {app, appVersion, androidVersion, sdk, device, events}
    static func submitDiagnosticReport(events: [[String: Any]]) {
        Task.detached {
            let payload: [String: Any] = [
                "app": app,
                "appVersion": appVersion,
                "androidVersion": UIDevice.current.systemName,   // field name kept for server compatibility
                "sdk": UIDevice.current.systemVersion,
                "device": DeviceConfig.deviceName,
                "events": events
            ]

            var req = URLRequest(url: URL(string: "\(ServerConfig.API_BASE_URL.trimmingCharacters(in: .whitespacesAndNewlines))\(ServerConfig.DIAGNOSTIC_REPORT_PATH)")!)
            req.httpMethod = "POST"
            req.timeoutInterval = ServerConfig.CONNECT_TIMEOUT
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

            do {
                let (_, resp) = try await URLSession.shared.data(for: req)
                NSLog("[ServerApi] diagnostic report → HTTP %d", (resp as? HTTPURLResponse)?.statusCode ?? 0)
            } catch {
                NSLog("[ServerApi] diagnostic report failed: %@", error.localizedDescription)
            }
        }
    }
}
