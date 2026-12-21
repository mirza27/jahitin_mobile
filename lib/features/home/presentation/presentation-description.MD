# Home — Presentation Layer Documentation

This module implements the app's home experience: the order dashboard with active/completed/all tabs, the search overlay, the configuration sidebar, and the language settings screen. The `presentation/` layer is divided into **4 presentation groups**, each owning a distinct part of the flow:

1. `home/` — Main dashboard: greeting header, order tabs, order list, pull-to-refresh, "New Order" button
2. `order_search/` — Full-screen order search with debounced query against the API
3. `config_sidebar/` — Sliding menu overlay embedded in Home (account header, Settings entry)
4. `settings/` — Settings screen with language selection and restart-via-Splash flow

**Overall user flow (UI journey):**
```
Login / Registration (auto or after auth → authenticated)
   └── home (dashboard: greeting, tabs Active/Completed/All, order cards, pull-to-refresh)
          ├── "New Order" → create_order (Step 1 of 2)
          ├── order card tap → detail_order (read-only order detail)
          ├── search icon → order_search (debounced query, status filter API param)
          │        └── order card tap → detail_order
          └── menu icon → config_sidebar (account info + Settings)
                 └── "Settings" → settings (language selection)
                        └── confirm → SplashScreen (full navigation reset; re-enters Login → home)
```

---

## Start Here — Entry Map (for new developers)

Use this path to trace the feature from the first authentication to order list loading:

1. **Entry point (Login / Registration)** — `lib/features/auth/screens/login_screen.dart:63` and `lib/features/registration/screens/registration_screen.dart:34`
   - On `AuthStatus.authenticated`, `LoginScreen.build` returns `const HomeScreen()` directly (line 63, no Navigator route).
   - `RegistrationScreen._onRegister` uses `Navigator.pushReplacement(HomeScreen)` at lines 34-36.
   - `HomeNotifier.build` watches `authProvider` (`home_provider.dart:12`) and, when authenticated, schedules `Future.microtask(() => fetchOrders())` (`home_provider.dart:23`).
2. **Home screen** — `lib/features/home/presentation/home/screens/home_screens.dart:15` (build at line 19)
   - `ref.watch(homeProvider)` at line 20; `RefreshIndicator.onRefresh` calls `refreshOrders()` at lines 42-46.
   - The header menu button toggles `configSidebarProvider` at lines 103-105; the search button pushes `OrderSearchScreen` at lines 149-156.
   - The pinned **"New Order"** button pushes `CreateOrderScreen` at lines 173-178.
   - An order card's `InkWell.onTap` pushes `DetailOrderScreen(orderId: order.orderId)` at lines 264-270.
3. **Configuration sidebar** — `lib/features/home/presentation/config_sidebar/widgets/config_sidebar.dart:9`
   - Embedded in `HomeScreen`'s `Stack` (`home_screens.dart:85`), always mounted, toggled via `configSidebarProvider`.
   - The **"Settings"** menu item closes the sidebar and pushes `SettingsScreen` at lines 76-90 (`Navigator.push` at line 83).
4. **Settings screen** — `lib/features/home/presentation/settings/screens/settings_screen.dart:8`
   - Language tiles open the confirm dialog at line 105 (`showDialog` at line 110).
   - Confirm button calls `localeProvider.notifier.setLocale(newLocale)` at line 144 and `Navigator.pushAndRemoveUntil(SplashScreen, ...)` at lines 146-150.
5. **Order search screen** — `lib/features/home/presentation/order_search/screens/order_search_screen.dart:12`
   - `initState` creates `_searchController` (line 24); `dispose` cancels debounce timer + disposes controller (lines 30-33).
   - Typing triggers the 350ms debounce at lines 36-42 → `fetchOrders(query)`.
   - Order card tap pushes `DetailOrderScreen` at lines 311-316.

