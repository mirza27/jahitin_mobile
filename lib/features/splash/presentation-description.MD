# Splash — Presentation Layer Documentation

This module implements the app bootstrap screen: on launch it initializes secure storage, resolves and applies the display language (persisting an OS-derived default on first launch), reads whether the user is already registered, then hands off to **Login** or **Registration**. The `splash/` layer is divided into **1 presentation group**, owning the entire launch-time flow:

1. `splash/` — App bootstrap: state/provider initialization, branded splash view, and the branch to Login vs Registration.

**Overall user flow (UI journey):**
```
App launch (main.dart `home:`)
   └── splash (branded splash view while storage/language/app-state init runs)
          ├── LoginScreen (stored appState = registered; auth auto-resume happens here)
          └── RegistrationScreen (stored appState = unregistered)

Settings (change language → confirm)
   └── splash (re-pushed with pushAndRemoveUntil, re-runs initialize)
```

---

## Start Here — Entry Map (for new developers)

Use this path to trace the feature from app launch to the first destination screen:

1. **Entry point (app root)** — `lib/main.dart:85`
   - `main()` binds Flutter (`main.dart:12`), loads `.env` via `dotenv.load` (`main.dart:13`), initializes date formatting (`main.dart:14`), then runs `ProviderScope(child: JahitinApp())` (`main.dart:15`).
   - `JahitinApp.build` watches `localeProvider` (`main.dart:23`) and sets `home: const SplashScreen()` (`main.dart:85`), so splash is the **root route**, not pushed by anyone.
2. **SplashScreen mount** — `lib/features/splash/screens/splash_screen.dart:19`
   - `initState` schedules `ref.read(splashProvider.notifier).initialize()` in a `Future.microtask` (`splash_screen.dart:21-23`).
   - `build` watches `splashProvider` (`splash_screen.dart:28`); while `status != success || appState == null` it renders `_buildSplashView()` (`splash_screen.dart:30-32`).
3. **Initialize** — `lib/features/splash/splash_provider.dart:15`
   - Sets `SplashStatus.initial` (`splash_provider.dart:16`), calls `storage.initIfEmpty()` (`:25`), sets `SplashStatus.loading` (`:27`), resolves language (`:30-45`), reads stored app state (`:47`), sets `SplashStatus.success` (`:58`).
4. **Branch to destination** — `splash_screen.dart:34-39`
   - `AppState.registered` → `const LoginScreen()` (`:36`); `AppState.unregistered` → `const RegistrationScreen()` (`:38`). The destination is **returned as the widget**, not pushed.
   - Auto-login/auto-resume then happens inside `LoginScreen`: `authProvider.initialize()` is scheduled when `AuthStatus.initial` (`login_screen.dart:56-60`), and an `authenticated` result returns `HomeScreen` (`login_screen.dart:62-64`).
5. **Secondary entry point (language reload)** — `lib/features/home/presentation/settings/screens/settings_screen.dart:146`
   - After `setLocale(newLocale)` (`settings_screen.dart:144`), it does `Navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const SplashScreen()), (route) => false)` (`:146-151`).

**Debugging shortcuts:**
- App stuck forever on the splash view → `splash_provider.dart:15-59` (no `try/catch`; any thrown storage/dotenv error leaves `status = loading`, which still renders the static splash).
- Wrong/ignored language on first launch → `splash_provider.dart:32-45` + `core/constants/storage_keys.dart:37-43` + `core/providers/locale_provider.dart:21-27`.
- Brief Login/Registration flash after confirming a language change → `splash_provider.dart:16` (state reset happens in the microtask, after the first rebuild) + `splash_screen.dart:21`.
- Registered user lands on Login instead of Home → `splash_screen.dart:35-36`, `login_screen.dart:56-64`, `auth_provider.dart:28-48`.
- "Update required" prompt never appears → version check is an unimplemented stub at `splash_provider.dart:49-50`; `SplashStatus.updateRequired` is never set.
- Branding text/logo wrong or missing → `splash_screen.dart:49-77` + `assets/translations/en.json:2-3` / `assets/translations/id.json:2-3`.

---

## 1. `splash/` — Presentation 1: App Bootstrap & Splash

### Purpose
Shows a **branded splash view** while it **initializes secure storage**, **resolves the active language** (OS-derived on first launch), and **reads the stored registration state**, then **renders `LoginScreen` or `RegistrationScreen`** based on that state.

### Files
- `splash/splash_state.dart` — `SplashStatus`, `AppState`, `SplashState`.
  - `SplashStatus` (`splash_state.dart:1`): `initial`, `loading`, `success`, **`updateRequired`**, **`error`** — the last two are never assigned anywhere.
  - `AppState` (`splash_state.dart:3`): `unregistered`, `registered`.
  - `SplashState` (`splash_state.dart:5`): fields `status` (default `initial`), `message` (`String?`), `appState` (`AppState?`).
  - `copyWith` (`splash_state.dart:16-26`) uses `??` for every field, so `message` and `appState` can never be set back to `null` once non-null.
