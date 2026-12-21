# Registration — Presentation Layer Documentation

This module implements first-launch account creation: it collects a single **username** and registers a **local device user** against the API, persists device/auth state, auto-logs-in the new user, and replaces the screen with `HomeScreen`. The `presentation/` layer is divided into **1 presentation group**:

1. `screens/` — Registration screen (name form, validation, error banner, submit + auto-login)

**Overall user flow (UI journey):**
```
SplashScreen (app launch; stored app_state = unregistered / first launch)
   └── screens/ (RegistrationScreen: enter "Username", tap "Register Now")
          └── registrationProvider.registerUser → POST /user/register/local
                 └── persist device_id, app_state=registered, auth_type=local, login_status=loggedIn
                        └── authProvider.loginLocal (POST /auth/login/local → GET /auth/session)
                               └── success → pushReplacement HomeScreen
```

---

## Start Here — Entry Map (for new developers)

Use this path to trace the feature from the first tap to landing on Home:

1. **Entry point (app launch)** — `lib/main.dart:85`, `lib/features/splash/screens/splash_screen.dart:34-39`
   - `main.dart` sets `home: const SplashScreen()` (line 85). Splash runs `splashProvider.initialize()` (`splash_screen.dart:21-23`), which calls `storage.initIfEmpty()` (writes `app_state = unregistered`, `login_status = 'false'`, and the device ID) and reads `app_state`.
   - `case AppState.unregistered:` returns `const RegistrationScreen()` (`splash_screen.dart:37-38`), only after `splash.status == SplashStatus.success` and `appState != null` (lines 30-32).
2. **RegistrationScreen** — `lib/features/registration/screens/registration_screen.dart:9` (build at line 41)
   - Watches `registrationProvider` (line 42). No `initState`; no automatic loading on open.
   - The form (`_buildForm`, line 107) contains one field: **"Username"** (`username` / `Nama Pengguna`), hint `name_hint` (`e.g., Jane Doe` / `Contoh: Bu Siti`), `TextInputType.name`, `TextCapitalization.words`, required validator at lines 127-129 (`name_required`).
   - The **"Register Now"** button (`_buildRegisterButton`, line 207) is disabled while `RegistrationStatus.loading` (lines 208-209, 215); tap calls `_onRegister` (line 26).
3. **Submit** — `registration_screen.dart:26-37`
   - `_onRegister` validates the form (line 27) and calls `registrationProvider.notifier.registerUser(_nameController.text.trim())` (lines 29-31; provider at `registration_provider.dart:16`).
   - `registerUser` sets `loading` (line 17), resolves the device ID (lines 22-26: debug → random 16-char string; otherwise stored ID → `UniqueDeviceIdentifier` → `''`), and calls `ApiService.registerLocal(name: name, deviceId: deviceId)` (`registration_provider.dart:28`).
   - On success it persists `deviceId` (line 30), `app_state = registered` (line 31), `auth_type = local` (line 32), `login_status = loggedIn` (line 33), then calls `await ref.read(authProvider.notifier).loginLocal()` (line 36) — which runs `POST /auth/login/local` and `GET /auth/session` (see the Auth documentation).
   - It sets `RegistrationStatus.success` (line 38) and returns `true` (line 39); `ApiException` sets `error` + server message (lines 40-45); any other error sets `error` + `'Terjadi kesalahan. Coba lagi.'` (lines 46-52).
4. **Navigation** — `registration_screen.dart:33-36`
   - On `success && mounted`, `Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()))` (lines 33-36) replaces the splash route with Home.
   - On failure, `RegistrationScreen` renders `_buildErrorBanner` (line 57-58, builder at line 180) with the provider message or `general_error` fallback, and stays on the form with the button re-enabled.

**Debugging shortcuts:**
- Endless error banner / message source → `registration_provider.dart:40-52` + `lib/core/services/api_service.dart:43-47`.
- Device ID being weird (random) → `registration_provider.dart:21-26` (`APP_DEBUG` flag) + `_generateRandomString` (line 55).
- Registered but auto-login failed → `registration_provider.dart:28-36` (persistence happens before `loginLocal`) + `auth_provider.dart:82-95`.
- Home shows no orders / "Pengguna belum terautentikasi" right after registering → `registration_provider.dart:36` + `auth_provider.dart:70-95` + `home_provider.dart:22-35`.
- "Registered" state on next launch still goes to Login → `splash_screen.dart:34-39` + `storage_service.dart` `getAppState` / `setAppState`.
- Name validation / capitalization / localized labels → `registration_screen.dart:122-150` + `assets/translations/{en,id}.json`.
- Error banner styling / fallback text → `registration_screen.dart:180-205` (`general_error`).

