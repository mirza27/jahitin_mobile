# Auth — Presentation Layer Documentation

This module implements the app's authentication gate: it resolves stored auth state, restores an online session or auto-logs-in a local device account, and renders the login screen until the user is authenticated (then swaps to `HomeScreen`). The `presentation/` layer is divided into **1 presentation group**:

1. `screens/` — Login screen gate (session restore, loading view, email/password form, stub API login)

**Overall user flow (UI journey):**
```
SplashScreen (app launch; stored app_state = registered)
   └── screens/ (LoginScreen: auto-restore session / local login → spinner)
          └── Login form (enter email + password, tap "Login")
                 └── stub loginAccount fails → error SnackBar "Login is not connected to API yet"
          └── authenticated → HomeScreen (rendered in place, no route push)
```

---

## Start Here — Entry Map (for new developers)

Use this path to trace the feature from the first tap to authentication (or the stub login failure):

1. **Entry point (app launch)** — `lib/main.dart:85`, `lib/features/splash/screens/splash_screen.dart:34-39`
   - `main.dart` sets `home: const SplashScreen()` (line 85). Splash initializes from secure storage (`splash_provider.dart:15`) and then `switch (splash.appState!)` returns `const LoginScreen()` when `AppState.registered` (`splash_screen.dart:35-36`) or `RegistrationScreen` when unregistered (lines 37-38).
2. **LoginScreen** — `lib/features/auth/screens/login_screen.dart:9` (build at line 53)
   - When `auth.status == AuthStatus.initial` (line 56), `build` schedules `ref.read(authProvider.notifier).initialize()` in a `Future.microtask` (lines 57-60).
   - `AuthNotifier.initialize` (`auth_provider.dart:15`) sets `initial → loading` (lines 16, 25), reads `StorageAuthType` from storage (line 28), then:
     - **online** (lines 31-38): calls `checkSession()` (line 50) → `ApiService.userSession` (`auth_provider.dart:58`); valid token ⇒ `authenticated` (line 35).
     - **local** (lines 41-45): calls `loginLocal()` (line 82) → `ApiService.loginLocal` (line 86), saves token (line 89), then `getUserData()` → `ApiService.userSession` (line 76); then `authenticated` (line 43).
     - otherwise `unauthenticated` (line 47).
   - While `AuthStatus.loading`, `build` returns `_buildLoadingView()` (`login_screen.dart:66-67`, method at line 92).
   - When `AuthStatus.authenticated`, `build` returns `const HomeScreen()` directly (`login_screen.dart:62-63`) — no `Navigator` call.
3. **Login form** — `lib/features/auth/screens/login_screen.dart:138`
   - Email validator checks non-empty and regex `[\w-.]+@...` (lines 151-160); password validator checks non-empty (lines 170-171); visibility toggle at lines 191-192.
   - The **"Login"** button (`_buildLoginButton`, line 290) calls `_onLogin` (line 30). `_onLogin` validates the form (line 31) and calls `authProvider.notifier.loginAccount(...)` (lines 34-38; provider at `auth_provider.dart:97`).
4. **Stub login result** — `lib/features/auth/auth_provider.dart:105-111`
   - `loginAccount` is not wired to `ApiService.loginAccount`: it waits `800ms` (line 105), sets status `unauthenticated` with message `'Login belum terhubung ke API'` (lines 107-109), and returns `false`.
   - Back in `_onLogin`, `!success` shows a SnackBar with `context.tr('login_api_unlinked')` (lines 43-49).

**Debugging shortcuts:**
- Stuck on spinner forever → `auth_provider.dart:15-67` (uncaught `ApiService.userSession` exception in `checkSession`) + `login_screen.dart:66-67`.
- Auto-login not running / goes straight to unauthenticated → `auth_provider.dart:28-47` (`StorageAuthType` value) + `splash_provider.dart:15`.
- "Login" always fails → `auth_provider.dart:97-119` (stub) + `login_screen.dart:30-49`.
- Email/password validation text / regex → `login_screen.dart:151-171` + `assets/translations/{en,id}.json`.
- Session/user mapping issues → `auth_provider.dart:50-80` + `lib/core/models/user.dart:18-27` + `lib/core/services/api_service.dart:99-118`.
- Loading-button spinner never appears → `login_screen.dart:62-67` (loading returns a different scaffold before the form) + `login_screen.dart:290-311`.