- `splash/splash_provider.dart` — `SplashNotifier` (`Notifier<SplashState>`, `splash_provider.dart:9`) with `build` and `initialize`:
  - `build()` (`:10-13`) returns `const SplashState()` (status `initial`, `appState null`).
  - `initialize()` (`:15-59`):
    - `state = copyWith(status: initial)` (`:16`).
    - `appDebug = dotenv.env['APP_DEBUG'] == 'true'` (`:18`); the debug branch contains only a **commented-out** `storage.clearAllData()` (`:21-23`).
    - `await storage.initIfEmpty()` (`:25`) — first-launch seed; its `bool` result is ignored.
    - `state = copyWith(status: loading)` (`:27`).
    - Language resolution (`:30-45`): reads `storage.getLanguage()`; if null/empty, reads `ui.PlatformDispatcher.instance.locale.languageCode`, maps `id`/`in` → `StorageLanguage.id`, everything else → `StorageLanguage.en`, **persists it** via `storage.setLanguage` (`:39`); otherwise uses the stored value (`:42`). Then `ref.read(localeProvider.notifier).updateFromLanguageCode(activeLang)` (`:45`).
    - Reads `storage.getAppState()` (`:47`); version/update check is an **empty stub** with only a comment (`:49-50`).
    - Sets `appState: registered` (`:53`) or `unregistered` (`:55`) from the stored string.
    - Sets `status: success` (`:58`).
  - Exposed as `splashProvider` (`splash_provider.dart:62`) — a **global `NotifierProvider`** (no `autoDispose`).
- `splash/screens/splash_screen.dart` — `SplashScreen` (`ConsumerStatefulWidget`, `splash_screen.dart:10`).
  - `initState` (`:19`) schedules `initialize()` via `Future.microtask` (`:21-23`). No listeners, timers, or controllers.
  - `build` (`:27`) watches `splashProvider` (`:28`). Guard at `:30`: if `status != SplashStatus.success || appState == null` → `_buildSplashView()`.
  - Otherwise `switch (splash.appState!)` (`:34-39`): `registered` → `LoginScreen`, `unregistered` → `RegistrationScreen` (returned directly; no `Navigator` call).
  - `_buildSplashView` (`:42-82`): `Scaffold` with `AppColors.surface` (white) background (`:43-44`); centered `Column` with:
    - 80×80 rounded (`radius 20`) `AppColors.primary` square containing `Icons.content_cut_rounded` (white, size 44) (`:49-61`).
    - `context.tr('app_name')` at 32px bold, primary color, `letterSpacing 0.5` (`:63-71`).
    - `context.tr('app_tagline')` at 14px, `AppColors.textSecondary` (`:73-76`).
  - There is **no** progress indicator, animation, error state, or retry control; `initial` and `loading` render the identical static view.
- `splash/` has no widget subcomponents beyond the private `_buildSplashView` in the screen.

### UI perspective
> When you open the app, you see a centered brand mark — a rounded orange square with a scissors icon — the app name **"Jahitin"**, and the tagline (**"Tailor Order Management"** in English, **"Manajemen Order Penjahit"** in Indonesian). There are no buttons, no spinner, and no visible change while initialization runs.
>
> If this is a brand-new install, the screen also determines your language from the device and stores it; the rest of the app then appears in that language. If you have registered before, the screen is replaced by the **Login** screen (which may briefly show a spinner and then auto-resume into **Home** if your session is still valid). If you have never registered, it is replaced by the **Registration** screen.
>
> The splash cannot fail or recover on screen: a storage error leaves it showing indefinitely, and it never displays an update-required message.

### APIs Used
- **No direct HTTP API.** Splash performs no network calls; the version/update check is a stub (`splash_provider.dart:49-50`).
- All work is **device/platform integration** via `StorageService` (`core/services/storage_service.dart`):
  - `flutter_secure_storage` (`FlutterSecureStorage`, `storage_service.dart:11`):
    - `initIfEmpty()` (`:14-35`) — on first launch (no `app_state` key) generates a device id via `UniqueDeviceIdentifier.getUniqueIdentifier()` (errors swallowed, `:18-23`), then writes `app_state = 'unregistered'`, `login_status = 'false'`, and `device_id` (`:25-32`). Returns `true` on fresh init (ignored by splash).
    - `getAppState()` (`:37-39`) — reads `app_state` (`'registered'` / `'unregistered'`).
    - `getLanguage()` (`:48`) / `setLanguage()` (`:65-66`) — read/persist `language` (`en` / `id`).
  - `dart:ui` `PlatformDispatcher.instance.locale` (`splash_provider.dart:33`) — OS language for first-launch default.
  - `flutter_dotenv` (`splash_provider.dart:18`) — `APP_DEBUG` flag (its branch is empty; no `clearAllData` call).
  - Indirect: `localeProvider.updateFromLanguageCode` (`core/providers/locale_provider.dart:21-27`) updates the app-wide `Locale`; `JahitinApp` watches it and rebuilds `MaterialApp` (`main.dart:23,28`).
