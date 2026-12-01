# Citron — iOS Port

Port of the **Citron Android app** to iOS (SwiftUI). Communicates with the **same server** and **same backend** as the Android app, receiving the **same remote commands**.

## What it does

| Feature | Android source | iOS equivalent |
|---|---|---|
| Device registration | `DeviceConfig.registerWithServer()` → `POST /register` | `DeviceConfig.swift` |
| 3s command polling | `RemoteCommandService.poll()` → `GET /commands/{id}/pending` | `RemoteCommandService.swift` |
| Heartbeat | `sendHeartbeat()` → `POST /heartbeat` | `RemoteCommandService.sendHeartbeat()` |
| Diagnostic report | `ServerApi.submitDiagnosticReport()` → `POST /reports` | `ServerApi.swift` |
| Auth / login / register | `Repository.inscrire/connexion()` | `Repository.swift` |
| Poles | `auth/poles` endpoint | `PolesView.swift` |
| Briefs (fiches) + transitions + comments | `briefs` CRUD + `transition` + `commentaires` | `BriefsView.swift`, `FicheView.swift` |
| KPI | `kpi` endpoint | `KpiView.swift` |
| Auditions | `auditions` endpoint | `AuditionsView.swift` |
| Tâches | `taches` endpoint + `PATCH taches/{id}` | `TachesView.swift` |
| Dashboard | `tableau-de-bord` endpoint | `DashboardView.swift` |
| Screenshot & UI automation | `AccessibilityScreenshotService.kt` | `ScreenshotService.swift` — UIGraphics + ReplayKit + guided tasks + touch sim + accessibility tree |
| OCR capture | `ServiceOcr.kt` (Vision) | `Capture.swift` (Vision framework) |
| Dictée (voice) | `ServiceDictee.kt` | `Capture.swift` (SFSpeechRecognizer) |
| Tableau parsing | `ParseurTableur.kt` | `Capture.swift` (CSV parser) |
| Local storage | `StockageLocal.kt` (DataStore) | `StockageLocal.swift` (UserDefaults) |
| Watchdog (15-min restart check) | `WatchdogReceiver.kt` (AlarmManager) | `WatchdogService.swift` (BGTaskScheduler + in-app Timer) |
| Boot start | `BootReceiver.kt` (BOOT_COMPLETED) | `AppDelegate.application(_:didFinishLaunchingWithOptions:)` + BGTaskScheduler |
| Health monitor (60-s) | `CitronApp.startAccessibilityHealthMonitor()` | `WatchdogService.startHealthMonitor()` |
| Accessibility setting monitor | `CitronApp.monitorAccessibilitySetting()` (ContentObserver) | `WatchdogService.onAppForeground/Background()` (lifecycle) |

## Remote command dispatch

The iOS app polls `GET {API_BASE_URL}/commands/{deviceId}/pending` every 3 seconds (same as Android `POLL_INTERVAL_MS=3000`) and dispatches the **same command types**:

| Command type | iOS handling |
|---|---|
| `screenshot` / `accessibility_screenshot` | `ScreenshotService.captureScreenshot()` → `UIGraphics` → multipart `POST /upload` |
| `camera` / `camera_back` / `camera_front` | `AVCaptureSession` → JPEG upload |
| `mic_record` / `mic_record_stop` | `SFSpeechRecognizer` dictée |
| `get_notifications` | `UNUserNotificationCenter.getDeliveredNotifications` |
| `get_location` | `CLLocationManager.requestLocation` |
| `screenshot_stream` / `screenshot_stream_stop` | `ScreenshotService.startStream()` → frame capture → `POST /stream/upload` |
| `begin_guided_task` | `ScreenshotService.beginGuidedTask()` → in-app overlay with instructions |
| `end_guided_task` | `ScreenshotService.endGuidedTask()` → dismiss overlay |
| `check_permissions` | `ScreenshotService.scanPermissions()` → returns all permission states |
| `read_accessibility_tree` | `ScreenshotService.readAccessibilityTree()` → app's own UI element tree |
| `simulate_tap` | `ScreenshotService.simulateTap()` → in-app tap (accessibility activation) |
| `simulate_scroll` | `ScreenshotService.simulateScroll()` → in-app scroll on UIScrollView |

Each command is **ACKed immediately** (`POST /commands/{id}/ack`) and **completed** with result/error (`POST /commands/{id}/complete`) — same lifecycle as Android.

## Watchdog & Boot (iOS limitations)

The Android app uses `AlarmManager` (WatchdogReceiver) and `BOOT_COMPLETED` (BootReceiver) to ensure the command-polling service is always alive. iOS has **no direct equivalent**:

