# PG Connect Flutter starter

## FOSSA dependency scanning

The `FOSSA` GitHub Actions workflow analyzes the Flutter dependency graph, then
fails the **FOSSA dependency policy** job if FOSSA reports more than five
issues. The limit includes all reported policy and vulnerability issues,
regardless of severity. It runs on pushes to `main`, same-repository pull requests
targeting `main`, and manual dispatch.
Fork pull requests are skipped because repository secrets are unavailable to
untrusted forks; do not treat a skipped check as a successful scan.
Push scans run after GitHub receives the push; use a required pull-request check
to block merges that fail the policy.

To enable it:

1. Create a FOSSA organization and API key with permission to analyze and test
   projects. Configure the organization's licensing and security policies.
2. In GitHub, add the key as the repository Actions secret `FOSSA_API_KEY`
   (**Settings > Secrets and variables > Actions**). Never paste it into code,
   issues, logs, or chat. Configure the backend repository separately.
3. Merge this workflow into the default branch and run **Actions > FOSSA > Run
   workflow**. Inspect the analysis summary and FOSSA dashboard for the Dart
   graph, strategy fallback warnings and findings.
   The job fails explicitly if the secret is missing, analysis or the policy
   check fails, or the issue limit is exceeded. A full-access API token is
   required to read issue details. After confirming the baseline, configure GitHub branch
   protection to require the job if desired.

The workflow uses Flutter 3.50.1, the committed lockfile, Java 21 and a
version-pinned, SHA-256-verified FOSSA CLI. FOSSA receives dependency graphs
and project/revision metadata; CLI telemetry, first-party license scans and
organization-wide custom license searches are disabled. The workflow does not
enable snippet scans, vendor discovery, or source-archive uploads. A local scan
with Java 21 also discovered Android Gradle dependencies, but Android coverage
on the GitHub runner and iOS native dependencies have not been verified.
Inspect the scan summary before relying on native coverage. Unsupported
ecosystems, unresolved projects and path dependencies may also be omitted.
Local developer Firebase configuration and API keys must not be added to Git.

The Android app constrains transitive Kotlin serialization libraries through
the 1.13.0 BOM to include the JSON nesting fix. FOSSA also scans plugin and
build-tool configurations separately, so older versions may still appear in
its report. Check the relevant dependency configuration before remediation;
do not assume a reported dependency is present in the release app.

Android lint and Unified Test Platform configurations override specific older
Apache Commons Lang, HttpClient, Guava, Bouncy Castle and Kotlin runtime
versions; the test platform also overrides older Netty versions. Individual
plugin configurations align Kotlin serialization, the Compose BOM, Play Services
and the Kotlin runtime. The Compose BOM update does not change the resolved
release runtime library versions. Recheck these constraints when upgrading their
owning plugins, and run instrumented tests on a device after changing build tools.

Android builds require SDK Platform 37.1. Secure storage remains on the 10.x
migration release: upgrading directly from 9.x to 11.x can lose older Android
storage data. Test upgrades of existing installations before any later major
upgrade. The owner document picker enforces the 5 MB limit while reading.

The Kotlin plugin separately pins an older compiler for its ABI compatibility
classpath. It can appear in FOSSA even though the app uses Kotlin 2.5.0; do not
override this compatibility classpath without a supported upstream update.

## Local development

Run the backend with the `dev` profile and PostgreSQL first. For the backend
currently listening on port 8081, start an Android emulator and run:

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8081/api/v1 --dart-define=DEVELOPMENT_OTP=true
```

For a USB-connected Android phone, build the local test APK with:

```bash
flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8081/api/v1 --dart-define=DEVELOPMENT_OTP=true
adb -s PHONE_DEVICE_ID reverse tcp:8081 tcp:8081
```

Install `build/app/outputs/flutter-apk/app-debug.apk`. Keep the phone connected
and the backend running; this APK does not include a backend or work against a
hosted service. Repeat ADB forwarding after reconnecting the phone. Emulator
builds use `10.0.2.2`, not the phone's forwarded localhost address.

The iOS runner targets iOS 15 or later. Building and running it requires Xcode,
an iOS simulator or device, and CocoaPods or Flutter's Swift Package Manager
support. Select your own bundle identifier and signing team in Xcode before
running on a physical device. The generated `com.example.pgConnect` bundle ID
is a placeholder.

For an iOS simulator set `API_BASE_URL=http://localhost:8081/api/v1`. The backend
currently binds to localhost; a physical device needs a backend address it can
reach and an appropriately secured development network. Android debug builds
allow HTTP for local development; iOS allows local networking for simulator
development. Use HTTPS for deployed systems. The iOS runner and Stripe
checkout have not yet been built or tested on an iOS device or simulator.