---

## 1. `screens/` — Presentation 1: Login Screen

### Purpose
Gates the app behind authentication: on open it **restores the stored session or local device login**, and otherwise presents an **email + password form** whose submit currently hits a **stubbed `loginAccount`** (no network). Successful authentication swaps to **`HomeScreen`**.

### Files
- `auth_state.dart` — `AuthState` + `AuthStatus` (`initial`, `loading`, `unauthenticated`, `authenticated`, `error`) and `AuthType` (`local`, `online`).
  - Fields: `status` (default `initial`), `message` (`String?`), `user` (`User?`).
  - `copyWith` (lines 12-24) accepts `token` and `authType` parameters but **ignores them** (not stored anywhere); `AuthType` is unused. Every field uses `??`, so `message`/`user` can never be cleared back to `null`.
  - `error` status is produced only by `loginAccount`'s `catch` block, which is effectively unreachable in the current stub.
- `auth_provider.dart` — `AuthNotifier extends Notifier<AuthState>` with actions:
  - `build()` (line 11) — returns `const AuthState()` (`initial`).
  - `initialize()` (line 15) — orchestrates startup auth: reads `StorageAuthType` (line 28); online → `checkSession()` (line 32) → `authenticated` (line 35) if it returns true; local → `loginLocal()` (line 42) → `authenticated` (line 43); else `unauthenticated` (line 47). `APP_DEBUG` check (line 18) has `clearAllData()` commented out (lines 21-23).
  - `checkSession()` (line 50) — reads storage token; if non-empty calls `ApiService.userSession` (line 58), stores `User.fromJson(result['data'])` or `null` (lines 60-62), and **returns `true` regardless of the API response** (line 64). Returns `false` only when there is no token.
  - `getUserData()` (line 70) — sets `loading`, reads token, calls `ApiService.userSession(token: storageToken!)` (line 76; forced unwrap), stores `user` (lines 77-79). Does **not** change `status` afterward.
  - `loginLocal()` (line 82) — reads stored `deviceId` (line 84), calls `ApiService.loginLocal(deviceId: deviceId!)` (line 86; forced unwrap), writes `result['data']['token']` to secure storage (line 89), then awaits `getUserData()` (line 92). Does **not** set `authenticated`.
  - `loginAccount({email, password})` (line 97) — **stub**: sets `loading`, delays `800ms` (line 105), sets `unauthenticated` + `'Login belum terhubung ke API'` (lines 107-109), returns `false`. The API parameters are validated but never sent anywhere.
  - Exposed as `authProvider` (line 122) — `NotifierProvider<AuthNotifier, AuthState>`.
- `screens/login_screen.dart` — `LoginScreen` (`ConsumerStatefulWidget`, line 9).
  - Controllers: `_formKey` (line 17), `_emailController` (line 18), `_passwordController` (line 19), disposed in `dispose()` (lines 24-27); local `_obscurePassword` toggle (line 21).
  - On init: no `initState`; instead `build` schedules `authProvider.notifier.initialize()` whenever `status == initial` via `Future.microtask` (lines 56-60).
  - Watches `authProvider` (line 54): `initial` keeps the form rendered while scheduling init; `loading` → full-screen spinner (`_buildLoadingView`, lines 66-67, 92-97); `authenticated` → `const HomeScreen()` (lines 62-63); form is rendered for `unauthenticated`/`error`.
  - Header (`_buildHeader`, line 99): scissors icon badge, **"Login"** (`login`) title, **"Welcome back to Jahitin."** (`login_subtitle`).
  - Form (`_buildForm`, line 138): **"Email"** label + field (`email`, hint `email_hint` `name@example.com` / `contoh@email.com`, persistence: `emailAddress`) with required + regex validation (lines 151-160, `email_required` / `invalid_email`); **"Password"** label + obscured field (`password` / `Password` / `Kata Sandi`, hint `••••••••`, required `password_required` at line 170) with visibility toggle (lines 191-192).
  - Bottom action: full-width **"Login"** button (`_buildLoginButton`, line 290) calls `_onLogin`; disabled when status is `loading` (lines 295-297); shows an inline spinner when loading (lines 307-311) — unreachable because the `loading` branch already returns `_buildLoadingView()`.
  - `_onLogin` (line 30): validates form → calls `loginAccount` with trimmed email and raw password → if `!mounted` returns (line 40) → on failure shows error-colored SnackBar with `login_api_unlinked` (lines 43-49), ignoring the provider's `message`.
  - No navigation is triggered from the UI to registration; it is reachable only from Splash when `app_state == unregistered`.