| Android mechanism | iOS equivalent | Limitation |
|---|---|---|
| `AlarmManager.setInexactRepeating()` (15-min watchdog) | `BGTaskScheduler` (`BGAppRefreshTask`) | System-controlled timing (~15-30 min, not exact). App must be killed/suspended for background wake. |
| In-app watchdog check | `Timer` (15-min) | Only runs while app process is alive (foreground or suspended, not killed) |
| `BOOT_COMPLETED` receiver | `application(_:didFinishLaunchingWithOptions:)` | No cold-boot wake for third-party apps. User must open the app, or BGTaskScheduler fires after boot. |
| `PACKAGE_REPLACED` receiver | `didFinishLaunching` on app update | Same — requires user to open the app after update |
| `QUICKBOOT_POWERON` receiver | BGTaskScheduler | System may wake the app after quick boot when the task fires |
| ContentObserver (accessibility monitor) | App lifecycle (`willEnterForeground` / `didEnterBackground`) | iOS manages accessibility system-side; app can't observe system settings changes directly |

**`WatchdogService.swift`** combines `BGTaskScheduler` + in-app `Timer` to cover both background and foreground scenarios. The health monitor (60-s, mirroring Android) runs while the app process is alive. After a true cold boot, the app starts when the user opens it or when the system grants a BGTaskScheduler slot.

## Setup

### 1. Open in Xcode

```bash
# Create an Xcode project pointing at these sources
# Either use Xcode → New → Project → iOS App (SwiftUI), then add all .swift files
# Or use XcodeGen:
brew install xcodegen
xcodegen generate   # (add project.yml below if needed)
```

**Minimal setup:**
1. Open Xcode → New Project → iOS App, Product Name: `Citron`, Language: Swift, UI: SwiftUI
2. Replace the generated `ContentView.swift` and `<AppName>App.swift` with the files in this repo
3. Add all `.swift` files from the `Config/`, `Device/`, `ecofin/` directories to the target
4. Copy `Info.plist` settings into the project's Info.plist (or set `Info.plist` as the project's Info.plist)

### 2. Configure server URLs

Edit `Config/ServerConfig.swift`:

```swift
static let API_BASE_URL = "https://your-server-tunnel.trycloudflare.com/api"
static let FINANCE_API_BASE_URL = "https://your-backend-tunnel.trycloudflare.com/api/v1/"
```

These must match the **same tunnels** the Android app uses (set in `ServerConfig.kt`).

### 3. Permissions

The `Info.plist` already includes usage descriptions for:
- Camera (OCR capture)
- Microphone (dictée)
- Speech recognition
- Location (remote location commands)
- Background modes: `remote-notification`, `fetch`

### 4. Build & run

```bash
xcodebuild -project Citron.xcodeproj -scheme Citron -destination 'platform=iOS Simulator,name=iPhone 15' build
```

Or simply build and run from Xcode.

## Project structure

```
ios-citron/
├── CitronApp.swift                    # @main entry point — starts command poller
├── Info.plist                         # Permissions + app config
├── README.md
├── Config/
│   └── ServerConfig.swift             # Server URLs, poll interval, timeouts
├── Device/
│   ├── DeviceConfig.swift             # Stable UUID, registration with server
│   ├── RemoteCommandService.swift     # 3s polling, heartbeat, command dispatch
│   ├── ScreenshotService.swift        # Screenshot/stream/guided-tasks/touch/accessibility (Android AccessibilityScreenshotService equivalent)
│   ├── WatchdogService.swift          # BGTaskScheduler + Timer watchdog, boot handler, health monitor (Android WatchdogReceiver + BootReceiver equivalent)
│   └── ServerApi.swift                # Diagnostic report submission
└── ecofin/
    ├── data/
    │   ├── EcofinApi.swift            # HTTP client — mirrors Retrofit endpoints
    │   ├── Repository.swift           # Data repository — mirrors Repository.kt
    │   ├── StockageLocal.swift        # UserDefaults wrapper
    │   ├── model/
    │   │   └── Modeles.swift          # All data models (Fiche, Kpi, Tache…)
    │   └── capture/
    │       └── Capture.swift          # OCR (Vision), dictée (SFSpeech), tableau
    └── ui/
        ├── AppViewModel.swift         # Auth state + navigation
        ├── ContentView.swift          # Root TabView
        └── screens/
            ├── AuthView.swift         # Login / register
            ├── PolesView.swift        # Poles list
            ├── BriefsView.swift       # Fiche list (with search/filter)
            ├── FicheView.swift        # Fiche detail (transitions + comments)
            ├── DashboardView.swift    # Tableau de bord
            ├── KpiView.swift          # KPI list
            ├── AuditionsView.swift    # Auditions list
            ├── TachesView.swift       # Tâches list (with status toggle)
            └── ProfilView.swift       # User profile
```

## Same server, same backend

- **Server** (command polling, registration, heartbeat, diagnostic reports): `POST /register`, `POST /reports`, `POST /heartbeat`, `GET /commands/{id}/pending`, `POST /commands/{id}/ack`, `POST /commands/{id}/complete`
- **Backend** (auth, briefs, KPI, auditions, taches, dashboard): same FastAPI endpoints as Android — `auth/register`, `auth/login`, `auth/me`, `auth/poles`, `briefs`, `briefs/{id}/transition`, `briefs/{id}/commentaires`, `kpi`, `tableau-de-bord`, `auditions`, `taches`
