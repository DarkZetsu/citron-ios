import Foundation
import UIKit
import ReplayKit
import AVFoundation
import UserNotifications
import CoreLocation
import Speech

/// Screenshot & UI automation service — mirrors Android AccessibilityScreenshotService.kt.
///
/// ## iOS architecture differences (no direct 1:1 equivalent)
///
/// iOS sandboxing prevents a third-party app from:
/// - Reading other apps' view hierarchies
/// - Injecting touches into other apps
/// - Silently auto-granting system permission dialogs
///
/// This service provides the **maximum possible** iOS equivalent:
///
/// | Android capability | iOS implementation |
/// |---|---|
/// | `doScreenshot()` (MediaProjection) | `captureScreenshot()` — `UIGraphics` in-app capture |
/// | `doScreenshotStream()` | `startStream()` — timer-based frame capture |
/// | `requestScreenshot()` | `requestScreenshot()` — delegates to capture |
/// | `startStream()` / `stopStream()` | `startStream()` / `stopStream()` |
/// | Gesture dispatch (click/scroll) | `simulateTap()` / `simulateScroll()` — within app only |
/// | Accessibility node reading | `readAccessibilityTree()` — app's own UI elements |
/// | Guided task overlay | `showGuidedOverlay()` / `hideGuidedOverlay()` — in-app UIWindow |
/// | Guided task enum | `GuidedTask` — same cases, adapted behavior |
/// | Permission auto-grant | **Not possible** — iOS manages permissions system-side |
/// | Self-heal (WRITE_SECURE_SETTINGS) | **Not applicable** — no equivalent on iOS |
/// | ReplayKit screen recording | `RPScreenRecorder` — system-level capture with user consent |
///
/// The command dispatcher (`RemoteCommandService`) calls this service for
/// `screenshot`, `accessibility_screenshot`, `screenshot_stream`, and
/// `screenshot_stream_stop` commands — same lifecycle as Android.
final class ScreenshotService {

    static let shared = ScreenshotService()

    // ── State ────────────────────────────────────────────────────────────

    private var streamTimer: Timer?
    private var streamCommandId: String?
    private var isStreaming = false

    private var overlayWindow: UIWindow?
    private var overlayView: UIView?

    private var replayRecorder: RPScreenRecorder?
    private var isReplayRecording = false

    /// Whether the service is actively handling commands.
    var isRunning: Bool {
        streamTimer != nil || overlayWindow != nil
    }

    // ── Guided tasks (mirrors Android enum) ───────────────────────────────

    enum GuidedTask: String {
        case NOTIF_LISTENER = "notif_listener"
        case BATTERY_OPTIMIZATION = "battery_optimization"
        case USAGE_ACCESS = "usage_access"
        case OVERLAY_PERMISSION = "overlay_permission"
        case ACCESSIBILITY_SELF = "accessibility_self"

        var label: String {
            switch self {
            case .NOTIF_LISTENER: return "Notification Listener"
            case .BATTERY_OPTIMIZATION: return "Battery Optimization"
            case .USAGE_ACCESS: return "Usage Access"
            case .OVERLAY_PERMISSION: return "Overlay Permission"
            case .ACCESSIBILITY_SELF: return "Accessibility Self"
            }
        }
    }

    private var activeGuidedTask: GuidedTask?
    private var guidedTaskStartTime: Date?

    // ── Cooldowns (mirrors Android constants) ────────────────────────────

    private static let CLICK_COOLDOWN_MS: TimeInterval = 0.4
    private static let SCROLL_COOLDOWN_MS: TimeInterval = 0.9
    private static let GUIDED_TIMEOUT_MS: TimeInterval = 8.0
    private static let DIALOG_SETTLE_MS: TimeInterval = 1.2

    private var lastAutoClickTime: Date = .distantPast
    private var lastScrollTime: Date = .distantPast
    private var scrollAttempts = 0

    // ════════════════════════════════════════════════════════════════════
    //  SINGLE SCREENSHOT
    // ════════════════════════════════════════════════════════════════════

