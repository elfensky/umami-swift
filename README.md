# Umami

For new apps, select [UmamiCore](#analytics-without-crash-capture).
It starts with consent denied and delivery set to local inspection.
Use [UmamiCrashes](#local-crash-reports) separately only when the app
needs crash capture. The compatibility product `Umami` retains automatic
events, disk storage, device metadata and crash capture by default.
Choose one analytics client per event stream.

## Requirements

- iOS 15+, macOS 12+, tvOS 15+ (`UmamiCore`), or watchOS 9+
- A running Umami instance and a website id for your app

## Installation

Add the package via Swift Package Manager:

```swift
.package(url: "https://github.com/elfensky/umami-swift", branch: "main")
```

See the [changelog](CHANGELOG.md) for what changed in each version.

## Legacy Umami usage

Configure once at launch, then track events from anywhere in your app.

```swift
import Umami

// At launch:
Umami.configure(
    websiteId: "your-website-id",
    host: "your-app-domain",
    baseURL: URL(string: "https://your-umami-host")!
)

// Anywhere:
Umami.track("game_started")
Umami.track("level_completed", ["level": 7, "won": true])

// When the user moves to another screen:
Umami.screen("settings")

// When a handled error is worth counting:
Umami.error("save_failed", error)

// Pause (queued events stay on the device and are sent after setEnabled(true)):
Umami.setEnabled(false)

// Withdraw consent (stop and erase everything not yet sent):
Umami.withdrawConsent()
```

`withdrawConsent()` is synchronous: when it returns, analytics is off and the queued events, any pending crash report and the last screen name are erased. An upload in flight is cancelled and its result ignored, though a request already on the wire can't be recalled. A crash while analytics is off leaves no report. If the user opts in again with `setEnabled(true)`, they count as a new visitor. You can call it before `configure`. If the files can't be deleted at that moment, enabling or configuring retries cleanup. Analytics stays disabled while cleanup fails.

`host` is the domain you entered when adding the website in Umami. Apps have no real domain, so pick a stable pseudo-domain like `myapp.ios` and use the same string in both places; keeping it stable keeps the app's data under one entry across releases.

`baseURL` is required: point it at your own Umami instance. There is no default, so events only go where you send them and never to someone else's server by accident.

`configure` also takes `flushInterval` (default 15 seconds) and `maxQueueSize` (default 500), if you want to tune how often and how much gets sent.

Automatic app and device metadata is included by default. Pass `includeDeviceMetadata: false` to omit the app version, build, operating system, device model, screen size, and language from event payloads and request headers. Crash events then include the exception or signal type and code, without app version, build, screen, binary UUID, or code offsets. Requests use a fixed Safari-style user agent for bot filtering and `Accept-Language: *`. The dashboard may classify all platforms as macOS desktop. Analytics requests disable automatic cookie handling in both modes. Caller data remains unchanged except for reserved crash fields on `error_app_crashed`.

Event data values are passed as `AnalyticsValue`, which supports string, int, double, and bool literals directly, as in the `level_completed` example above.

## Consent at launch

Pass `enabledAtLaunch: false` on each launch until the user agrees. This saves the decision before the launch pageview, crash report or foreground events. Call `Umami.setEnabled(true)` after consent. Only subsequent events are recorded. Omit the argument to use the saved flag (enabled by default). Disabling pauses an existing queue and does not erase it.

Pass `memoryOnly: true` to keep the bounded queue in memory. Offline events then expire when the process exits. This mode deletes the previous queue and crash marker. It skips crash reporting because markers require disk storage. If cleanup fails, the client stays in memory until a later launch can clear both files. The enabled flag still uses UserDefaults. If another crash reporter owns the process, pass `reportCrashes: false`. When analytics starts disabled, crash handlers remain inactive until the app enables analytics.

## How it maps to Umami

- By default, every event carries a random visitor id that lives in memory only and rotates when the calendar day changes. Nothing is stored on the device, so usage on different days can never be linked. Since the id dies with the process, each app launch in practice counts as a new visitor; a day is the id's ceiling, not its typical lifetime. This mirrors the anonymous, cookieless model Umami uses on the web, where visitors are a rotating server-side hash rather than a stored identifier.
- A pageview for `/` and an `app_started` event are sent on launch and each time the app returns to the foreground. The pageview is what populates the dashboard's Overview tab (visitors, visits, views); custom events alone only show up under Events.
- `Umami.screen("settings")` sends a pageview for `/settings`, so screens show up in the pages list and add to the view count. Use it if you want per-screen numbers; skip it if launches are enough.
- Anything passed as event data (like `level` and `won` above) shows up as metadata on the event in Umami.
- Requests carry a standard Safari-style user agent for the platform, never the app's name or version. Umami's bot filter silently drops anything that does not look like a browser, and it matches substrings, so an app with "scan" in its name would flag as a scanner bot and lose every event. The app identifies itself through the website id and hostname in the payload instead, and the browser-shaped agent lets Umami show the right OS in the dashboard.
- `Umami.error("save_failed", error)` sends a custom event named `error_save_failed`, so errors sort together in the Events tab and each failure path gets its own count. Pass a static, snake-case name for the failure path; the optional `Error` value adds the error's type, domain, and code as metadata. Cancellations are control flow, not failures, so don't report them.
- A crash (an uncaught exception or a fatal signal) is reported on the next launch as an `error_app_crashed` event, carrying the exception or signal name (for example `NSRangeException` or `SIGSEGV`) in the same type/domain/code fields. Reporting from a crashing process is unreliable, so the client only writes a small marker at crash time and sends the event when the app starts again. Pass `reportCrashes: false` to `configure` to opt out, for example when another crash reporter owns the process. On watchOS only uncaught exceptions are caught, since installing signal handlers there can crash the watch at launch.
- The crash event also says where it happened. Its page is the last screen passed to `Umami.screen`, also sent as `last_screen`. `app_version` and `build` are the ones that crashed, even if the app was updated before the next launch. `crash_image` is the UUID of the app binary and `crash_frames` up to eight code offsets inside it, crashing frame first. With the release's dSYM on your Mac, `scripts/symbolicate.sh` turns them into function names, files and lines:

  ```bash
  scripts/symbolicate.sh <crash_image> "<crash_frames>"
  ```

  It finds the dSYM by UUID through Spotlight, which indexes Xcode's archives. Frames in Apple's frameworks are left out, so a crash deep inside UIKit shows the app code that called it.
- On macOS there's no foreground/background lifecycle to hook into, so `app_started` only fires once, on launch, and one run of the app counts as one session. Events are still sent while the app runs, on the periodic flush timer, and by default anything not yet sent when the app quits is kept on disk and sent the next time it launches.
- On watchOS the same lifecycle hooks exist as on iOS: entering the background flushes the queue, and returning to the foreground sends a new launch pageview and `app_started`. Watch apps are backgrounded aggressively, so expect more, shorter sessions than on iPhone. If a watch app and its iPhone app share one website id, prefix the watch screen and event names (for example `watch-menu` and `watch_game_started`) so the platforms stay distinguishable.

## Optional visitor id

After configuration and consent, call `Umami.setVisitorID(opaqueID)` to associate subsequent events with an installation or account. Use a random opaque value. Never pass an email address, username or authentication token. The app owns consent, storage, rotation and account changes. Supply the id again on each launch. Earlier events, including the launch pageview, keep the default visitor policy.

Call `Umami.setVisitorID(nil)` at sign-out, even when paused. This starts a fresh temporary visitor. Each request contains one visitor. Switching accounts or clearing an id discards the entire pending queue and resets the temporary visitor. A visitor change while paused resets to a temporary visitor. Supply the new id after enabling. Reset cancels outstanding uploads, but bytes already sent can still arrive under the original id. Identified events stay in memory and disappear at process exit. Crash markers carry no visitor id and are reported under the default visitor on restart.

Reusing an id can link sessions or devices. Account IDs require a linked User ID disclosure. Review the app manifest and store declarations. Review privacy disclosures for your own use of identifiers. The privacy and App Store guidance below assumes the default visitor policy.

## Privacy

Umami has no concept of IDFA and does not need App Tracking Transparency. The visitor id is random, exists only in memory, and rotates at least daily, so it cannot follow a user across days, installs, or devices, and nothing identifying is ever written to the device. This keeps the app client on the same footing as Umami's cookieless web tracking, where nothing is stored in the browser either.

Error and crash reports stay just as anonymous. An error report carries only the static name you pass plus the error's type, domain, and code, all identifiers baked into code. The client never reads `localizedDescription` or `userInfo`, so message text, file paths, and anything the user typed can never end up in a report. A crash report carries the exception or signal name, the version and build, the last screen name and code offsets into the app binary, never the exception's `reason`, `userInfo`, or the values in memory. The offsets only name places in your own code. Error events take no data parameter, on purpose, so each one stays exactly as anonymous as every other event.

## App Store privacy questionnaire

SwiftPM bundles `PrivacyInfo.xcprivacy` with the library. It declares app-local UserDefaults access for preferences and legacy identifier removal. The combined product conservatively declares optional linked identifiers, ordinary product interactions, crash and handled error reporting, and server-side coarse location inference.

`UmamiCore` declares only what each configuration sends: product interactions, not linked to a person. Declare the rest in the app's own `PrivacyInfo.xcprivacy`: User ID and a linked product interaction for `.account`, Device ID for `.installation`, and Coarse Location when `omitLocation` is `false` and your server derives a location.

Review the archive’s privacy report against the actual app and server. Custom data, stable identifiers, additional recipients or server enrichment may require different disclosures. The manifest cannot determine those choices for the host.

## Guides

Five write-ups go deeper than this README:

- [Self-hosting Umami](https://hjerpbakk.com/blog/2026/07/11/self-hosting-umami): standing up the Umami backend on Fly.io with a Cloudflare Worker in front.
- [Umami for apps](https://hjerpbakk.com/blog/2026/07/14/umami-for-apps): adding this package to an app and how the events show up in Umami.
- [Reporting app errors](https://hjerpbakk.com/blog/2026/07/19/umami-error-reporting): counting handled errors and crashes as plain Umami events.
- [Answering Apple's App Privacy questionnaire](https://hjerpbakk.com/blog/2026/07/22/umami-app-privacy): what to select in App Store Connect for an app that uses this package.
- [When your app name looks like a bot](https://hjerpbakk.com/blog/2026/08/02/umami-bot-filter): why Umami's bot filter silently dropped every event from an app called BookScanner, and the user agent change in 1.7.0 that fixed it.

## License

MIT. See [LICENSE](LICENSE).

## Analytics without crash capture

Select the `UmamiCore` product for independent clients with no crash handlers,
disk queue or shared preferences. The existing `Umami` product keeps its API.

```swift
import Foundation
import UmamiCore

var policy = UmamiCore.Configuration(websiteID: websiteID, hostname: "app.example", baseURL: endpoint)
policy.screens = ["/library"]
policy.events = ["play": ["mode": .choice(["manual", "auto"])]]
policy.metadata = ["platform": .choice("iOS")]
let analytics = AnalyticsClient(policy)
analytics.updateConsent(.usage) // Only after permission
analytics.screen("/library")
analytics.track("play", ["mode": .choice("manual")])
let localJSON = analytics.preview()
analytics.updateConsent(.denied)
```

By default consent is denied and delivery is inspection only. Preview contains
the visitor ID. Do not log it. Set delivery to `.production` before construction
for HTTPS uploads in release builds. Debug builds block that mode. The test
mode `.loopback` accepts HTTP only at 127.0.0.1. Requests reject redirects,
cookies and shared credentials. A fixed browser agent can skew OS statistics.

Umami derives a country, region and city from the address of the request.
Set `omitLocation` to `true` to send `127.0.0.1` as the address in the payload.
Umami 3.5.1 then stores no location. Its server, and a proxy before it, still
receive the real address of the connection.

Declare static names, paths, permitted values and metadata. Unknown events,
fields and invalid values reject the event. Explicit metadata wins on collisions.
Enable `.launch` or `.foreground` in `automaticEvents` and allow `/` or
`app_started` to record those events. Foreground notifications apply on iOS,
tvOS and watchOS. A grant never replays launch. The last accepted screen supplies
the event path until the next screen or consent change.

The host owns consent and opaque UUID storage. Only use `.installation(id)`
or `.account(id)` with separate permission. Change consent before switching
accounts. Every change cancels delivery and clears pending events and screen
context. Already sent bytes cannot be recalled. The server may link reused IDs.

The in-memory queue expires after one hour by default and holds 100 pending
events. The timer checks every 15 seconds. Call `flush()` for an earlier attempt.
Delivery uses one event per request to isolate failures. Transport errors and temporary HTTP failures back off. Redirects and HTTP
400, 413 or 422 end the attempt.
There is no delivery guarantee or automatic migration from legacy storage.

## Offline delivery

Set `maximumEventAge` in seconds to expire pending events on load, queue access
and before transmission. The default retains the previous count-only limit.
Set a finite limit such as `maximumEventAge: 86400` (one day) to bound retention
when an endpoint redirects or remains unavailable. The legacy client retries
unresolved redirects because a redirect does not establish a payload error.
A configured age limit also removes undated records from older clients.
A nonpositive limit expires events immediately. Use nil to disable expiry.
Expiry is checked while the app runs, not by a background deletion service.

Network failures and temporary HTTP errors use retry backoff. Only HTTP
400, 413, 422 and encoding errors isolate events in a rejected batch and drop
rejected single events. A successful HTTP response alone cannot establish
that the server stored the events.

## Local ingestion test

Run `scripts/test-ingestion.sh` on macOS with Docker running. It creates a
temporary Umami 3.5.1 and PostgreSQL instance, sends synthetic events to
loopback and checks the stored pageview, event counts and session grouping.
It removes the containers, anonymous volumes and network on exit. Normal
`swift test` runs skip this test. Never supply production credentials.

## Local crash reports

The standalone `UmamiCrashes` product has no network client. Its handlers are
inactive until `CrashReports.install(at:)`. Only install once at launch after
permission, using a private marker URL in an existing writable directory.
Read the previous report first with `CrashReports.consume(at:)`. The host
decides whether to discard or report it. Signal capture includes the binary
UUID and code offsets where available. On watchOS only exceptions are captured.

Installation affects the entire process and lasts until exit. Do not install
alongside another crash reporter. The existing `Umami` product still links
the handlers for compatibility. Pass `reportCrashes: false` to disable them.
