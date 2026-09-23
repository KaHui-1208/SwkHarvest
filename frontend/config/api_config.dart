/// Central configuration for talking to the SwkHarvest Node.js backend.
///
/// The backend runs on the port defined in `backend/.env` (default 5000) and
/// mounts every route under `/api` (see `backend/src/server.js`).
class ApiConfig {
  ApiConfig._();

  /// The base URL every request is prefixed with.
  ///
  /// Change this to match how you are running the app:
  ///   * Web / desktop / iOS simulator : [localhost]
  ///   * Android emulator              : [androidEmulator]
  ///   * A real phone on the same Wi-Fi : `http://<your-computer-LAN-IP>:5000/api`
  static String baseUrl = localhost;

  static const String localhost = 'http://localhost:5000/api';
  static const String androidEmulator = 'http://10.0.2.2:5000/api';

  /// Applied to every request so a dead backend fails fast instead of hanging.
  static const Duration timeout = Duration(seconds: 15);
}

/// Known backend endpoints, relative to [ApiConfig.baseUrl].
///
/// Add one entry here per backend route so paths are never hard-coded in
/// feature code.
class ApiEndpoints {
  ApiEndpoints._();

  /// `GET /api/test` — health check that the backend is reachable.
  static const String test = '/test';
}
