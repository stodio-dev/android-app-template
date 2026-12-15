# Architecture upgrade for Apple support

**Status** — Proposed design for the Android app template. No implementation or device validation is included.

**Decision** — Add an optional progressive web app (PWA) for iPhone, iPad, Android and desktop. Keep the existing Java Android path for apps that need device integration. Start with a small notification pilot before changing the template.

The primary use case is simple. Someone receives a link in WhatsApp, opens the app and chooses whether to receive alerts. After setup, a new message should produce a visible notification on a locked iPhone while the app is closed. Tapping it should open the right message. The design targets ordinary updates where occasional delays are acceptable.

## 1. Choose a delivery model per app

| App requirements | Recommended model | User experience |
| --- | --- | --- |
| Forms, family messages, games, shared lists or server reminders | Web only | One link across supported devices. Installation is optional for ordinary browsing. |
| Android sensors, specialized Bluetooth access, prolonged background work or fully local operation | Native Android | Keep the existing APK and request only the permissions needed for that app. |
| Android hardware integration with shared results | Android and web | The Android app collects data. Authorized users view results and receive alerts through the web app. |

**Apple scope.** Home Screen web apps support Web Push on iOS and iPadOS 16.4 and later. Standard Web Push uses Apple's push infrastructure without requiring an Apple Developer account. This route avoids App Store submission, IPA signing, TestFlight and a Mac build machine. Native Apple distribution would require a separate design and policy review.

**Capability boundary.** Web Push can deliver visible notifications while the app is closed. It cannot guarantee timing, sound, vibration, uninterrupted background execution or delivery through Focus settings. Do not use it as the sole channel for safety-critical alerts. A scheduled reminder needs a server scheduler and connectivity. An offline alarm has different requirements.

## 2. Preserve the Android workflow

The [current generator](../tools/new-app.sh) renames the Java package, configures the app and records its template origin. The [Android build](../app/build.gradle) and [release workflow](../.github/workflows/build.yml) use a shared debug signing key and derive the version code from Git history.

| Area | Proposed change | Compatibility requirement |
| --- | --- | --- |
| App creation | Add optional web, native and combined profiles. Enable push separately. | The existing three-argument command keeps creating an Android app with no new dependencies. |
| Shared resources | Generate names, icons, locale defaults and version metadata from one app definition. Share message schemas and test cases. | Java screens and Android APIs need explicit web equivalents. Keep Android imports out of the [core tests](../core-tests/run.sh). |
| Web client | Add a manifest, app icons, service worker, offline view and optional notification settings under `web/`. | Each app gets a stable HTTPS origin, manifest ID, start URL and scope. Keep personal identifiers and invitation tokens out of these values. |
| Server | Maintain a separately deployed service for apps that need messaging or sync. | Apps without a server dependency remain usable independently. Offline-only apps omit messaging SDKs. |
| Distribution | Publish web assets separately from APKs. Skip the entire APK job for web-only projects, including the `DEBUG_KEYSTORE_B64` check. | Preserve existing package IDs, signing compatibility, version progression and download links. |

For new APKs, prefer non-debuggable release builds with separate, backed-up signing keys. Test an in-place update before changing the signing process for an existing app. A private GitHub release requires repository read access. For recipients without GitHub access, publish only intended artifacts through an appropriate distribution channel and protect private downloads.

## 3. Make setup understandable

Use Hebrew and right-to-left layout by default. The English labels below describe the intended interactions. Show one action at a time, support text enlargement and aim for primary controls at least 48 by 48 CSS pixels. Keep help in a consistent place.

1. **Open the link.** Show useful content immediately. For private content, offer a short sign-in or invitation flow. Do not prompt for notification permission on arrival.
2. **Offer alerts in context.** Explain what will arrive and how often. Offer **Enable alerts** and **Maybe later**. Keep the inbox available either way.
3. **Guide installation only where needed.** On iPhone or iPad, explain how to use Share → Add to Home Screen and reopen the app from its icon. If an in-app browser lacks the action, show how to open the link in Safari. An ordinary web button cannot perform the entire iOS installation.
4. **Confirm the recipient.** Check the signed-in identity after opening from the icon. Browser and installed app storage can differ. Provide a simple way to resume an invitation securely.
5. **Ask once.** Request system permission directly from a user tap. If denied, continue normally and offer settings help on demand. Show the enabled state only after the server saves the subscription.
6. **Test with the screen locked.** Offer a test alert after a short delay so the user can lock the phone. On return, ask whether it appeared. Offer troubleshooting and a clear way to turn alerts off.