- Local-only state changes: `SplashState.status` / `appState`; nothing else is mutated.
- Unused stubs / dead code to be aware of: `SplashStatus.updateRequired` and `SplashStatus.error`, `SplashState.message`, the commented `storage.clearAllData()` (`splash_provider.dart:22`), the ignored `initIfEmpty()` return value, and the `login_status` key written at `storage_service.dart:29` but never read for routing.

### Provider Lifecycle
- **`splashProvider`** — global `NotifierProvider` (`splash_provider.dart:62`), **never disposed (no `autoDispose`)**.
  - Created the first time `splash_screen.dart:28` watches it (app launch); lives for the entire app lifetime because the splash is the root `home`.
  - `initialize()` is called once per `SplashScreen` mount (`splash_screen.dart:21-23`); the provider state is **never reset on exit** — the `SplashScreen` widget is replaced by Login/Registration inside the same route, so no disposal happens.
  - **Debugging note:** because the provider is global and retains `status: success` + `appState`, re-pushing `SplashScreen` from Settings (`settings_screen.dart:146-151`) renders the destination on the first frame, then the `Future.microtask` `initialize()` resets to `initial`/`loading`, producing a one-frame destination flash before the splash view returns.
  - **Not best practice:** `initialize()` has no `try/catch` and no concurrency guard. A thrown error from secure storage or `dotenv` leaves `status = loading` permanently with no error UI or retry; a second concurrent `initialize()` would interleave state writes. Wrap the body in `try/catch`, set `status: error` + `message`, and surface a retry on the splash view.
  - **Not best practice:** `copyWith` (`splash_state.dart:16-26`) uses `??` for `message`, so `message` can never be cleared; combined with the unused `error`/`updateRequired` statuses, there is dead state modeling.
- **`storageServiceProvider`** — plain `Provider<StorageService>` (`storage_service.dart:6`), **global, never disposed**. The instance is stateless apart from a `static const FlutterSecureStorage`; caching one per `ProviderScope` is fine and leaks nothing.
- **`localeProvider`** — global `NotifierProvider<LocaleNotifier, Locale>` (`locale_provider.dart:30`), **never disposed**. Correct for an app-wide locale; splash only calls `updateFromLanguageCode` (`:21-27`).
- **Resource disposal (good):** splash owns no `TextEditingController`, `FocusNode`, `Timer`, `StreamSubscription`, or `http.Client`, so there is nothing to leak; `initIfEmpty()` is idempotent (returns `false` when `app_state` already exists, `storage_service.dart:15-16`).
- **Not best practice:** the `APP_DEBUG` reset hook is dead (commented `clearAllData`, `splash_provider.dart:22`; same in `auth_provider.dart:22`), and `StorageService.getLoginStatus()` (`storage_service.dart:41-42`) is never consulted, so splash routes on registration state only and defers all session validity to `LoginScreen`/`AuthNotifier`.

---

## Cross-Presentation Relationships

| Presentation | Entry point (UI trigger) | State provider | Key output |
|---|---|---|---|
| `splash/` | App launch (`main.dart:85`); language-change reload (`settings_screen.dart:146`) | `splashProvider` (global `NotifierProvider`) | `AppState` → renders `LoginScreen` or `RegistrationScreen`; sets app-wide locale |

### Data flow
- `SplashScreen.initState` triggers `SplashNotifier.initialize()` (`splash_screen.dart:21-23`), which writes `status`/`appState` into `SplashState`; the screen `watch`es that provider and switches to the destination widget (`splash_screen.dart:28-39`) — no navigation call, no return value.
- First-launch language: `initialize()` reads no stored language → derives from OS locale → `storage.setLanguage(...)` (`splash_provider.dart:32-40`) → `localeProvider.updateFromLanguageCode` (`:45`) → `JahitinApp` rebuilds `MaterialApp` with the new `locale` (`main.dart:23,28`).
- Registration state flows one way: `storage.getAppState()` (`splash_provider.dart:47`) → `SplashState.appState` → branch to `LoginScreen`/`RegistrationScreen`. `StorageAppState.registered` is written earlier by registration (`registration_provider.dart:31`).
- Auto-login is **not** owned by splash: `LoginScreen` schedules `authProvider.initialize()` when `AuthStatus.initial` (`login_screen.dart:56-60`) and swaps to `HomeScreen` when authenticated (`login_screen.dart:62-64`).
- On a language change, Settings calls `setLocale` then `pushAndRemoveUntil(SplashScreen)` (`settings_screen.dart:144-151`); splash re-runs `initialize()`, re-resolves the (now persisted) language, and re-branches to the destination — clearing the entire back stack in the process.
- Success path terminates at Login/Registration; there is no in-splash success state and no navigation chain beyond the widget swap.