**Debugging shortcuts:**
- Order list not loading / wrong counts / stale after auth change → `home_provider.dart` (`build` lines 11-26, `fetchOrders` lines 29-68) + `order_display.dart`.
- Home tabs empty/wrong grouping, deadline or item bullet formatting → `home_state.dart:26-58` + `home_screens.dart:259-441`.
- "New Order" / search / order card navigation issues → `home_screens.dart:149-178, 264-270`.
- Search results stale, debounce/race issues, filter ignored → `order_search_provider.dart:13-101` + `order_search_screen.dart:36-49, 144-147`.
- Sidebar won't open/close or shows wrong user → `config_sidebar_provider.dart` + `config_sidebar.dart:14-16, 108-207`.
- Language change not applied / app not resetting → `settings_screen.dart:105-161` + `locale_provider.dart` + `splash_provider.dart:29-45`.
- API payload / header / timeout errors → `lib/core/data/order_api.dart:58-105`.

---

## 1. `home/` — Presentation 1: Home Dashboard

### Purpose
The main landing screen after authentication. Shows the user's **order list** grouped into **Active / Completed / All** tabs, with **pull-to-refresh**, an entry to **create a new order**, entry to **order search** and **order detail**, and a **menu** for settings.

### Files
- `home/home_state.dart` — Immutable state (`HomeState`) + `HomeStatus` enum (`initial`, `loading`, `loaded`, `error`, line 4) + `HomeTab` enum (`active`, `completed`, `all`, line 6).
  - Fields: `status`, `user`, `message`, `activeOrderCount`, `selectedTab`, `orderList`.
  - `activeOrders` getter (line 26): orders with status `pending` or `inProgress`.
  - `completedOrders` getter (line 35): orders with status `completed` or `pickedUp`.
  - `displayedOrders` getter (line 44): switches on `selectedTab` to return active / completed / all list — drives which cards render and the empty-state message.
  - `activeOrderCount` is stored but **not read by any UI**; the screen uses `activeOrders.length` instead. `copyWith` (line 56) uses `??`, so `message` cannot be cleared once set.
- `home/home_provider.dart` — `HomeNotifier` (Riverpod `Notifier`) with actions:
  - `build()` (line 11): `ref.watch(authProvider)` (line 12); seeds `user` from auth and `selectedTab = HomeTab.active`; when `AuthStatus.authenticated`, schedules `fetchOrders()` via `Future.microtask` (line 23).
  - `fetchOrders()` (line 29): if not authenticated → `HomeStatus.error` with hardcoded Indonesian message `'Pengguna belum terautentikasi'` (line 34). Otherwise sets `loading`, reads token from `StorageService` (line 44), calls `OrderApi.getUserOrders(token)` (lines 46-47), maps JSON via `OrderDisplay.fromJson`, sets `loaded`, `user`, `orderList`, and `activeOrderCount`; on exception sets `error` with `e.toString()`.
  - `refreshOrders()` (line 70): awaits `fetchOrders()`.
  - `setTab(tab)` (line 74): switches the active tab.
  - `updateActiveOrderCount(count)` (line 78): **unused anywhere in the codebase** (dead/stub action).
  - Exposed as `homeProvider` (line 83).
- `home/screens/home_screens.dart` — `HomeScreen` (`ConsumerWidget`).
  - Watches `homeProvider` (line 20); computes `displayedOrders`.
  - Renders a `Stack` of a `Scaffold` + `const ConfigSidebar()` (line 85, sidebar from Presentation 3).
  - `bottomNavigationBar` (lines 22-30): pinned "New Order" button card.
  - Header (`_buildHeader`, line 90): menu `IconButton` (toggles sidebar, lines 103-105), localized greeting `greeting_user` with `user.name` or `default_user_name`, subtitle `active_order_summary` with `activeOrders.length` (line 137), search `IconButton` (lines 149-156).
  - Body: `RefreshIndicator` (lines 42-46) → `SingleChildScrollView` (`AlwaysScrollableScrollPhysics`) containing tab chips and:
    - loading spinner only when `status == loading && orderList.isEmpty` (lines 61-63);
    - error state only when `status == error && orderList.isEmpty` (lines 64-66), with retry button calling `fetchOrders()` (line 472);
    - empty state when `displayedOrders` is empty (lines 67-68), message depends on selected tab;
    - otherwise the list of `_buildOrderCard` widgets (lines 70-77).
  - Tabs (`_buildTabs`, line 199): `tab_active` / `tab_completed` / `tab_all` chips with counts; taps call `setTab` (lines 212, 222, 228).
  - Order card (`_buildOrderCard`, line 259): customer name, status chip, `job_count` (item count), optional deadline chip, optional `• <item>` bullet list (item description = `clothesFor - customServiceName` with fallbacks, else order `name`, else `default_job_item`). Card tap pushes `DetailOrderScreen(orderId: order.orderId)` (lines 264-270).
  - Status chip (`_buildStatusChip`, line 370): `pending` → `status_not_started`, `inProgress` → `status_processed`, `completed` → `status_done`, `pickedUp` → `status_picked_up` (uses done colors).
  - Deadline (`_formatDeadline`, line 360): `DateFormat('EEE, d MMM', locale)` with catch fallback `DateFormat('d MMM yyyy')`; date chip highlights only when `inProgress` (line 411).
