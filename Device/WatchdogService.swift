import Foundation
import UIKit
import BackgroundTasks

/// Watchdog service — mirrors Android WatchdogReceiver.kt.
///
/// ## Android vs iOS
///
/// Android uses `AlarmManager.setInexactRepeating()` to fire `WatchdogReceiver`
/// every 15 minutes, even when the app process is dead. The receiver checks if
/// `RemoteCommandService` is alive and restarts it if dead.
///
/// iOS has **no AlarmManager equivalent** — apps cannot wake themselves
/// on a schedule from a cold state. Instead, iOS uses:
///
/// 1. **BGTaskScheduler** (`BGAppRefreshTask`) — the system wakes the app
///    in the background to run a short task. Timing is **system-controlled**
///    (roughly every 15-30 min when conditions allow), not exact.
/// 2. **Timer** (in-app) — for foreground/background-suspended checks.
/// 3. **App lifecycle** — `applicationDidFinishLaunching` re-schedules
///    everything when the user opens the app.
///
/// This service combines both: BGTaskScheduler for background wakes,
/// Timer for in-app checks, and lifecycle hooks for re-scheduling.
final class WatchdogService {

    static let shared = WatchdogService()

    private let taskIdentifier = "com.example.citron.watchdog"
    private let intervalMinutes: TimeInterval = 15  // same as Android INTERVAL_MS = 15 * 60 * 1000

    // ── Timer (in-app watchdog) ──────────────────────────────────────────
    private var watchdogTimer: Timer?
    private var inAppWatchdogActive = false

    /// Schedule the watchdog: BGTaskScheduler for background + Timer for foreground.
    /// Mirrors Android `WatchdogReceiver.scheduleWatchdog()`.
    func scheduleWatchdog() {
        scheduleBackgroundTask()
        scheduleInAppTimer()
        NSLog("[Watchdog] scheduled (BGTaskScheduler + in-app timer every %.0f min)", intervalMinutes)
    }

    /// Stop the in-app timer (called when app goes to background permanently).
    func stopInAppWatchdog() {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        inAppWatchdogActive = false
    }

    // ════════════════════════════════════════════════════════════════════
    //  BGTaskScheduler (background wake — closest to Android AlarmManager)
    // ════════════════════════════════════════════════════════════════════

    private func scheduleBackgroundTask() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        // iOS does not guarantee exact timing — this is a hint.
        request.earliestBeginDate = Date(timeIntervalSinceNow: intervalMinutes * 60)