---

## 1. `screens/` — Presentation 1: Registration Screen

### Purpose
Collects a **single username** and registers a **local (device-bound) user**: it calls `POST /user/register/local`, writes device/app/auth state to secure storage, automatically logs the user in through `authProvider.loginLocal()`, and on success **replaces the route with `HomeScreen`**.

### Files
- `registration_state.dart` — `RegistrationState` + `RegistrationStatus` (`initial`, `loading`, `success`, `error`).
  - Fields: `status` (default `initial`), `message` (`String?`).
  - `copyWith` (lines 12-17) uses `??` for both fields, so `message` can never be cleared back to `null`. `success` is stored by the provider but the screen does not read it for navigation (navigation uses the boolean return of `registerUser`).
- `registration_provider.dart` — `RegistrationNotifier extends Notifier<RegistrationState>` with actions:
  - `build()` (line 14) — returns `const RegistrationState()` (`initial`).
  - `registerUser(String name)` (line 16) — sets `loading` (line 17); resolves `deviceId` using `APP_DEBUG` lowercase check (line 21): debug builds use `_generateRandomString(16)` (lines 22-23, method at 55-62) instead of `storage.getDeviceId()`; otherwise falls back to `UniqueDeviceIdentifier.getUniqueIdentifier()` and finally `''` (lines 24-26). Calls `ApiService.registerLocal` (line 28), **does not inspect the response body**. Persists `deviceId` (line 30), `appState = registered` (line 31), `authType = local` (line 32), `loginStatus = loggedIn` (line 33), then awaits `authProvider.notifier.loginLocal()` (line 36). Sets `success` (line 38) / returns `true`. Catches `ApiException` → `error` with `error.message` (lines 40-45); catches everything else → `error` with hardcoded `'Terjadi kesalahan. Coba lagi.'` (lines 46-52); returns `false`.
  - `_generateRandomString(int length)` (line 55) — alphanumeric (A–Z, a–z, 0–9) string using `dart:math` `Random()`, used only in debug.
  - Exposed as `registrationProvider` (line 67) — `NotifierProvider<RegistrationNotifier, RegistrationState>`.
- `screens/registration_screen.dart` — `RegistrationScreen` (`ConsumerStatefulWidget`, line 9).
  - `_formKey` (line 17) and `_nameController` (line 18); controller disposed in `dispose()` (lines 21-24).
  - `_onRegister` (line 26) — validates (line 27), calls `registerUser` with trimmed name (lines 29-31), and on `success && mounted` does `Navigator.pushReplacement(HomeScreen)` (lines 33-36). **No SnackBar or error handling of its own** — failures surface via state.
  - Watches `registrationProvider` (line 42). Header (`_buildHeader`, line 68): scissors icon, **"Create Account"** (`register_account` / **"Daftar Akun"**), subtitle **"Enter your name to start using Jahitin."** (`register_subtitle` / **"Masukkan nama Anda untuk mulai menggunakan Jahitin."**).
  - Form (`_buildForm`, line 107): **"Username"** label (`username` / **"Nama Pengguna"**), single `TextFormField` (line 122) with `name` keyboard, `TextCapitalization.words`, hint `name_hint`, person icon, and required validator (lines 127-129, `name_required`).
  - Error banner (`_buildErrorBanner`, line 180): rendered only when `status == RegistrationStatus.error` (lines 57-58); red outline/tinted container with error icon and `message ?? context.tr('general_error')` (line 197).
  - Submit button (`_buildRegisterButton`, line 207): watches provider for `loading` (lines 208-209), disabled during loading, shows a white spinner (lines 225-231) or **"Register Now"** (`register_now` / **"Daftar Sekarang"**) text.
  - No back button/AppBar; the screen is the splash child on first launch.