- `../model/order_display.dart` (outside `presentation/`, shared by home + search) — `OrderStatus` enum (`pending`, `inProgress`, `completed`, `pickedUp`), `OrderDisplay`, `OrderItemDisplay`.
  - `OrderDisplay.fromJson`: reads `OrderID`/`order_id`/`id`, `CustomerName`/`customer_name` (fallback `-`), `Name`/`name`, `Status`/`status`, `Deadline`/`deadline` (`DateTime.tryParse`), `ItemCount`/`item_count`, and item list from `Items`/`items`.
  - `_parseOrderStatus` normalizes by trimming, lowercasing, removing `_`: `inprogress` → `inProgress`; `completed`/`selesai` → `completed`; `pickedup`/`diambil` → `pickedUp`; anything else → `pending`.
  - `OrderItemDisplay.fromJson`: `ClothesFor`/`clothes_for`, `CustomServiceName`/`custom_service_name`.

### UI perspective
> On login/registration the user lands on the home dashboard. The top bar shows a menu icon on the left, a personalized greeting (**"Hello, {name} 👋"**) with a summary line (**"You have N active orders"**), and a search icon on the right.  
> Below are three pill tabs — **"Active (n)"**, **"Completed (n)"**, **"All (n)"** — and a scrollable list of order cards. Each card shows the customer name, a colored status chip (**"Not Started"**, **"In Progress"**, **"Completed"**, **"Picked Up"**), the item count, a deadline chip (highlighted for in-progress orders), and bullet lines for garments/services.  
> Pulling down refreshes the list. Tapping a card opens that order's detail screen. A pinned **"New Order"** button sits at the bottom to start order creation. While loading with no cached list a spinner shows; on failure an error icon, the message, and a **"Retry"** button show; an empty list shows a tab-specific empty message.

### APIs Used
All HTTP calls go through `OrderApi` (`lib/core/data/order_api.dart`, exposed via the core `orderApiProvider` at line 182). Base URL comes from `dotenv.env['API_URL']` (throws `ApiException` if missing), headers are `Content-Type: application/json` plus `Authorization: Bearer <token>` when a token is present, requests timeout after **15 seconds**, and non-2xx responses throw `ApiException(message, statusCode)` using the response's `message`/`error` fields.

| API / Integration | Endpoint & method | Usage |
|---|---|---|
| `OrderApi.getUserOrders` | `GET /order/list` | Called in `fetchOrders` with `token` from `StorageService.getToken()`. No `status`/`search` passed here; default query `page=1&limit=100`. Response `data` list mapped to `OrderDisplay`. Errors surface as `HomeStatus.error` with `e.toString()` (the `ApiException` message). |

- No device integrations in this group. Order/tab state is in-memory only.
- Note: the core `orderApiProvider` and the local `orderApiProvider` defined in `order_search_provider.dart:9` are **two separate providers** with the same name (see Presentation 2).

