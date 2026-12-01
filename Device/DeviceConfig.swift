import Foundation
import UIKit

/// Device identity — mirrors Android DeviceConfig.kt.
/// Persists a stable UUID in UserDefaults, registers it with the server once.
enum DeviceConfig {
    private static let DEVICE_ID_KEY = "citron.device.uuid"
    private static let DEVICE_NAME_KEY = "citron.device.name"

    /// Stable per-install UUID (persisted across launches).
    static var deviceId: String {
        if let existing = UserDefaults.standard.string(forKey: DEVICE_ID_KEY), !existing.isEmpty {
            return existing
        }
        let newId = UUID().uuidString
        UserDefaults.standard.set(newId, forKey: DEVICE_ID_KEY)
        UserDefaults.standard.synchronize()
        return newId
    }

    /// Human-readable device name (e.g. "iPhone 13").
    static var deviceName: String {
        if let saved = UserDefaults.standard.string(forKey: DEVICE_NAME_KEY), !saved.isEmpty {
            return saved
        }
        let name = UIDevice.current.name
        UserDefaults.standard.set(name, forKey: DEVICE_NAME_KEY)
        UserDefaults.standard.synchronize()
        return name
    }

    /// Register the device with the server once. Blocking call.
    /// Mirrors DeviceConfig.registerWithServer(): POST {API_BASE_URL}/register
    /// with body {"device_id", "device_name"}.
    @discardableResult
    static func registerWithServer(completed: @escaping (Bool) -> Void) {
        let id = deviceId
        let name = deviceName
        DispatchQueue.global(qos: .utility).async {
            var registered = false
            let url = URL(string: "\(ServerConfig.API_BASE_URL.trimmingCharacters(in: .whitespacesAndNewlines))/register")!
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = ServerConfig.CONNECT_TIMEOUT
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            let body: [String: String] = ["device_id": id, "device_name": name]
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
            do {
                let (_, resp) = try URLSession.shared.data(for: req)
                registered = (200...299).contains((resp as? HTTPURLResponse)?.statusCode ?? 0)
            } catch {
                registered = false
            }
            DispatchQueue.main.async { completed(registered) }
        }
    }

    /// Fire-and-forget registration for the command-polling service.
    static func ensureRegistered() {
        registerWithServer() { _ in }
    }
}