Enter a phone number including the country code. The backend returns a
development OTP displayed in the app; no SMS is sent. The code expires after
five minutes. This login is available only in Flutter debug builds with the
explicit `DEVELOPMENT_OTP` flag and must never be enabled on an exposed server.
The session is stored in secure storage and `/me` determines owner access.

## Monthly electricity bills

Open **Account/Profile > Electricity bills**. An owner can select a property
and room, enter a monthly total or meter readings and a per-unit rate, and
select every actual resident with their inclusive occupancy dates. Review the
daily-prorated suggestions, adjust individual shares if needed, confirm the
roster, and publish. Vacant-day costs are distributed among the listed
residents. The server requires shares to equal the room total.

Owners can invite existing app users as property-specific electricity
co-workers; invitees accept from the same screen. Access can be revoked by the
owner and does not grant other owner permissions. Unlinked walk-in residents
block publication; this app does not yet provide an account-linking workflow
for them. Actual occupancy dates must be entered for each bill because
historical check-in and checkout dates are not reliably recorded.

Residents can view their room bill and their share from **Electricity bills**
and pay a positive share from **Invoices**, using the existing test-only
checkout. A zero share has no payable invoice. Publishing and corrections
create inbox notifications, with unpaid reminders three days before and on
the due date. Push requires the existing opt-in and Firebase configuration.
Corrections are blocked after a payment or any payment session has been
created, including a cancelled session, to avoid changing an amount that a
gateway might still collect.

## Operations and admin

The bell opens a persistent inbox; the Profile page provides **Notifications**,
**Payments and receipts**, **Help and support**, and **Account deletion**.
The admin workspace is available only in the separate admin app. Both residents and
owners use the same support/inbox/account controls. Inbox badges refresh every
30 seconds and on push messages; paginated lists have refresh/load-more controls.

Receipts are fetched from scoped, server-verified endpoints before PDF export.
Use **Share / save PDF** to pass a payment/refund acknowledgement to the device
share sheet. Current gateway records are labelled **TEST MODE**, not GST tax
invoices. Refund receipts are separate; an unpaid invoice or offline cash record
does not fabricate a platform receipt.

Support includes ticket creation, conversations and administrator replies/status
updates. Real phone/email buttons appear only when configured on the backend;
otherwise the app explains that direct contact is unavailable. Deletion is a
reviewed request with visible blockers and review notes. Personal data is
anonymized only after approval; required financial/booking records are retained.
The app does not automatically cancel stays or forfeit refundable money.

Admin access comes from `/me.isAdmin` and is checked again by every backend
admin API. With Firebase authentication enabled, Admin workspace also requires
an authenticator code. A trusted operator provides the one-time setup code;
add the displayed secret to an authenticator app and confirm its six-digit code.
The admin session is held in secure storage for up to eight hours. If it expires
while the workspace is open, return to the main screen and tap **Recheck**.
If the authenticator is lost, contact the trusted operator for identity-checked
recovery. Never share setup codes or authenticator secrets in chat. Local
development OTP behavior remains unchanged. The area includes owner approvals, support/deletion queues, linked
read-only financial/booking records and audit history. Weekly payouts still
show `TEST_SIMULATED`; this release does not enable live money transfers.

### Separate Android admin app

Build the admin app with `--dart-define=ADMIN_APP=true`; it has application ID
`com.example.pg_connect.admin` and can be installed alongside the customer app.
It uses the same server-side admin role and, in Firebase mode, TOTP verification.
It does not register new customer accounts. Its **Owner authenticator recovery**
screen allows an administrator to reset an owner's authenticator after
independently verifying their identity. Reset actions are audited.

For Firebase phone sign-in, register `com.example.pg_connect.admin` as a
separate Android app in the intended Firebase project, add the appropriate
signing SHA-1/SHA-256 fingerprints, and supply **that app's** Firebase Android
app ID and client API key in a private local dart-defines file. The admin build
initializes Firebase from these explicit options and does not apply the customer
Google services configuration. Background push is not supported in this build.
For example:

```bash
flutter build apk --debug --dart-define=ADMIN_APP=true \
  --dart-define-from-file=/path/outside/repository/admin-firebase-test.json
```

