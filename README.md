# aridocs

A new Flutter project.

## Login API

The login form posts the entered email and password and the configured device
ID to `http://103.133.215.182:8081/Dms/auth/login`. The API currently uses plain
HTTP, so credentials are not encrypted in transit; use an HTTPS endpoint before
production. Flutter Web also requires the API server to allow the app origin
through CORS.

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