## 4. Deliver messages reliably

Store the message before sending an alert. The inbox is the source of truth. A push tells the recipient that something changed.

```text
Authenticated sender or scheduled event
                 |
         Authorize recipient
                 |
      Save message and delivery job
                 |
          Dispatch in batches
            /            \
   Web Push              Native Android (optional FCM)
            \            /
          Visible notification
                 |
     Open app, authorize and sync inbox
```

### Delivery channels

| Client | Delivery plan |
| --- | --- |
| iOS and iPadOS 18.4 or later with support | Use Declarative Web Push. The platform can display the supplied notification even if application JavaScript fails. |
| iOS and iPadOS 16.4–18.3 and other compatible browsers | Use a service worker to display a visible notification and handle taps. Retain this path for browsers without declarative support. |
| Native Android with Google Play services | Offer Firebase Cloud Messaging (FCM) as an optional dependency. Configure notification channels on Android 8+ and request notification permission on Android 13+. |
| Unsupported, offline or permission denied | Keep the inbox available and sync when connected. Show the last successful sync time for cached information. |

Detect capabilities at runtime. Send a payload that older handlers can read and test that each delivery produces only one visible alert. WebKit may remove subscriptions after repeated silent pushes. Every push must carry a meaningful, user-visible notification. Use a generic private preview such as **You have a new message**, including in the declarative fallback.

### Delivery and recovery rules

- Store the message and a pending job in one transaction. Use a stable message ID and one delivery record per intended subscription. Prevent duplicate jobs when a sender retries.
- Dispatch immediately when a job is due. Run a scheduled Worker to claim overdue jobs, delayed tests and retries after the original request ends. Use a time-limited claim so a stalled dispatcher cannot block delivery indefinitely.
- Set an expiry appropriate to the event. Retry temporary failures with bounded backoff. Remove invalid subscriptions, refresh changed registrations and stop sending after opt-out.
- Track **saved**, **accepted by provider**, **opened**, **read**, **expired** and **failed** separately. Provider acceptance alone proves neither display nor reading.
- Reconcile the inbox on launch, resume and reconnection. A missed alert must not lose the underlying message. Show unread badges only where supported.
- Open a same-origin route for the message ID, recheck authorization and offer the inbox if the message has expired. Allow users with both web and native installations to select where alerts arrive.

## 5. Protect users and app data

- Isolate each app on a separate origin. Enforce app membership and recipient access on the server for every read, send and subscription change. Test access across two apps and two accounts.
- Keep Web Push signing keys, FCM credentials and Android signing material outside client code. Treat subscription URLs and device tokens as secrets. Exclude them and message bodies from diagnostic logs.
- Protect subscription changes against cross-site request forgery. Bind short-lived, single-use invitations to the intended authenticated recipient. Unlink the device on sign-out or account change.
- Keep analytics off by default. If messaging is optional, disable FCM auto-initialization until opt-in. Provide controls to unsubscribe, remove a device and delete stored personal data.
- Define retention per app. Cache only the data needed offline. Clear private cached data on sign-out. Provide sync or an export option for irreplaceable data because browsers can evict local storage.

## 6. Operate within a small budget

For the pilot, use Cloudflare Workers with Static Assets for the web client, a Worker for the authenticated API and D1 for messages, subscriptions and pending jobs. Keep the code repository private. Review access to production and preview deployments independently.

| Planning assumption for the free tier | Design consequence |
| --- | --- |
| Direct static asset requests are free. Individual files are limited to 25 MiB. | Serve static files directly. Choose separate storage for larger APKs. |
| Workers allow 100,000 dynamic requests per day, 10 ms of CPU time per invocation and 50 external subrequests per invocation. | Measure encryption costs and batch delivery based on actual CPU use and request limits. |
| D1 includes 5 million rows read and 100,000 rows written per day across the account. | Index inbox queries, monitor shared consumption and handle quota errors gracefully. |

Recheck pricing before rollout. Free quotas can be exhausted and private GitHub Actions runs also consume allowances. A free pilot is plausible. Continuous free operation is not guaranteed.

Version static files and keep old assets available during updates. Preserve unsent edits before activating a new service worker. Use backward-compatible database migrations and test recovery separately from code rollback. Reverting a Worker does not restore D1 data.

## 7. Validate before adopting the design

**First milestone** — Run a separate pilot on a physical iPhone and Android phone. Start with a single inbox, an opt-in control and a delayed test notification. Record OS and browser versions, installation path, permissions, network state and observed results. Confirm the result on the device itself.