Use the test project and fictional phone numbers only for local testing.
Firebase admin sign-in and TOTP enrollment on this separate package still
require end-to-end verification. The local-only document storage limitation
described below also applies; this is not a production deployment.
The example package IDs and existing debug signing configuration must be
replaced before any production release.

### Separate Android owner app

Build with `--dart-define=OWNER_APP=true`; its application ID is
`com.example.pg_connect.owner`, distinct from the customer and admin apps.
Register that package and its signing fingerprints in the same Firebase project
and supply its own Firebase Android configuration in a private dart-defines
file. For example:

```bash
flutter build apk --debug --dart-define=OWNER_APP=true \
  --dart-define-from-file=/path/outside/repository/owner-firebase-test.json
```

Owners sign in by phone and submit documents for admin review. After approval,
Firebase owners enroll an authenticator; the owner session lasts eight hours.
Contact an administrator for identity-verified authenticator recovery. Existing
owners retain their features, subject to MFA. The owner app, Firebase sign-in,
and document review require end-to-end testing before use; they are not
production-ready.

### Device notifications

Android push builds also require the matching local
`android/app/google-services.json`. It is ignored by Git. The Google services
Gradle plugin generates native Firebase resources so messages can initialize
Firebase when Dart is not running. Push-enabled builds fail explicitly if this
file is missing; ordinary builds without Firebase configuration still work.

The current local project is `pg-connect-test`, Android package
`com.example.pg_connect`. Its downloaded client configuration and generated
Dart definitions are stored privately under
`$HOME/.config/pg-connect/pg-connect-test/`. To run the push-enabled emulator app:

```bash
flutter run -d emulator-5554 \
  --dart-define-from-file="$HOME/.config/pg-connect/pg-connect-test/flutter-push-defines.json" \
  --dart-define=API_BASE_URL=http://10.0.2.2:8081/api/v1
```

For the USB-phone APK, use the same definitions with
`API_BASE_URL=http://127.0.0.1:8081/api/v1` and the ADB forwarding instructions
above. These definitions enable push, not Firebase phone authentication; local
development OTP and all existing payment test gates remain unchanged.
Device permission/opt-in is required. An FCM accepted-send result alone is not
proof that Android displayed the notification; verify foreground banners,
background notifications and normal app termination separately. Android
force-stop intentionally suppresses messages until the app is opened again.

Build with `FIREBASE_PUSH_ENABLED=true` plus the Firebase client values listed
below (project ID, sender ID and platform app ID/API key). Set the matching
backend `PGCONNECT_PUSH_ENABLED`/project and secure server credentials. Client
configuration is not a service-account credential. For local push with
development OTP, leave `FIREBASE_AUTH_ENABLED=false` and set `DEVELOPMENT_OTP=true`;
production phone authentication uses its separate validated setup.

In **Notifications**, choose **Enable device notifications** to request OS
permission and register the device. Opt-in is stored per account; logout removes
server tokens. **Disable on this device** unregisters the token but does not
change the OS permission. Foreground updates show a banner; tapping a background
notification opens the inbox, which loads details under the current login.
The integration intentionally uses FCM's compatible token API, not the newer
opt-in Firebase Installation ID addressing API, to match the backend Admin SDK.
Android declares notification permission and disables automatic messaging
initialization until opt-in. iOS additionally needs Push Notifications,
Background Modes / remote notifications, signing and an APNs key in Firebase;
iOS has not been built or validated here.

Missing client/server configuration is explicit in the app. Real Firebase
delivery with `pg-connect-test` has been verified on the Android emulator:
the foreground update banner appeared, the background Android notification
appeared, and tapping it opened the inbox. These sends used the real FCM
service, not gateway doubles. Normal process-termination, physical-phone and
iOS delivery remain unverified. A server `SENT` record or an inbox item alone
is not proof that the device displayed a notification.

## Firebase phone sign-in (test setup)

Firebase sign-in is separate from development OTP. Register the Android
package shown in `android/app/build.gradle.kts` with the test Firebase project,
enable Phone authentication and add the debug signing SHA-1 and SHA-256.
Configure fictional test numbers in Firebase; do not share their codes. For
Android app verification on other builds, register the appropriate release
signing fingerprints as well. A production build needs its own project and the
intended production app identifier, rather than the current example ID.

Create a local JSON file outside the repository containing Firebase's **client**
configuration (not a service-account key):