### Provider Lifecycle
- **`homeProvider`** — `NotifierProvider<HomeNotifier, HomeState>`, **global — never disposed** (no `autoDispose`).
  - Created the first time `HomeScreen` (or `ConfigSidebar`) watches it. On create, `build()` seeds state from `authProvider` and triggers `fetchOrders()` via `Future.microtask` if authenticated.
  - **Debugging note:** because `build()` uses `ref.watch(authProvider)`, **any** auth state emission (e.g. `AuthNotifier` going `loading`/`authenticated`/updating `user`) rebuilds `HomeState`, resetting `selectedTab` to `active` and `orderList` to empty, then re-fetching. This causes the tab to jump back to Active and the list to flicker/reload whenever auth changes.
  - **Not best practice:** global provider with no disposal/reset; watching the entire auth state in `build` discards local tab/list state; scheduling async work in `build` without cancellation. Prefer watching only `authState.user`/status selectively, preserve/fetch outside `build`, and reset when the user leaves Home.
- **Core `orderApiProvider`** — `Provider<OrderApi>`, **global — never disposed**.
  - Holds an `http.Client()` created in `OrderApi` constructor that is **never closed** via `ref.onDispose` — **Not best practice:** close the client on dispose.
- **No local controllers/timers** — `HomeScreen` is a stateless `ConsumerWidget`; nothing to leak here (good).

---

## 2. `order_search/` — Presentation 2: Order Search Screen

### Purpose
A standalone search screen pushed from the Home header. Performs a **debounced server-side search** (`search` query param) and shows results as order cards that open the detail screen. State also models a **status filter** (`all`/`active`/`completed`), but no UI control currently exposes it.

### Files
- `order_search/order_search_state.dart` — `OrderSearchStatus` enum (`initial`, `loading`, `loaded`, `error`, line 3), `OrderStatusFilter` enum (`all`, `active`, `completed`, line 7), `OrderStatusFilterX` extension (line 9): `apiValue` returns `null` / `'active'` / `'completed'` (lines 13-20); `label` returns hardcoded Indonesian `'Semua'` / `'Aktif'` / `'Selesai'` (lines 23-30, unused in UI).
  - `OrderSearchState` (line 35): `status`, `searchQuery`, `statusFilter`, `message`, `orderList`.
  - `copyWith` (line 47) uses `??`, so passing `message: null` cannot clear a previous message.