| Test | Acceptance criteria |
| --- | --- |
| First use from WhatsApp | A nontechnical recipient opens the app, adds it to the Home Screen and enables alerts without coaching. Declining leaves the app usable. |
| Closed app and locked screen | Send from another device. One visible notification appears under normal settings. Tapping it opens the correct authorized message. |
| Recovery and interruptions | Test swipe-away, reboot, Focus, battery saving, offline delivery, expiry and permission revocation separately. Record any missed alerts and verify inbox recovery. |
| Compatibility | Exercise both declarative and service worker delivery paths. An unsupported device still reaches the inbox. |
| Delayed delivery | End the original request, then verify the scheduler sends the test alert. Simulate an interrupted dispatch and confirm the pending job recovers. |
| Isolation and privacy | Forward an unused invitation to a different account and verify redemption fails. Account switching, expired tokens and cross-app requests cannot expose another recipient's messages. |
| Updates | A web update preserves pending edits. An Android upgrade installs over the previous APK and retains data. |
| Regression | Generate an Android-only app with the original command. Run core tests, build the APK and verify its signature without web credentials. Deploy a web-only app without Android credentials. |

**Rollout** — After the pilot passes, add the web profile and deployment workflow, then the optional notification service and native adapter. Opt existing apps in individually. Record the template version and review proposed changes before migrating customized apps.

## 8. Evidence and outstanding checks

The design draws on implementation sources, browser compatibility data, standards drafts and archived conference transcripts. These establish technical feasibility. They do not establish device-specific delivery guarantees or current distribution eligibility.

| Topic | Supporting material |
| --- | --- |
| Apple installation and account requirements | [WWDC 2023 web apps transcript](https://github.com/akash-sisodia/WWDC-Transcripts-2000-2026/blob/main/wwdc2023/10120.en.txt) · [WWDC 2025 push transcript](https://github.com/akash-sisodia/WWDC-Transcripts-2000-2026/blob/main/wwdc2025/235.en.txt) · [MDN compatibility data](https://github.com/mdn/browser-compat-data/blob/main/api/PushManager.json) |
| Web Push behavior | [WebKit declarative design](https://github.com/WebKit/explainers/blob/main/DeclarativeWebPush/README.md) · [WebKit permission checks](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/Modules/push-api/PushManager.cpp) · [Silent push handling](https://github.com/WebKit/WebKit/blob/main/Source/WebKit/webpushd/PushService.mm) · [W3C Push API draft](https://github.com/w3c/push-api/blob/gh-pages/index.html) |
| Usability and security | [Google notification guidance](https://github.com/GoogleChrome/web.dev/blob/main/src/site/content/en/notifications/use-push-notifications-to-engage-users/index.md) · [WCAG target size](https://github.com/w3c/wcag/blob/main/guidelines/sc/21/target-size-enhanced.html) · [MDN Push API security](https://github.com/mdn/content/blob/main/files/en-us/web/api/push_api/index.md) |
| Android | [FCM permissions example](https://github.com/firebase/quickstart-android/blob/master/messaging/app/src/main/java/com/google/firebase/quickstart/fcm/java/MainActivity.java) · [FCM initialization](https://github.com/firebase/firebase-android-sdk/blob/main/firebase-messaging/src/main/java/com/google/firebase/messaging/FirebaseMessaging.java) · [Android signing checks](https://github.com/aosp-mirror/platform_frameworks_base/blob/master/services/core/java/com/android/server/pm/PackageManagerServiceUtils.java) |
| Hosting and distribution | [Workers limits](https://github.com/cloudflare/cloudflare-docs/blob/production/src/content/docs/workers/platform/limits.mdx) · [Static asset billing](https://github.com/cloudflare/cloudflare-docs/blob/production/src/content/docs/workers/static-assets/billing-and-limitations.mdx) · [D1 pricing](https://github.com/cloudflare/cloudflare-docs/blob/production/src/content/partials/workers/d1-pricing.mdx) · [GitHub release access](https://github.com/github/docs/blob/main/content/repositories/releasing-projects-on-github/about-releases.md) |

**Before public distribution**, verify the current [Apple Web Push guidance](https://developer.apple.com/documentation/usernotifications/sending-web-push-notifications-in-web-apps-and-browsers) and [Android developer verification requirements](https://developer.android.com/developer-verification), including the rollout in Israel and any limited-distribution rules. Check [Google Play target API policy](https://support.google.com/googleplay/android-developer/answer/11926878) if Play distribution is selected. Direct access to these policy pages was unavailable during the initial research. Review provider terms and privacy obligations for the actual audience and data collected.