### UI perspective
> On a first launch (no stored `app_state`), the splash screen hands you directly to the registration page. You see the scissors logo, the bold heading **"Create Account"** (Indonesian: **"Daftar Akun"**), and the subtitle **"Enter your name to start using Jahitin."** (Indonesian: **"Masukkan nama Anda untuk mulai menggunakan Jahitin."**).
>
> There is one field labeled **"Username"** (Indonesian: **"Nama Pengguna"**) with the placeholder **"e.g., Jane Doe"** (Indonesian: **"Contoh: Bu Siti"**). Capitalization is applied per word. Tapping **"Register Now"** (Indonesian: **"Daftar Sekarang"**) first checks the field; an empty name shows **"Name cannot be empty"** (Indonesian: **"Nama tidak boleh kosong"**). While the request runs, the button is disabled and shows a spinner.
>
> If registration fails, a red error banner appears above the button with the server's message or the generic fallback **"An error occurred. Please try again."** (Indonesian: **"Terjadi kesalahan. Silakan coba lagi."**); the button becomes active again for another attempt and the entered name remains in the field. If registration and the automatic local login succeed, the page is immediately replaced with the Home screen — no success message is shown. The error banner is only cleared when a new submission starts (the state is replaced wholesale with `loading` at `registration_provider.dart:17`).

### APIs Used
All HTTP calls go through the static methods in `lib/core/services/api_service.dart`: base URL from `API_URL` in `.env` via `flutter_dotenv` (throws `ApiException` if missing, `api_service.dart:20`), `Content-Type: application/json` for POST, 15-second timeout, and non-2xx responses throw `ApiException` with the body's `message`/`error` field or a fallback string. Each request uses the top-level `http` convenience functions (no long-lived `http.Client`). Bodies are `jsonDecode`d before status handling, so non-JSON error pages raise `FormatException` (caught by the generic catch → hardcoded Indonesian message).

| API / Integration | Endpoint & method | Usage |
|---|---|---|
| `ApiService.registerLocal` | `POST /user/register/local` (`api_service.dart:23`), body `{"name": "<name>", "device_id": "<deviceId>"}` | Called by `registerUser` (`registration_provider.dart:28`). Response body is **ignored**; only 2xx vs. `ApiException` matters. Non-2xx message prefers `message`, then `error`, else `'Registrasi gagal (<status>)'` (`api_service.dart:43-46`), surfaced in the error banner. |
| `ApiService.loginLocal` (indirect via `authProvider.loginLocal`) | `POST /auth/login/local` (`api_service.dart:50`), body `{"device_id": "<deviceId>"}` | Triggered by `registration_provider.dart:36` after persistence; returns `data.token`, saved to secure storage (`auth_provider.dart:86-89`). Failures propagate out of `registerUser` (caught by its generic catch → hardcoded message) even though registration already succeeded on the server. |
| `ApiService.userSession` (indirect via `getUserData`) | `GET /auth/session` (`api_service.dart:99`), `Authorization: Bearer <token>` | Called from `getUserData` (`auth_provider.dart:76`) inside `loginLocal` to populate `AuthState.user` from `data`. |
| Device integration — `UniqueDeviceIdentifier.getUniqueIdentifier` | — | Used as fallback for `device_id` (`registration_provider.dart:25`) when storage has no device ID; also used during `StorageService.initIfEmpty`. Wrapped in try/catch only inside `StorageService`; here a plugin failure falls into the generic catch. |
| Local storage (`StorageService` / `FlutterSecureStorage`) | keys in `lib/core/constants/storage_keys.dart` | `getDeviceId` (`registration_provider.dart:24`), `setDeviceId` (line 30), `setAppState(StorageAppState.registered)` (line 31), `setAuthType(StorageAuthType.local)` (line 32), `setLoginStatus(StorageLoginStatus.loggedIn)` (line 33). No permission prompt. |

Note: `StorageService.initIfEmpty` writes `login_status` as the string `'false'` (`storage_service.dart:29`), while registration later writes `StorageLoginStatus.loggedIn = 'loggedIn'` (`storage_keys.dart:34`) — the two values are inconsistent in format. In debug mode (`APP_DEBUG=true`), a new random 16-character device ID is generated on every registration attempt and then persisted via `setDeviceId`.

