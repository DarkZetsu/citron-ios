import Foundation

/// Server configuration — mirrors Android ServerConfig.kt.
/// Point both to the same FastAPI instances the Android app uses.
enum ServerConfig {
    // ── Kaggle tunnel (2026-11-28) ────────────────────────────────────────
    static let API_BASE_URL = "https://disks-agree-halo-dive.trycloudflare.com/api"
    static let FINANCE_API_BASE_URL = "https://disks-agree-halo-dive.trycloudflare.com/api/v1/"

    /// Tunnel token (for authenticated endpoints, if needed).
    static let TUNNEL_TOKEN = "HEOGwy8SWDY4Lyfa2FMdECVd"

    static let DIAGNOSTIC_REPORT_PATH = "/reports"
    static let POLL_INTERVAL: TimeInterval = 3.0   // 3 seconds — same as Android POLL_INTERVAL_MS = 3_000

    static let HEARTBEAT_INTERVAL: TimeInterval = 3.0
    static let CONNECT_TIMEOUT: TimeInterval = 10.0
    static let READ_TIMEOUT: TimeInterval = 10.0
}
