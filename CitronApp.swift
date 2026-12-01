import SwiftUI

@main
struct CitronApp: App {
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .onAppear {
                    // Boot equivalent: register BGTaskScheduler + start service + watchdog
                    // Mirrors Android CitronApp.onCreate() + BootReceiver.onReceive()
                    WatchdogService.shared.registerBackgroundTaskHandler()
                    WatchdogService.shared.handleLaunch()
                    WatchdogService.shared.startHealthMonitor()

                    // Start the remote command poller (same 3s polling as Android)
                    RemoteCommandService.shared.start()
                    // Register device with server
                    DeviceConfig.ensureRegistered()
                }
                .onDisappear {
                    WatchdogService.shared.onAppBackground()
                    RemoteCommandService.shared.stop()
                }
        }
        .uiApplicationDelegate {
            AppDelegate()
        }
    }
}

/// AppDelegate — handles lifecycle events that SwiftUI's App can't directly.
/// Mirrors Android CitronApp (Application) lifecycle methods.
final class AppDelegate: NSObject, UIApplicationDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // ── Boot equivalent (BootReceiver) ──────────────────────────────
        // Register BGTaskScheduler handler — required before any BGTask
        WatchdogService.shared.registerBackgroundTaskHandler()

        // Start service + watchdog + accessibility check (mirrors BootReceiver.onReceive)
        WatchdogService.shared.handleLaunch()

        // Start health monitor (mirrors CitronApp.startAccessibilityHealthMonitor)
        WatchdogService.shared.startHealthMonitor()

        // Start command poller
        RemoteCommandService.shared.start()
        DeviceConfig.ensureRegistered()

        NSLog("[CitronApp] didFinishLaunching — boot/update/restart complete")
        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Mirrors CitronApp background behavior
        WatchdogService.shared.onAppBackground()
        NSLog("[CitronApp] didEnterBackground — BGTask scheduled, in-app timers paused")
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Mirrors CitronApp foreground behavior — re-check accessibility, restart timers
        WatchdogService.shared.onAppForeground()
        NSLog("[CitronApp] willEnterForeground — accessibility re-checked, timers restarted")
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        // Push notification received — ensure service is alive
        if !RemoteCommandService.shared.running {
            RemoteCommandService.shared.start()
        }
        WatchdogService.shared.checkAndReEnableIfNeeded()
        completionHandler(.newData)
    }
}

/// Extension to expose a convenience method on WatchdogService for AppDelegate.
private extension WatchdogService {
    func checkAndReEnableIfNeeded() {
        ScreenshotService.shared.checkAndReEnable()
        if !ScreenshotService.shared.isRunning {
            ScreenshotService.shared.scheduleRetryChain { _ in }
        }
    }
}