### UI perspective
> On a launching registered installation, you see a full-screen primary-colored spinner while the app checks your saved session. If you have a local device account, it silently logs you in and the spinner gives way directly to the Home screen; there is no login screen shown for that path.
>
> If no valid session is found, you land on the login page: a scissors logo, the bold heading **"Login"**, and the subtitle **"Welcome back to Jahitin."** (Indonesian: **"Masuk"** / **"Selamat datang kembali di Jahitin."**). You type an email address and password. Both fields validate on submit: empty email shows **"Email cannot be empty"**, a malformed email shows **"Invalid email address"**, and empty password shows **"Password cannot be empty"** (Indonesian equivalents from the translation files). A masked password hint `••••••••` sits inside the password field, with an eye icon to reveal or hide it.
>
> Tapping **"Login"** validates the form and calls the currently stubbed login, which always fails after a short delay. A red snackbar appears reading **"Login is not connected to API yet"** (Indonesian: **"Login belum terhubung ke API"**); no loading indicator appears on the button itself because the loading state switches the whole page to a spinner first. There is no error banner or retry other than tapping **"Login"** again, and no link to registration on this screen.

### APIs Used
All HTTP calls go through the static methods in `lib/core/services/api_service.dart`: base URL from `API_URL` in `.env` via `flutter_dotenv` (throws `ApiException` if missing, `api_service.dart:20`), `Content-Type: application/json` for POST or `Authorization: Bearer <token>` for GET, 15-second timeout, and non-2xx responses throw `ApiException` with `body['message']`/`body['error']` or a fallback string. Each call uses the top-level `http` convenience functions (no persistent client to close). Response bodies are always `jsonDecode`d before the status check, so a non-JSON body raises `FormatException`. The provider layers here do **not** catch HTTP exceptions.

| API / Integration | Endpoint & method | Usage |
|---|---|---|
| `ApiService.userSession` | `GET /auth/session` (`api_service.dart:99`) | Called by `checkSession` (`auth_provider.dart:58`) and `getUserData` (`auth_provider.dart:76`) with `Authorization: Bearer <stored token>`. Consumes `result['data']` → `User.fromJson` (`userId`, `name`, `username`, `email`, `phone`, `userType`). Non-2xx throws `ApiException`; **not caught** by `checkSession`/`initialize`, leaving state stuck at `loading`. |
| `ApiService.loginLocal` | `POST /auth/login/local` (`api_service.dart:50`), body `{"device_id": "<id>"}` | Called by `loginLocal` (`auth_provider.dart:86`) with the stored device ID; reads `result['data']['token']` and persists it via `storage.setToken` (`auth_provider.dart:89`). Throws `ApiException` on failure; not caught. |
| `ApiService.loginAccount` | `POST /auth/login/account` (`api_service.dart:74`), body `{"email", "password"}` | **Dead/unused stub.** Exists in `ApiService` but is never called; `AuthNotifier.loginAccount` just delays and returns `false`. |
| Device/local storage (`StorageService`, `FlutterSecureStorage`) | Keys from `lib/core/constants/storage_keys.dart` | Reads `auth_type` (`auth_provider.dart:28`), `token` (`auth_provider.dart:54`, `74`), `device_id` (`auth_provider.dart:84`); writes `token` (`auth_provider.dart:89`). All local, no permission prompt. |

Note: the `APP_DEBUG` env flag is read (`auth_provider.dart:18`) but its only action (`storage.clearAllData()`) is commented out (line 22).