```json
{
  "FIREBASE_AUTH_ENABLED": "true",
  "FIREBASE_PROJECT_ID": "your-test-project-id",
  "FIREBASE_MESSAGING_SENDER_ID": "your-sender-id",
  "FIREBASE_ANDROID_APP_ID": "your-android-app-id",
  "FIREBASE_ANDROID_API_KEY": "your-android-client-api-key",
  "API_BASE_URL": "http://10.0.2.2:8084/api/v1"
}
```

Obtain these values from Firebase project settings for the registered Android
app. Run a separate Firebase-configured backend and fresh database as described
in the backend README, then build with
`flutter run --dart-define-from-file=/path/outside/repository/firebase-test.json`.
Do not set `DEVELOPMENT_OTP` in this build. Release builds require HTTPS for the
API. Firebase maintains the session and refreshes ID tokens; signing out
revokes sessions on all devices. Test sign-in, refresh and revocation against
the configured project before relying on them.

For iOS, register a separate iOS app and supply `FIREBASE_IOS_APP_ID`,
`FIREBASE_IOS_API_KEY` and `FIREBASE_IOS_BUNDLE_ID` alongside the common
settings. iOS phone authentication also requires Apple signing and Firebase's
APNs / reCAPTCHA setup. The iOS integration has not been built or tested.
Real SMS is subject to Firebase billing and quotas; fictional test numbers are
for development only.

Run the existing development-login tests with
`flutter test --dart-define=DEVELOPMENT_OTP=true`.

## CI quality and security checks

The GitHub Actions workflow runs Flutter analysis and tests on every push.
It can also be started manually from the Actions tab. It does not currently
run dedicated secret, infrastructure-as-code, or dependency-policy scans.
CI uses Flutter 3.50.1; the app requires Flutter 3.47 or newer.

## Connected screens

### Instant bookings, walk-ins and settlements (test mode)

Enable `INSTANT_BOOKING_ENABLED=true` on the backend. Near-term bookings ask
for an exact move-in date from today through the next seven days. After review,
a ten-minute checkout hold is created and the full configured advance is paid
through native **Razorpay test checkout**. Only backend-verified capture
confirms the bed; a mobile callback is not proof of payment. Resume a checkout,
release its hold, or check refunds from **Bookings**. SDK checkout is never
opened with a live key. Positive advance and backend test credentials are
required; zero advance does not silently create a free booking.

Later dates (8-365 days ahead) create enquiries only, with no payment or bed
reservation. These are available even when every bed is occupied. View them
from **Bookings > Future move-in enquiries**.

Owners tap an active bed in **My PGs > Inventory** to register a walk-in with
resident details, move-in date and cash/UPI/bank advance actually collected.
Internet is required; the server checks the same inventory and checkout holds.
These payments are **recorded by the owner**, not gateway-verified or credited
to the platform ledger. Phone numbers do not link residents to customer
accounts, so online invoicing is unavailable for unverified walk-in residents.

Owners record actual check-in from **Bookings**; collected online advance is
held until then. **Weekly settlements** shows the test ledger, 5% commission
on paid rent only, an INR 1,000 reserve per owner, refunds and recoverable owner
debt. Weekly batches are **simulations**, not bank transfers. Test refunds can
be requested from booking/invoice payment details. Before owner-recorded
check-in, customer cancellation returns the full online advance; afterwards,
owners return amounts under the disclosed terms. Refunds are not instant.
Live payments/payouts, production marketplace onboarding and long-term deposit
returns are not implemented; see the backend README for required configuration.

### Room pricing and legacy booking requests

Owners configure each room's monthly rent without food, optional total rent
with food, total one-time advance and refundable portion. The remainder is
non-refundable and requires a reason. A positive advance requires payment and
refund terms, including the refund timeline. Existing rooms retain their rent,
with food unavailable and zero advance until configured by the owner.

Customers see this breakdown in PG details and choose their food option in
the review sheet. Dismissing the sheet submits nothing. When instant booking
is disabled, the legacy request flow charges nothing and requires owner
approval. The selected rent,
advance breakdown and terms are saved with the booking and shown to both
customer and owner. Post-check-in refundable amounts are subject to those terms.
Historical bookings whose prices
were not recorded are labelled explicitly. If pricing changes before submission,
the details refresh and the customer must review and confirm again.

### Location and Maps