- `order_search/order_search_provider.dart` — `OrderSearchNotifier` with actions:
  - Defines its **own** `orderApiProvider = Provider<OrderApi>((ref) => OrderApi())` at line 9 — shadows the imported core provider of the same name and creates a separate `OrderApi` instance.
  - `build()` (line 14): initial state, query `''`, filter `all`, empty list.
  - `fetchOrders(query, {statusFilter})` (line 24): trims query; if empty resets to `initial` with empty list (line 30) (message isn't actually cleared due to `copyWith`). Checks `authProvider` (line 42) → error `'Pengguna belum terautentikasi'`; sets `loading` with trimmed query + target filter; reads token (line 59); calls `OrderApi.getUserOrders(token: token, search: trimmed, status: targetFilter.apiValue)` (lines 62-66); maps results to `OrderDisplay`; sets `loaded`; on exception sets error `'Gagal mencari pesanan: ${e.toString()}'` (hardcoded Indonesian).
  - `setStatusFilter(filter)` (line 85): no-op if same; updates filter and, if a query is active, immediately re-fetches. **Not wired to any widget** — dead in the UI.
  - `clearSearch()` (line 93): resets to initial state with `all` filter and empty list.
  - Exposed as `orderSearchProvider` (line 103).
- `order_search/screens/order_search_screen.dart` — `OrderSearchScreen` (`ConsumerStatefulWidget`, line 12).
  - `initState` (line 24): creates `_searchController = TextEditingController()`.
  - `dispose` (line 30): cancels `_debounceTimer` and disposes `_searchController` (good).
  - `_onSearchChanged` (line 36): resets a **350ms** timer; on fire, if `mounted`, calls `fetchOrders(query)` (lines 38-41).
  - `_clearSearch` (line 45): clears controller, calls `clearSearch()`, `setState`.
  - `build` (line 53): watches `orderSearchProvider`; `Scaffold` with search header + body switch on status (`_buildBody`, line 156).
  - Header (`_buildSearchHeader`, line 71): back button pops (line 84); autofocused `TextField` with hint `search_hint`, `onChanged` calls `setState` + `_onSearchChanged` (lines 145-147); suffix shows clear (X) icon only when controller text is non-empty, otherwise a search icon.
  - Body states: initial (search icon + `search_initial_title`/`search_initial_desc`, line 172), loading spinner (line 208), error (icon + message or `search_error` + retry calling `fetchOrders(_searchController.text)`, lines 214-251), empty loaded (icon + `search_empty_title` + query-aware `search_empty_query_desc` / `search_empty_desc`, line 253), or `ListView` of order cards (`_buildOrderList`, line 291).
  - Order card (`_buildOrderCard`, line 306): same content/formatting as Home (customer name, status chip, `job_count`, deadline chip, item bullets) and pushes `DetailOrderScreen(orderId: order.orderId)` at lines 311-316.

### UI perspective
> Tapping the search icon on Home opens a search screen with a focused text field at the top and an empty-state prompt (**"Search Orders — Type a customer name or garment type to start searching."**).  
> As the user types, a short debounce occurs, then a spinner appears; results render as order cards matching the Home list's card layout. Tapping a card opens that order's detail.  
> A clear (**X**) appears when text is entered; tapping it empties the field and returns to the initial prompt. When no orders match, a **"Not Found"** state is shown with the query echoed in the message. On error, a retry button re-runs the current query. The back arrow returns to Home.

### APIs Used
Same `OrderApi` conventions as Home (`API_URL` base URL, JSON headers, Bearer token from `StorageService`, 15s timeout, `ApiException` on non-2xx). This group calls `getUserOrders` through its **local duplicate** `orderApiProvider` (`order_search_provider.dart:9`).

| API / Integration | Endpoint & method | Usage |
|---|---|---|
| `OrderApi.getUserOrders` | `GET /order/list` | Called with `token`, `search` (trimmed query, only when non-empty), `status` (`apiValue` of filter — `null` for `all`, but filter is always `all` in UI), plus defaults `page=1&limit=100`. Response `data` list mapped to `OrderDisplay`. Errors become `'Gagal mencari pesanan: ...'`. |

- No device integrations; all state is in-memory.

### Provider Lifecycle
- **`orderSearchProvider`** — `NotifierProvider<OrderSearchNotifier, OrderSearchState>`, **global — never disposed** (no `autoDispose`).
  - Created first when `OrderSearchScreen` watches it. Not reset when the screen is popped via the back arrow.
  - **Debugging note:** reopening search after a previous search shows the **old results/query state** while the text field is empty (controller text is new; provider retains `orderList`, `status`, `searchQuery`). Only the X button calls `clearSearch()`.
  - **Debugging note (race):** `fetchOrders` has no cancellation/sequence guard; a slower earlier response can overwrite a newer one, and the async completion updates the global provider after the screen is popped. Only the debounce timer callback checks `mounted`.
  - **Not best practice:** make the provider `autoDispose` (or reset in `dispose`) and guard out-of-order responses; reset state when leaving the screen.
- **Local `orderApiProvider`** (`order_search_provider.dart:9`) — duplicate `Provider<OrderApi>`, **global — never disposed**, holds an `http.Client()` never closed. **Not best practice:** remove the duplicate and close the client on dispose.
- **Good disposals:** `_debounceTimer` cancelled and `_searchController` disposed in `_OrderSearchScreenState.dispose()` (lines 30-33).

---

## 3. `config_sidebar/` — Presentation 3: Configuration Sidebar

### Purpose
A slide-in menu overlay embedded in the Home `Stack`. Shows the current **user profile** (name/email from auth) and provides the **Settings** navigation entry. Visibility is controlled solely by `configSidebarProvider`.

### Files
- `config_sidebar/config_sidebar_state.dart` — `ConfigSidebarState` with `isOpen` (default `false`) and `copyWith`.
- `config_sidebar/config_sidebar_provider.dart` — `ConfigSidebarNotifier`:
  - `toggle()` (line 10) flips `isOpen`.
  - `setOpen(isOpen)` (line 14).
  - Exposed as `configSidebarProvider` (line 19).
- `config_sidebar/widgets/config_sidebar.dart` — `ConfigSidebar` (`ConsumerWidget`).
  - Watches `configSidebarProvider` (line 14) and `homeProvider` for the user (line 16).
  - Width: 75% of screen width clamped to 260–320 px.
  - Wrapped in `IgnorePointer(ignoring: !isOpen)`; `Stack` contains:
    - **Scrim**: `AnimatedOpacity` (250ms, easeInOut) black45 overlay; tap calls `setOpen(false)` (lines 30-38).
    - **Panel**: `AnimatedPositioned` (250ms) sliding from `left: -sidebarWidth` to `0`, Material elevation 16, `SafeArea`.
  - Header (`_buildHeader`, line 108): avatar letter from first char of `user.name` (fallback first char of translated `default_user_name`, else `'U'`), name or `default_user_name`, email line if non-empty, close `IconButton` → `setOpen(false)` (lines 171-174).
  - Menu list: commented-out **"Account"** item (lines 66-75, disabled/dead) and an active **"Settings"** tile (lines 76-90) that calls `setOpen(false)` then `Navigator.push(SettingsScreen)` (line 83).
  - Footer (`_buildFooter`, line 210): primary dot + `app_name`, and `sidebar_tagline`.

### UI perspective
> Tapping the menu icon on Home dims the screen and slides a panel in from the left. At the top are a circular avatar with the user's initial, their name, an email line if available, and a close (**X**) button.  
> The menu contains one visible entry, **"Settings"**, with a chevron. Below it, the footer shows the app name and tagline. Tapping the scrim, the X, or back closes the panel; choosing **"Settings"** closes the panel and pushes the Settings screen over Home.

### APIs Used
- **No direct HTTP API.** The displayed user (`name`, `email`) comes from `homeProvider` (which mirrors `authProvider.user`). All sidebar state is local/in-memory.
- No device integrations.

### Provider Lifecycle
- **`configSidebarProvider`** — `NotifierProvider<ConfigSidebarNotifier, ConfigSidebarState>`, **global — never disposed** (no `autoDispose`).
  - Created when `HomeScreen`/`ConfigSidebar` first watch it; `isOpen` defaults to `false`.
  - **Debugging note:** since the sidebar is always mounted inside `HomeScreen`'s `Stack`, `isOpen` persists across route stack changes. In practice it is closed before pushing Settings, but any path that leaves `isOpen = true` while Home is not visible will reopen the sidebar on return.
  - **Not best practice:** global open-state with no auto-reset/autoDispose; a route-local or ephemeral state would avoid stale open state.
- **`ConfigSidebar` watches the entire `homeProvider`** (line 16) just to read `user`, so it rebuilds on every order fetch/tab change. Minor inefficiency — could watch auth user directly.
- **No resources to dispose** — widget is stateless with only animation controllers managed by Flutter's implicit animations (good).

---

## 4. `settings/` — Presentation 4: Settings Screen

### Purpose
A standalone screen pushed from the sidebar that lets the user switch the app **language** (`id_ID` / `en_US`) behind a confirmation dialog, then resets navigation to `SplashScreen` so the UI reloads with the new locale.

### Files
- `settings/screens/settings_screen.dart` — `SettingsScreen` (`ConsumerWidget`, line 8).
  - Watches `localeProvider` (line 13).
  - AppBar: localized title `settings`.
  - Body: `ListView` with section header `language` (lines 33-65) and a card containing two `_buildLanguageTile` rows (line 76):
    - `language_indonesia` → `Locale('id', 'ID')`;
    - `language_english` → `Locale('en', 'US')`.
  - Selection is `currentLocale.languageCode == locale.languageCode`; selected tile shows a primary check circle, unselected shows an empty circle; tapping the already-selected tile does nothing (line 97-101).
  - `_showLanguageChangeDialog` (line 105): `AlertDialog` with `language_change_title`, `language_change_body`, Cancel (pops dialog, line 135), and Confirm (lines 142-158):
    - pops dialog (line 143);
    - calls `localeProvider.notifier.setLocale(newLocale)` (line 144);
    - `Navigator.pushAndRemoveUntil(SplashScreen, (route) => false)` (lines 146-150) clearing all routes.

### UI perspective
> The Settings page shows a **"Language"** section with two rows — **"Indonesian (Bahasa Indonesia)"** and **"English"** — each with a radio/check indicator.  
> Tapping the other language opens a **"Change Language?"** dialog explaining the app will reload; **"Cancel"** dismisses it, **"Change & Restart"** applies the language and returns the user to the splash screen, which routes back into login/home with the new language. Tapping the currently selected language does nothing.

### APIs Used
- **No HTTP API.**
- **Device integration (local persistence):** language selection is persisted indirectly through `LocaleNotifier.setLocale` (`lib/core/providers/locale_provider.dart`) → `StorageService.setLanguage('id' | 'en')` backed by `flutter_secure_storage`. On next launch `SplashNotifier.initialize` reads it back (`splash_provider.dart:29-45`) and calls `localeProvider.updateFromLanguageCode`.
- `MaterialApp` watches `localeProvider` (`lib/main.dart:23`) so the locale change rebuilds the app with the new translations.
- No unused API stubs here.

### Provider Lifecycle
- **`localeProvider`** (`lib/core/providers/locale_provider.dart:30`) — `NotifierProvider<LocaleNotifier, Locale>`, **global — never disposed**.
  - Created when `MaterialApp` first watches it; default `Locale('en', 'US')`, overwritten at startup by `SplashScreen`'s splash provider.
  - **Not best practice:** `setLocale` calls `storage.setLanguage(...)` without `await` and with no error handling, so persistence failures are silent (fire-and-forget).
  - **Debugging note:** `pushAndRemoveUntil` only clears the **route stack**; Riverpod providers live in the root `ProviderScope` and are **not** disposed. `homeProvider`, `orderSearchProvider`, and `configSidebarProvider` keep their cached state across this "restart". If auth is still `authenticated`, `LoginScreen` immediately returns Home without re-running `HomeNotifier.build`, so orders are not auto-refetched by the reset.
- **No local resources** — `SettingsScreen` is stateless (`ConsumerWidget`); the `AlertDialog` is managed by Flutter (good).

---

## Cross-Presentation Relationships

| Presentation | Entry point (UI trigger) | State provider | Key output |
|---|---|---|---|
| `home/` | Auth success in `login_screen.dart:63` / `registration_screen.dart:34-36` | `homeProvider` | Order dashboard; pushes Create Order / Detail Order / Search / opens sidebar |
| `order_search/` | Home header search icon (`home_screens.dart:149-156`) | `orderSearchProvider` (+ local `orderApiProvider`) | Search results list; pushes `DetailOrderScreen` |
| `config_sidebar/` | Home header menu toggle (`home_screens.dart:103-105`) | `configSidebarProvider` (+ `homeProvider` for user) | Closes sidebar; pushes `SettingsScreen` (`config_sidebar.dart:83`) |
| `settings/` | Sidebar "Settings" item (`config_sidebar.dart:76-90`) | Core `localeProvider` + `StorageService` | Persists language; resets navigation to `SplashScreen` |

### Data flow
- **Home** reads `authProvider` in `HomeNotifier.build` (`home_provider.dart:12`) and writes `user` into `HomeState`; the sidebar reads that same `homeProvider.user` for its header (so auth user changes flow Home → Sidebar).
- **Home** triggers `fetchOrders` on build (microtask, `home_provider.dart:23`), on pull-to-refresh (`home_screens.dart:45`), and on error retry (`home_screens.dart:472`). External flow `create_order` calls `homeProvider.notifier.refreshOrders()` after successful submission (`create_order_detail_screen.dart:71`).
- **Home and Search** both open `DetailOrderScreen(orderId: ...)` with a plain `Navigator.push` and ignore any return value; order changes made in detail/update are not reflected back automatically — the Home list only updates via pull-to-refresh or `refreshOrders()`.
- **Search** owns an independent state and its own `orderApiProvider` instance; no data is shared with Home beyond the `OrderDisplay` model and opening detail. Its `statusFilter` path is unreachable from the UI (`setStatusFilter` never called).
- **Sidebar** is always mounted inside Home's `Stack`; its visibility is entirely driven by `configSidebarProvider.isOpen`. Selecting Settings closes the overlay before pushing the Settings route.
- **Settings** writes the new locale to `localeProvider` and persists it via `StorageService`; it then clears the route stack to `SplashScreen`, which re-resolves the stored language and app state, and navigation re-enters `LoginScreen` → `HomeScreen` (with global provider state still cached).