### Provider Lifecycle
- **`registrationProvider`** — `NotifierProvider<RegistrationNotifier, RegistrationState>`, **global — never disposed** (no `autoDispose`).
  - Created on the first `ref.watch` in `RegistrationScreen.build` (`registration_screen.dart:42`); `build()` returns `initial`.
  - `registerUser` replaces the state at the start of each call (`registration_provider.dart:17`), clearing the previous error message — a **good pattern** compared to `copyWith`-only mutations.
  - Never reset after success: the screen is replaced by `HomeScreen`, but the provider stays at `success` for the app's lifetime.
  - **Debugging note:** persistence happens **before** the automatic login (`registration_provider.dart:30-36`). If `loginLocal()` throws (e.g. `deviceId!` is null at `auth_provider.dart:86` or the login/session request fails), `registerUser` falls into the generic catch, sets `error`, and returns `false`: the user sees the error banner and stays on registration even though storage says `app_state = registered` and the server already created the user. Relaunching the app then skips registration and goes to `LoginScreen`.
  - **Debugging note:** `registerUser` awaits `loginLocal` but that method only sets `AuthStatus.loading` and a `user` via `getUserData`; it never sets `AuthStatus.authenticated` (`auth_provider.dart:82-95`). `RegistrationScreen` still navigates on the boolean return, so `HomeScreen` opens with `HomeNotifier` seeing `loading` — `homeProvider`'s initial auto-fetch requires `authenticated` (`home_provider.dart:22`), and `fetchOrders` fails with `'Pengguna belum terautentikasi'` (`home_provider.dart:30-35`). Look here if Home shows an error/empty list right after registering.
  - **Debugging note:** because `copyWith` uses `??` (`registration_state.dart:12-17`), a previous error `message` can never be cleared except by the wholesale state replacement at `registration_provider.dart:17`.
  - **Not best practice:** without a route listener or explicit success navigation, success is communicated only through a boolean return; `registerUser` performs a multi-step side-effect chain (register → persist 4 keys → auto-login) with no rollback when auto-login fails, leaving storage and UI out of sync; a global never-disposed provider; debug-only random device ID makes local accounts device-inconsistent across sessions; `UniqueDeviceIdentifier` failures are silently swallowed to an empty string `''` when storage has no value (`registration_provider.dart:25-26`).
  - **Debugging note:** `_onRegister` checks `success && mounted` (`registration_screen.dart:33-34`, good) but has no `try` around `registerUser`; all expected failures are converted to `false` by the provider, so no exception should escape.
  - **Good disposals:** `_nameController` is disposed in `dispose()` (`registration_screen.dart:21-24`); `ApiException` is caught and mapped to state before the generic catch (`registration_provider.dart:40-45`).

---

## Cross-Presentation Relationships

| Presentation | Entry point (UI trigger) | State provider | Key output |
|---|---|---|---|
| `screens/` | First launch via `SplashScreen` (`splash_screen.dart:37-38`); **"Register Now"** button (`registration_screen.dart:207`) | `registrationProvider` (+ triggers `authProvider`) | `registered` app storage state + authenticated local token; `pushReplacement` to `HomeScreen` (`registration_screen.dart:33-36`) |

### Data flow
- Splash writes initial storage on first launch through `storage.initIfEmpty()` and routes unregistered users to `RegistrationScreen` (`splash_screen.dart:37-38`).
- `RegistrationScreen` reads `registrationProvider.status` to disable the button, show the spinner, and toggle the error banner; it reads the boolean return of `registerUser` to navigate and ignores `RegistrationStatus.success`.
- `registerUser` writes secure storage (`device_id`, `app_state = registered`, `auth_type = local`, `login_status = loggedIn`), which drives the next launch's Splash route (`registered` → `LoginScreen`) and `AuthNotifier.initialize()`'s local auto-login branch (`auth_provider.dart:41-44`).
- `registerUser` calls `authProvider.notifier.loginLocal()` (`registration_provider.dart:36`), which seeds `authProvider.user` and `token`; `HomeScreen`'s `homeProvider` watches `authProvider` (`home_provider.dart:12`) and copies `user` into `HomeState`, but will only auto-fetch orders when auth status is `authenticated` — since this path leaves it at `loading`, orders are not fetched until an auth refresh occurs.
- On success, `RegistrationScreen` uses `pushReplacement` (`registration_screen.dart:34-36`), so Splash is removed from the stack and there is no back route to registration; no provider reset chain runs after navigation.