Discovery requests location permission while in use, resolves the current city
using the device geocoder, and prioritizes that city's PGs before pagination.
Other cities remain visible and search filters still apply. If detection fails
or permission is denied, a visible message allows retry and normal search.
Exact coordinates are not sent to the backend or stored. Tapping a property's
address opens a Google Maps search in an external app or browser.

The app loads properties and available beds, submits booking requests, lists and
cancels pending customer bookings after confirmation, and shows invoices. Approved owners can see
their dashboard, property list and bookings, approve or reject requests, and
mark approved bookings completed after confirmation. Completing a booking frees
the bed but does not change existing invoices.
Each customer may have one pending or approved booking per property; cancelling
a request, rejection or completion permits another when no active booking
remains. Existing duplicate requests must be reviewed individually.
Other beds show a disabled **Request** button while an active booking remains.
Owners can add and edit properties, rooms and beds, and create invoices for
approved bookings. From a property, use **Manage photos** to upload JPEG or
PNG images (up to 10 photos, 5 MiB and 16 megapixels each), choose the cover,
change their order or delete them. Photos on active properties are public;
customers can swipe the gallery or tap a thumbnail to view them. Remove
sensitive image metadata such as location before uploading. Owners can
create an invoice from the invoice tab by selecting an approved booking, or
directly from an approved booking.
The owner overview shows the latest pending booking requests with approval and
rejection actions. Property and booking lists are capped at 100 by the API; when
that limit is reached, overview counts are lower bounds and pending requests
only cover the 100 most recent bookings.
Owners can select standard amenities using **Manage amenities**. Residents can
search by property, city or area, filter by maximum rent, available beds and
amenities, load more results, and save properties from their detail pages.
Search updates after typing; use **Apply filters** in the filter sheet or the
quick filters to refine results. Saved properties are account-specific and can also be saved or
removed using the heart on a listing. Customer and owner navigation include
dedicated saved-stays and invoice tabs respectively.
The separate owner app handles applications and owner operations; the customer
app no longer switches to the owner workspace. Applications require one business registration document and one
property-authority document (JPEG, PNG or PDF, up to 5 MB each). An administrator
reviews them in the protected mobile workspace. Existing owners can continue
using existing properties, but cannot create new ones until verified. Rejected
applications can be resubmitted after 24 hours.

**Development only:** document storage is enabled in the `dev` profile or the
explicitly configured localhost-only Firebase test mode described in the
backend README. Use fictional documents, never real business or identity documents.
The local backend encrypts document contents and requires a running ClamAV
scanner; an unavailable scanner blocks submission. Administrators must open
legacy unscanned documents before approving an application. The storage and
scanner setup are not production-ready. Documents are retained across rejection
and resubmission; approved account deletion removes their database rows, but
backups may retain copies. Submitted documents have no timed deletion; an
encrypted temporary upload draft expires after 24 hours. Legal review is still
required. See the backend README before deployment.

## Still to build

- End-to-end Firebase sign-in validation and production security hardening.
- Invoice editing, cancellation and automated recurring billing.
- Real Razorpay/Stripe sandbox validation, disputes and production readiness.
  Do not enable live payments.
- Production photo storage, subscriptions and broader device tests.
- Physical-device/terminated-process/iOS push validation, production contact details, statutory tax
  invoicing and legally defined retention/backup erasure procedures.

Never put Stripe secret keys in the app. A client callback is not proof of
payment; the backend must verify and record payment state.

## Stripe test checkout

Enable Stripe test checkout and configure webhook forwarding on the backend as
described in its README.
Restart the backend after configuring the sandbox key and webhook secret. Then
rebuild and run the app with your sandbox **publishable** key:

```bash
flutter run -d emulator-5554 \
  --dart-define=API_BASE_URL=http://10.0.2.2:8081/api/v1 \
  --dart-define=DEVELOPMENT_OTP=true \
  --dart-define=STRIPE_TEST_CHECKOUT=true \
  --dart-define=STRIPE_PUBLISHABLE_KEY=<your-test-publishable-key>
```

Replace the placeholder with your own `pk_test_` key. Do not supply a Stripe
secret key to Flutter. Open an unpaid invoice to start test checkout. Payments
go to the platform account; there are no owner payouts. The app displays
pending until the server confirms the payment and can resume or cancel an open
payment. Never use live cards in this test flow.

Native plugin changes require a full rebuild; hot reload is insufficient.
For an iOS simulator, select its device ID and replace the Android API URL with
`http://localhost:8081/api/v1`. The iOS URL scheme is configured for Stripe
redirects, but iOS checkout still needs end-to-end testing.
