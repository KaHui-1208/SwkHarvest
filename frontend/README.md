# frontend/

Clean, backend-connected Dart code for SwkHarvest.

`lib/` holds the original UI design and demo functions. `frontend/` is a
separate source root for **new features that talk to the Node.js backend**, so
that integration work does not clash with the demo screens in `lib/`.

## Structure

```
frontend/
  config/
    api_config.dart      Base URL, timeout, and the list of backend endpoints
  models/
    api_exception.dart   The error type every API call throws on failure
  services/
    api_service.dart      Entry point for every backend call (GET/POST helpers + named methods)
```

## Using it from a screen in lib/

`frontend/` sits next to `lib/`, so import it with a relative path:

```dart
import '../frontend/services/api_service.dart';
import '../frontend/models/api_exception.dart';

Future<void> _checkBackend() async {
  try {
    final result = await ApiService.testConnection();
    debugPrint('Backend says: ${result['message']}');
  } on ApiException catch (e) {
    debugPrint('Backend unreachable: ${e.message}');
  }
}
```

## Pointing at the right backend URL

Set this once at app start (e.g. in `main()`), matching how you run the app:

| Running on                         | `ApiConfig.baseUrl`                     |
| ---------------------------------- | -------------------------------------- |
| Web / desktop / iOS simulator      | `ApiConfig.localhost` (default)        |
| Android emulator                   | `ApiConfig.androidEmulator`            |
| A real phone on the same Wi-Fi     | `http://<your-computer-LAN-IP>:5000/api` |

```dart
import '../frontend/config/api_config.dart';

void main() {
  ApiConfig.baseUrl = ApiConfig.androidEmulator; // if testing on Android emulator
  runApp(const SwkHarvestApp());
}
```

## Running the backend

```bash
cd backend
npm install
npm run dev      # starts on http://localhost:5000, routes under /api
```

## Adding a new endpoint

1. Add the backend route in `backend/src/routes/`.
2. Add its path to `ApiEndpoints` in `config/api_config.dart`.
3. Add a method to `ApiService` that calls `getJson(...)` / `postJson(...)`.