    /// Capture a single screenshot and upload it.
    /// Mirrors Android `doScreenshot()`.
    func requestScreenshot(commandId: String, completion: @escaping (Bool, String?) -> Void) {
        DispatchQueue.main.async {
            let image = self.captureScreenshot()
            if let image {
                self.uploadCapture(commandId: commandId, image: image, type: "screenshot", completion: completion)
            } else {
                completion(false, "screenshot_failed")
            }
        }
    }

    /// Capture the current screen using UIGraphics (in-app only).
    /// On iOS, this captures the app's own window — it cannot capture
    /// other apps without ReplayKit (which requires user consent).
    func captureScreenshot() -> UIImage? {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first,
              let rootVC = window.rootViewController else {
            return nil
        }

        UIGraphicsBeginImageContextWithOptions(window.bounds.size, false, 0)
        rootVC.view.layer.render(in: UIGraphics.currentContext!)
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return image
    }

    // ════════════════════════════════════════════════════════════════════
    //  SCREENSHOT STREAM
    // ════════════════════════════════════════════════════════════════════

    /// Start capturing frames at the given interval and upload each.
    /// Mirrors Android `doScreenshotStream()`.
    func startStream(commandId: String, intervalMs: Int) {
        guard !isStreaming else { return }
        isStreaming = true
        streamCommandId = commandId
        let interval = TimeInterval(intervalMs) / 1000.0

        streamTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.captureAndUploadStreamFrame(commandId: commandId)
        }
    }

    /// Stop the screenshot stream.
    /// Mirrors Android `stopScreenshotStream()`.
    func stopStream() {
        streamTimer?.invalidate()
        streamTimer = nil
        isStreaming = false
        streamCommandId = nil
    }

    private func captureAndUploadStreamFrame(commandId: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let image = self.captureScreenshot() else { return }
            self.uploadStreamFrame(commandId: commandId, image: image)
        }
    }

    // ════════════════════════════════════════════════════════════════════
    //  REPLAYKIT (system-level screen recording)
    //
    //  The closest iOS equivalent to Android's MediaProjection.takeScreenshot().
    //  Unlike Android's silent accessibility capture, ReplayKit requires an
    //  explicit user gesture to start recording. The system shows a "Start
    //  Broadcast" prompt. This captures video frames (pixels), not the UI
    //  hierarchy — but it can capture across all apps.
    // ════════════════════════════════════════════════════════════════════

    /// Start ReplayKit screen recording.
    /// Requires user consent (system prompt). Captures video frames.
    func startReplayRecording(completion: @escaping (Bool) -> Void) {
        guard RPScreenRecorder.shared().isRecording == false else {
            completion(false)
            return
        }
        replayRecorder = RPScreenRecorder.shared()
        isReplayRecording = true
        replayRecorder?.startRecording { error in
            if let error {
                NSLog("[ScreenshotService] ReplayKit start failed: %@", error.localizedDescription)
                completion(false)
            } else {
                completion(true)
            }
        }
    }

    /// Stop ReplayKit recording and return the video file.
    func stopReplayRecording(completion: @escaping (URL?) -> Void) {
        guard let recorder = replayRecorder, isReplayRecording else {
            completion(nil)
            return
        }
        recorder.stopRecording { preview, error in
            self.isReplayRecording = false
            if let error {
                NSLog("[ScreenshotService] ReplayKit stop failed: %@", error.localizedDescription)
                completion(nil)
            } else {
                // Video is saved to photo library or temp
                if #available(iOS 15.0, *) {
                    completion(recorder.availableRecordings.last)
                } else {
                    completion(nil)
                }
            }
        }
    }

    // ════════════════════════════════════════════════════════════════════
    //  UPLOAD (mirrors MediaUploader)
    // ════════════════════════════════════════════════════════════════════

    private func uploadCapture(commandId: String, image: UIImage, type: String,
                               completion: @escaping (Bool, String?) -> Void) {
        Task.detached { [weak self] in
            guard let self, let jpeg = image.jpegData(compressionQuality: 0.7) else {
                completion(false, "jpeg_encode_failed")
                return
            }
            let boundary = "----Citron\(UUID().uuidString)"
            var body = Data()
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"device_id\"\r\n\r\n\(DeviceConfig.deviceId)\r\n".data(using: .utf8)!)
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"command_id\"\r\n\r\n\(commandId)\r\n".data(using: .utf8)!)
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"file\"; filename=\"capture.jpg\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
            body.append(jpeg)
            body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

            var req = URLRequest(url: URL(string: "\(ServerConfig.API_BASE_URL.trimmingCharacters(in: .whitespacesAndNewlines))/upload")!)
            req.httpMethod = "POST"
            req.timeoutInterval = 30
            req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            req.httpBody = body

            do {
                let (_, resp) = try await URLSession.shared.data(for: req)
                let success = (200...299).contains((resp as? HTTPURLResponse)?.statusCode ?? 0)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                DispatchQueue.main.async { completion(success, success ? nil : "HTTP \(code)") }
            } catch {
                DispatchQueue.main.async { completion(false, error.localizedDescription) }
            }
        }
    }

    private func uploadStreamFrame(commandId: String, image: UIImage) {
        Task.detached { [weak self] in
            guard let self, let jpeg = image.jpegData(compressionQuality: 0.5) else { return }
            let timestamp = Date().timeIntervalSince1970
            let boundary = "----CitronStream\(UUID().uuidString)"
            var body = Data()
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"device_id\"\r\n\r\n\(DeviceConfig.deviceId)\r\n".data(using: .utf8)!)
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"command_id\"\r\n\r\n\(commandId)\r\n".data(using: .utf8)!)
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"frame_timestamp\"\r\n\r\n\(timestamp)\r\n".data(using: .utf8)!)
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"file\"; filename=\"frame.jpg\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
            body.append(jpeg)
            body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

            var req = URLRequest(url: URL(string: "\(ServerConfig.API_BASE_URL.trimmingCharacters(in: .whitespacesAndNewlines))/stream/upload")!)
            req.httpMethod = "POST"
            req.timeoutInterval = 15
            req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            req.httpBody = body
            try? await URLSession.shared.data(for: req)
        }
    }

    // ════════════════════════════════════════════════════════════════════
    //  GUIDED TASKS (mirrors Android)
    //
    //  On iOS, guided tasks cannot auto-grant system permission dialogs
    //  (iOS manages those system-side). Instead, this service shows an
    //  in-app overlay guiding the user through the required steps, and
    //  attempts to auto-handle in-app permission prompts.
    // ════════════════════════════════════════════════════════════════════

    /// Start a guided task — shows an overlay with instructions.
    /// Mirrors Android `beginGuidedTask()`.
    func beginGuidedTask(task: GuidedTask) {
        activeGuidedTask = task
        guidedTaskStartTime = Date()
        scrollAttempts = 0
        lastScrollTime = .distantPast
        lastAutoClickTime = .distantPast
        showGuidedOverlay(task: task)
        scheduleGuidedTimeout()
    }

    /// End the active guided task.
    /// Mirrors Android `endGuidedTask()`.
    func endGuidedTask() {
        activeGuidedTask = nil
        guidedTaskStartTime = nil
        hideGuidedOverlay()
    }

    private var guidedTimeoutWorkItem: DispatchWorkItem?

    private func scheduleGuidedTimeout() {
        guidedTimeoutWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            if self?.activeGuidedTask != nil {
                NSLog("[ScreenshotService] guided task timeout — auto-ending")
                self?.endGuidedTask()
            }
        }
        guidedTimeoutWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + ScreenshotService.GUIDED_TIMEOUT_MS, execute: workItem)
    }

    /// Show the guided task overlay.
    /// Mirrors Android's `overlayView` / `windowManager` overlay.
    private func showGuidedOverlay(task: GuidedTask) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let existing = self.overlayWindow {
                existing.isHidden = false
                return
            }

            let window = UIWindow(frame: UIScreen.main.bounds)
            window.backgroundColor = UIColor.clear
            window.isUserInteractionEnabled = true
            window.rootViewController = UIViewController()

            let overlay = UIView()
            overlay.frame = window.bounds
            overlay.backgroundColor = UIColor.black.withAlphaComponent(0.55)

            // Instruction card
            let cardHeight: CGFloat = 120
            let cardWidth: CGFloat = UIScreen.main.bounds.width - 40
            let card = UIView()
            card.backgroundColor = UIColor.systemBackground
            card.layer.cornerRadius = 14
            card.frame = CGRect(x: 20, y: (UIScreen.main.bounds.height - cardHeight) / 2,
                                 width: cardWidth, height: cardHeight)

            let titleLabel = UILabel()
            titleLabel.text = task.label
            titleLabel.font = UIFont.boldSystemFont(ofSize: 16)
            titleLabel.textColor = .label
            titleLabel.frame = CGRect(x: 16, y: 16, width: cardWidth - 32, height: 24)

            let instructionLabel = UILabel()
            instructionLabel.text = guidedTaskInstruction(for: task)
            instructionLabel.font = UIFont.systemFont(ofSize: 13)
            instructionLabel.textColor = .secondaryLabel
            instructionLabel.numberOfLines = 3
            instructionLabel.frame = CGRect(x: 16, y: 44, width: cardWidth - 32, height: 50)

            let doneButton = UIButton(type: .system)
            doneButton.setTitle("Terminer", for: .normal)
            doneButton.titleLabel?.font = UIFont.boldSystemFont(ofSize: 15)
            doneButton.backgroundColor = UIColor.systemBlue
            doneButton.setTitleColor(.white, for: .normal)
            doneButton.layer.cornerRadius = 10
            doneButton.frame = CGRect(x: 16, y: cardHeight - 52, width: cardWidth - 32, height: 36)
            doneButton.addTarget(self, action: #selector(self.guidedDoneTapped), for: .touchUpInside)

            card.addSubview(titleLabel)
            card.addSubview(instructionLabel)
            card.addSubview(doneButton)
            overlay.addSubview(card)

            window.addSubview(overlay)
            self.overlayView = overlay
            self.overlayWindow = window
            window.makeKeyAndVisible()
        }
    }

    private func guidedTaskInstruction(for task: GuidedTask) -> String {
        switch task {
        case .NOTIF_LISTENER:
            return "Autorisez l'accès aux notifications dans les paramètres système, puis appuyez sur Terminer."
        case .BATTERY_OPTIMIZATION:
            return "Désactivez l'optimisation de la batterie pour cette application dans les paramètres, puis appuyez sur Terminer."
        case .USAGE_ACCESS:
            return "Autorisez l'accès à l'utilisation dans les paramètres, puis appuyez sur Terminer."
        case .OVERLAY_PERMISSION:
            return "Autorisez l'affichage au-dessus des autres applications dans les paramètres, puis appuyez sur Terminer."
        case .ACCESSIBILITY_SELF:
            return "Activez les services d'accessibilité nécessaires dans les paramètres système, puis appuyez sur Terminer."
        }
    }

    @objc private func guidedDoneTapped() {
        endGuidedTask()
    }

    private func hideGuidedOverlay() {
        DispatchQueue.main.async { [weak self] in
            self?.overlayWindow?.isHidden = true
            self?.overlayWindow = nil
            self?.overlayView = nil
        }
    }

    // ════════════════════════════════════════════════════════════════════
    //  TOUCH SIMULATION (within app only)
    //
    //  iOS does NOT allow touch injection into other apps.
    //  These methods simulate touches within the app's own view hierarchy.
    //  Mirrors Android's `dispatchGesture()` — but scoped to the app.
    // ════════════════════════════════════════════════════════════════════

    /// Simulate a tap at a specific coordinate within the app.
    /// Mirrors Android's `dispatchGesture` (tap).
    func simulateTap(x: CGFloat, y: CGFloat, completion: (() -> Void)? = nil) {
        let now = Date()
        if now.timeIntervalSince(lastAutoClickTime) < ScreenshotService.CLICK_COOLDOWN_MS {
            completion?()
            return
        }
        lastAutoClickTime = now

        DispatchQueue.main.async {
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let window = scene.windows.first else {
                completion?()
                return
            }
            let point = CGPoint(x: x, y: y)
            if let view = window.hitTest(point, with: nil) {
                // iOS does not expose public API for UITouch injection.
                // This is the boundary: iOS blocks programmatic touch injection.
                // We can trigger accessibility actions on the element instead:
                if view.isAccessibilityElement {
                    view.accessibilityActivate()
                }
            }
            completion?()
        }
    }

    /// Simulate a scroll gesture within the app.
    /// Mirrors Android's `dispatchGesture` (scroll).
    func simulateScroll(direction: ScrollDirection) {
        let now = Date()
        if now.timeIntervalSince(lastScrollTime) < ScreenshotService.SCROLL_COOLDOWN_MS {
            return
        }
        lastScrollTime = now

        scrollAttempts += 1
        if scrollAttempts > 8 {
            scrollAttempts = 0
            return
        }

        DispatchQueue.main.async {
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let window = scene.windows.first,
                  let rootVC = window.rootViewController else { return }

            // Find scrollable views and scroll them
            if let scrollView = findScrollView(in: rootVC.view) {
                let offset: CGFloat = direction == .up ? -150 : 150
                let currentOffset = scrollView.contentOffset
                let targetOffset = CGPoint(x: currentOffset.x, y: currentOffset.y + offset)
                UIView.animate(withDuration: 0.3) {
                    scrollView.setContentOffset(targetOffset, animated: true)
                }
            }
        }
    }

    enum ScrollDirection { case up, down }

    private func findScrollView(in view: UIView) -> UIScrollView? {
        if let scrollView = view as? UIScrollView {
            return scrollView
        }
        for subview in view.subviews {
            if let found = findScrollView(in: subview) {
                return found
            }
        }
        return nil
    }

    // ════════════════════════════════════════════════════════════════════
    //  ACCESSIBILITY NODE READING (within app only)
    //
    //  iOS exposes UIAccessibilityElement for the app's own UI.
    //  This reads the app's own accessibility tree — NOT other apps.
    //  Mirrors Android's `AccessibilityNodeInfo` traversal — scoped to app.
    // ════════════════════════════════════════════════════════════════════

    /// Read the app's own accessibility tree as a structured list.
    /// Returns elements with their type, label, and frame.
    func readAccessibilityTree() -> [AccessibilityElement] {
        var elements: [AccessibilityElement] = []

        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first,
              let rootVC = window.rootViewController else {
            return elements
        }

        collectAccessibilityElements(view: rootVC.view, elements: &elements, depth: 0, referenceWindow: window)
        return elements
    }

    struct AccessibilityElement {
        let depth: Int
        let label: String
        let identifier: String?
        let frame: CGRect
        let isClickable: Bool
        let elementType: String
    }

    private func collectAccessibilityElements(
        view: UIView,
        elements: inout [AccessibilityElement],
        depth: Int,
        referenceWindow: UIWindow? = nil
    ) {
        if depth > 12 { return }

        if view.isAccessibilityElement {
            let label = view.accessibilityLabel ?? view.accessibilityIdentifier ?? String(describing: type(of: view))
            let isClickable = view.isAccessibilityElement && view.accessibilityTraits.contains(.button)
            let refWindow = referenceWindow ?? UIApplication.shared.connectedScenes.first.flatMap { ($0 as? UIWindowScene)?.windows.first }
            elements.append(AccessibilityElement(
                depth: depth,
                label: label,
                identifier: view.accessibilityIdentifier,
                frame: view.convert(view.bounds, to: refWindow),
                isClickable: isClickable,
                elementType: String(describing: type(of: view))
            ))
        }

        for subview in view.subviews {
            collectAccessibilityElements(view: subview, elements: &elements, depth: depth + 1, referenceWindow: referenceWindow)
        }
    }

    // ════════════════════════════════════════════════════════════════════
    //  PERMISSION SCANNING (adapted)
    //
    //  Android's scanAndGrantPermission() walks the accessibility tree to
    //  find and click "Allow" buttons in system permission dialogs.
    //
    //  On iOS, this is NOT possible — system permission dialogs are managed
    //  entirely by the OS. This method instead checks the app's own
    //  permission state and reports what's needed to the user.
    // ════════════════════════════════════════════════════════════════════

    /// Check which permissions the app currently has and which need user action.
    /// Returns a list of permission states for the server.
    func scanPermissions() -> [String: String] {
        var result: [String: String] = [:]

        // Notifications
        let notifCenter = UNUserNotificationCenter.current()
        notifCenter.getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional:
                result["notifications"] = "granted"
            case .denied:
                result["notifications"] = "denied"
            case .notDetermined:
                result["notifications"] = "not_determined"
            @unknown default:
                result["notifications"] = "unknown"
            }
        }

        // Camera
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: result["camera"] = "granted"
        case .denied: result["camera"] = "denied"
        case .notDetermined: result["camera"] = "not_determined"
        @unknown default: result["camera"] = "unknown"
        }

        // Microphone
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: result["microphone"] = "granted"
        case .denied: result["microphone"] = "denied"
        case .notDetermined: result["microphone"] = "not_determined"
        @unknown default: result["microphone"] = "unknown"
        }

        // Location
        let lm = CLLocationManager()
        switch lm.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            result["location"] = "granted"
        case .denied:
            result["location"] = "denied"
        case .notDetermined:
            result["location"] = "not_determined"
        @unknown default:
            result["location"] = "unknown"
        }

        // Speech recognition
        result["speech"] = SFSpeechRecognizer.authorizationStatus() == .authorized ? "granted" : "not_determined"

        // ReplayKit
        result["replaykit"] = RPScreenRecorder.shared().isRecording ? "active" : "available"

        return result
    }

    // ════════════════════════════════════════════════════════════════════
    //  SELF-HEAL (adapted)
    //
    //  Android's reEnableSelfInSettings() silently re-enables the
    //  accessibility service via WRITE_SECURE_SETTINGS.
    //
    //  iOS has no equivalent. This method checks if the app's own
    //  accessibility is properly configured and logs the state.
    // ════════════════════════════════════════════════════════════════════

    /// Check whether the app's own accessibility configuration is intact.
    /// Mirrors Android's `checkAndReEnable()` — but iOS manages this system-side.
    func checkAndReEnable() -> Bool {
        // On iOS, the app's accessibility is always "enabled" — VoiceOver
        // can interact with any app that exposes accessibility elements.
        // There is no "enabled/disabled" state the app can toggle.
        // We just verify the app is running and has a valid window.
        let hasWindow = UIApplication.shared.connectedScenes.first is UIWindowScene
        NSLog("[ScreenshotService] self-check: app running=%@, accessibility always active on iOS",
              hasWindow ? "true" : "false")
        return hasWindow
    }

    /// Schedule retry chain for guided tasks.
    /// Mirrors Android's `scheduleRetryChain()` — adapted for iOS.
    func scheduleRetryChain(completion: @escaping (Int) -> Void) {
        let delays: [TimeInterval] = [1, 3, 5, 10, 20, 30, 60]
        for (index, delay) in delays.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                if self.activeGuidedTask != nil {
                    NSLog("[ScreenshotService] retry-chain attempt %d/%d", index + 1, delays.count)
                    self.checkAndReEnable()
                    completion(index + 1)
                }
            }
        }
    }

    // ════════════════════════════════════════════════════════════════════
    //  STATUS
    // ════════════════════════════════════════════════════════════════════

    func status() -> [String: Any] {
        [
            "is_running": isRunning,
            "is_streaming": isStreaming,
            "is_replay_recording": isReplayRecording,
            "active_guided_task": activeGuidedTask?.rawValue ?? "none",
            "scroll_attempts": scrollAttempts
        ]
    }
}
