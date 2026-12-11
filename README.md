# aridocs

A new Flutter project.

## Login API

The login form posts the entered email and password and the configured device
ID to `http://103.133.215.182:8081/Dms/auth/login`. The API currently uses plain
HTTP, so credentials are not encrypted in transit; use an HTTPS endpoint before
production. Flutter Web also requires the API server to allow the app origin
through CORS.

## Account activation

The Profile screen's Delete account action deactivates the signed-in employee
using `PUT /employee/updateStatus/{employeeId}` with the JSON boolean `false`,
then signs out. Login can offer reactivation only when the successful
`/auth/login` response includes an inactive status. The app recognizes
`isActive`, `active`, `accountActive`, `activeStatus`, `employeeStatus`, or a
`status` value such as `INACTIVE`. Confirm the actual response field with the
API before release. After the user confirms activation, the app sends the same
PUT endpoint with the JSON boolean `true` and continues sign-in.

## Legal documents

The public HTML documents are `web/privacy-policy.html` and
`web/terms-and-conditions.html`. They are included in Flutter Web deployments
at `/privacy-policy.html` and `/terms-and-conditions.html`. The same documents
are available in the app before sign-in and from the Profile screen.

Before publishing on Google Play, host the privacy policy at a publicly
accessible HTTPS URL and enter that URL in the Play Console. Confirm the
publisher and organization details and review the policy and terms for the
actual production data practices. Do not release with the current HTTP API
configuration.

## Android release signing

The Android release build reads signing values from the local, ignored
`android/key.properties` file and the keystore referenced by that file. Keep
both private and make a secure backup; never commit them. Build signed release
artifacts with `flutter build appbundle --release` and
`flutter build apk --release`. Outputs are written under
`build/app/outputs/bundle/release/` and `build/app/outputs/flutter-apk/`.

## Post-login application

After login, the app loads the employee's active role, branch, and department
from `/api/EmpRole/{employeeId}/roles/active`, then fetches dashboard counts
from `/api/dashboard/getAllCount/{employeeId}?employeeId={employeeId}`.
Dashboard charts and document/report/admin lists still use local mock data.
Build and test with `flutter analyze`, `flutter test`, and
`flutter build apk --debug`.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