### Provider Lifecycle
- **`authProvider`** — `NotifierProvider<AuthNotifier, AuthState>`, **global — never disposed** (no `autoDispose`).
  - Created lazily on the first `ref.watch` in `LoginScreen.build` (`login_screen.dart:54`); `build()` returns `initial`.
  - Initialized once the screen's `Future.microtask` fires `initialize()` (`login_screen.dart:57-60`). It is **never reset**: there is no logout call anywhere in the codebase, and the same instance is read by `HomeNotifier` (`home_provider.dart:12,30`) and `OrderSearchNotifier` (`order_search_provider.dart:42`).
  - **Debugging note:** `initialize()` is triggered from `build()` whenever status is `initial`. Because `build()` runs again while the microtask is pending, multiple `initialize()` calls can be queued; each restarts at `loading` (`auth_provider.dart:16,25`).
  - **Debugging note:** `checkSession()` returns `true` as soon as a non-empty stored token exists, even if `userSession` returns `data: null`, so the UI treats you as authenticated with `user == null`. Conversely, `userSession` throwing leaves `status == loading` forever (no catch in `initialize`), and the screen stays on the spinner.
  - **Debugging note:** after `RegistrationScreen` calls `authProvider.notifier.loginLocal()` (`registration_provider.dart:36`), `loginLocal` + `getUserData` end with `status == loading` and `user` populated — `authenticated` is only set by `initialize()` (`auth_provider.dart:43`). `HomeNotifier` checks `AuthStatus.authenticated` before fetching orders (`home_provider.dart:22`), so a registration-landed Home screen does not auto-fetch orders and `fetchOrders` reports `'Pengguna belum terautentikasi'`.
  - **Not best practice:** performing the initialization side effect inside `build()` via microtask instead of an explicit lifecycle call; no `try/catch` in `initialize`/`checkSession`/`getUserData`/`loginLocal`, so network failures strand the provider in `loading`; forced null unwraps `storageToken!` (`auth_provider.dart:76`) and `deviceId!` (`auth_provider.dart:86`) crash when values are missing; a global, never-disposed auth provider that is never reset on logout/session change; dead `loginAccount` API client method and dead `token`/`authType` parameters in `AuthState.copyWith`; `AuthType` enum unused.
  - **Debugging note:** `login_screen.dart:295` uses `ref.read(authProvider)` inside the button builder while `ref.watch` is used at line 307; the disabled-state and inline spinner are unreachable in practice because the loading branch returns earlier at line 66.
  - **Good disposals:** `_emailController` and `_passwordController` are disposed in `_LoginScreenState.dispose()` (`login_screen.dart:24-27`); the `mounted` check before the SnackBar (`login_screen.dart:40`) prevents use-after-dispose.

---

## Cross-Presentation Relationships

| Presentation | Entry point (UI trigger) | State provider | Key output |
|---|---|---|---|
| `screens/` | **"Login"** button (`login_screen.dart:290`) or automatic on open via `initialize()` (`login_screen.dart:56-60`) | `authProvider` | `AuthStatus.authenticated` + `User?`; swaps the widget tree to `HomeScreen` (`login_screen.dart:62-63`) |

### Data flow
- `AuthNotifier.initialize()` writes `status` and `user` into `authProvider`; `LoginScreen.build` reacts by returning either the loading scaffold, `HomeScreen`, or the form.
- `HomeNotifier.build` watches `authProvider` (`home_provider.dart:12`) and copies `authState.user` into `HomeState`; it only schedules `fetchOrders()` when `authState.status == AuthStatus.authenticated` (`home_provider.dart:22-24`). `HomeNotifier.fetchOrders` re-checks that status (`home_provider.dart:30-35`). `OrderSearchNotifier.fetchOrders` does the same check (`order_search_provider.dart:42-48`).
- Registration seeds authentication by calling `authProvider.notifier.loginLocal()` directly (`registration_provider.dart:36`), which reads `device_id` and `token` from `StorageService` and ends with the provider in `loading` (not `authenticated`) — see the debugging note above.
- After a successful `initialize()` in the local branch, `LoginScreen` renders `HomeScreen` in place; no route change occurs, so the splash route is simply replaced visually.
- The login form's `_onLogin` does not mutate navigation state; failure produces a SnackBar and leaves the user on the form.
- Storage coupling: `authProvider` reads `auth_type` and `token`, while `registrationProvider` writes `app_state = registered`, `auth_type = local`, `device_id`, and `login_status` before invoking `loginLocal()`.