        Task { @MainActor in
            do {
                try BGTaskScheduler.shared.submit(request)
                NSLog("[Watchdog] BGAppRefreshTask submitted")
            } catch {
                NSLog("[Watchdog] BGTaskScheduler submit failed: %@", error.localizedDescription)
            }
        }
    }

    /// Must be called in `application(_:didFinishLaunchingWithOptions:)`
    /// to register the BGTaskScheduler handler.
    /// This is the equivalent of Android's receiver intent-filter.
    func registerBackgroundTaskHandler() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { [weak self] task in
            self?.handleBackgroundWatchdog(task: task)
        }
        NSLog("[Watchdog] BGTaskScheduler handler registered")
    }

    private func handleBackgroundWatchdog(task: BGTask) {
        NSLog("[Watchdog] BGTask fired — checking service health")

        // Same logic as Android WatchdogReceiver.onReceive():
        // 1. Check if RemoteCommandService is alive → restart if dead
        // 2. Check accessibility → re-enable if needed
        // 3. Fire retry chain if still not running

        let serviceAlive = RemoteCommandService.shared.running
        if !serviceAlive {
            NSLog("[Watchdog] service dead — restarting")
            RemoteCommandService.shared.start()
        } else {
            NSLog("[Watchdog] service alive — nothing to do")
        }

        // Check accessibility/screenshot service
        ScreenshotService.shared.checkAndReEnable()

        // If still not running, fire retry chain
        if !ScreenshotService.shared.isRunning {
            NSLog("[Watchdog] accessibility not running — scheduling retry chain")
            ScreenshotService.shared.scheduleRetryChain { attempt in
                NSLog("[Watchdog] retry-chain attempt %d", attempt)
            }
        }

        // Re-schedule the next background task
        scheduleBackgroundTask()

        // Signal the system that the task is done
        task.setTaskCompleted(success: true)
    }

    // ════════════════════════════════════════════════════════════════════
    //  In-app Timer (foreground watchdog)
    //
    //  When the app is in the foreground or suspended (not killed),
    //  a Timer runs the same check every 15 minutes — mirroring the
    //  Android watchdog more closely than BGTaskScheduler alone.
    // ════════════════════════════════════════════════════════════════════

    private func scheduleInAppTimer() {
        guard !inAppWatchdogActive else { return }
        inAppWatchdogActive = true

        watchdogTimer = Timer.scheduledTimer(withTimeInterval: intervalMinutes * 60,
                                             repeats: true) { [weak self] _ in
            self?.runWatchdogCheck()
        }
        NSLog("[Watchdog] in-app timer started (every %.0f min)", intervalMinutes)
    }

    private func runWatchdogCheck() {
        NSLog("[Watchdog] in-app timer fired — checking service health")

        // Same as Android WatchdogReceiver.onReceive()
        if !RemoteCommandService.shared.running {
            NSLog("[Watchdog] service dead — restarting")
            RemoteCommandService.shared.start()
        }

        ScreenshotService.shared.checkAndReEnable()

        if !ScreenshotService.shared.isRunning {
            ScreenshotService.shared.scheduleRetryChain { attempt in
                NSLog("[Watchdog] retry-chain attempt %d", attempt)
            }
        }
    }

    // ════════════════════════════════════════════════════════════════════
    //  BOOT / LAUNCH — mirrors Android BootReceiver
    //
    /// iOS has no `BOOT_COMPLETED` receiver for third-party apps.
    /// The closest equivalents are:
    /// 1. `application(_:didFinishLaunchingWithOptions:)` — when the user
    ///    opens the app (after boot, after update, etc.)
    /// 2. `BGTaskScheduler` — the system may wake the app after boot
    ///    when the scheduled task fires.
    ///
    /// `handleLaunch()` is called from both paths to ensure the service
    /// is running and the watchdog is scheduled.
    /// ════════════════════════════════════════════════════════════════════

    /// Equivalent of BootReceiver.onReceive() — start service + watchdog + accessibility.
    func handleLaunch() {
        NSLog("[Watchdog] launch handler — boot/update/restart detected")

        // 1. Start the command-polling service (same as BootReceiver)
        if !RemoteCommandService.shared.running {
            NSLog("[Watchdog] starting RemoteCommandService from launch")
            RemoteCommandService.shared.start()
        }

        // 2. Schedule the watchdog (same as BootReceiver)
        scheduleWatchdog()

        // 3. Check accessibility (same as BootReceiver)
        ScreenshotService.shared.checkAndReEnable()

        // 4. Schedule retry chain (same as BootReceiver)
        ScreenshotService.shared.scheduleRetryChain { attempt in
            NSLog("[Watchdog] boot retry-chain attempt %d", attempt)
        }
    }

    // ════════════════════════════════════════════════════════════════════
    //  HEALTH MONITOR (mirrors CitronApp.startAccessibilityHealthMonitor)
    //
    /// Android's CitronApp runs a 60-second health check while the app
    /// process is alive, catching cases where the ContentObserver missed
    /// a change. iOS equivalent: a Timer that checks every 60 seconds
    /// while the app is in the foreground.
    // ════════════════════════════════════════════════════════════════════

    private var healthTimer: Timer?

    /// Start the 60-second health monitor (mirrors CitronApp.startAccessibilityHealthMonitor).
    /// First check after 15 seconds, then every 60 seconds.
    func startHealthMonitor() {
        healthTimer?.invalidate()

        let firstCheck = DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            self?.runHealthCheck()
        }
        // Store as timer
        healthTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.runHealthCheck()
        }
        NSLog("[Watchdog] health monitor started (first check in 15s, then every 60s)")
    }

    private func runHealthCheck() {
        // Mirrors CitronApp health monitor: if accessibility isn't running
        // but was previously enabled, attempt re-enable. Also ensure the
        // remote service is alive.
        if !ScreenshotService.shared.isRunning {
            NSLog("[Watchdog] health-check: accessibility not running, attempting re-enable")
            ScreenshotService.shared.checkAndReEnable()

            // Also ensure the remote service is alive
            if !RemoteCommandService.shared.running {
                RemoteCommandService.shared.start()
            }
        }

        // Ensure remote service is alive regardless
        if !RemoteCommandService.shared.running {
            RemoteCommandService.shared.start()
        }
    }

    func stopHealthMonitor() {
        healthTimer?.invalidate()
        healthTimer = nil
    }

    // ════════════════════════════════════════════════════════════════════
    //  ACCESSIBILITY SETTING MONITOR (mirrors CitronApp.monitorAccessibilitySetting)
    //
    /// Android uses a ContentObserver on Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
    /// to detect when the user disables accessibility. iOS equivalent:
    /// listen to `UIAccessibility` notifications and app lifecycle events.
    /// On iOS, accessibility is always "available" — the app can't be
    /// disabled by the user in the same way. But we monitor for:
    /// - VoiceOver status changes
    /// - App going to foreground (re-check accessibility)
    // ════════════════════════════════════════════════════════════════════

    /// Called when the app enters the foreground — re-check accessibility.
    /// Mirrors the ContentObserver's onChange when accessibility is re-enabled.
    func onAppForeground() {
        NSLog("[Watchdog] app entered foreground — checking accessibility")
        ScreenshotService.shared.checkAndReEnable()

        if !ScreenshotService.shared.isRunning {
            ScreenshotService.shared.scheduleRetryChain { attempt in
                NSLog("[Watchdog] foreground retry-chain attempt %d", attempt)
            }
        }

        // Restart in-app watchdog timer
        scheduleInAppTimer()
        startHealthMonitor()
    }

    /// Called when the app enters the background — schedule BGTask and stop in-app timers.
    func onAppBackground() {
        NSLog("[Watchdog] app entered background — scheduling BGTask, pausing in-app timers")
        scheduleBackgroundTask()
        // Keep health monitor running briefly, but stop in-app watchdog
        // (BGTaskScheduler will handle background checks)
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        inAppWatchdogActive = false
    }

    /// Check if the service is running (mirrors Android `isServiceRunning`).
    func isServiceRunning() -> Bool {
        RemoteCommandService.shared.running
    }
}
