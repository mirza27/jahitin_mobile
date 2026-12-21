# Detail Order — Presentation Layer Documentation

This module implements the order detail and editing flow: viewing an order's summary/jobs, then editing its job items (add/edit/delete/status) and saving changes. The `presentation/` layer is divided into **2 presentation groups**, each owning a distinct part of the flow:

1. `detail_order/` — Read-only order detail screen (summary, job list, status, refresh, edit entry)
2. `update_order/` — Edit order screen (editable job cards, add/edit item sheet, status changes, save/discard guard)

**Overall user flow (UI journey):**
```
Home / Order Search (tap an order card)
   └── detail_order (order summary, job list, status chip, "Edit Order")
          └── update_order (add/edit/delete jobs, change status, "Save Order")
                 └── edit_job_bottom_sheet (add / edit a single job item)
                        └── exit_confirmation_dialog (on back with unsaved changes)
```

---

## Start Here — Entry Map (for new developers)

Use this path to trace the feature from the first tap to saving an order update:

1. **Entry point (Home screen or Order Search)** — `lib/features/home/presentation/home/screens/home_screens.dart:264` and `lib/features/home/presentation/order_search/screens/order_search_screen.dart:311`
   - The order card's `InkWell.onTap` does `Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailOrderScreen(orderId: order.orderId)))` (`home_screens.dart:265-269`, `order_search_screen.dart:312-316`).
2. **Detail Order screen** — `lib/features/detail_order/presentation/detail_order/screen/detail_order_screen.dart:11`
   - It is a `ConsumerWidget`; `ref.watch(detailOrderProvider(orderId))` at line 18. The provider's `build` schedules `fetchDetailOrder(orderId)` via `Future.microtask` at `detail_order_provider.dart:11` (HTTP call at `detail_order_provider.dart:23`).
   - Pull-to-refresh re-calls `fetchDetailOrder` at `detail_order_screen.dart:43`.
   - The bottom **"Edit Order"** button (line 592) pushes `UpdateOrderScreen(detailOrder: detailOrder)` at line 596; on a `true` result it re-fetches the detail at line 603.
3. **Update Order screen** — `lib/features/detail_order/presentation/update_order/screens/update_order_screen.dart:13`
   - Watches `updateOrderProvider(detailOrder)` at line 20; `loadReferences()` is scheduled in the provider's `build` (`update_order_provider.dart:18`).
   - **"Add Item"** opens the sheet at line 119 → `notifier.addJobItem` at line 126; card edit opens the sheet at line 179 → `notifier.updateJobItem` at line 187; delete at line 190; status change at line 192.
   - **"Save Order"** calls `notifier.submitUpdate()` at line 232 (provider line 121 → `PUT /order/update/{orderId}` at `update_order_provider.dart:136`), then pops `true` at line 240.
4. **Job sheet / exit dialog** — `lib/features/detail_order/presentation/update_order/widgets/edit_job_bottom_sheet.dart:23` and `lib/features/detail_order/presentation/update_order/widgets/exit_confirmation_dialog.dart:8`
   - `EditJobBottomSheet.show` is the only way the sheet is opened; it returns `Future<UpdateOrderItem?>`.
   - `ExitConfirmationDialog.show` returns `Future<bool?>`: `true` = save & leave, `false` = discard & leave, `null` = dismissed.

**Debugging shortcuts:**
- Detail load / retry / pull-to-refresh / error text → `detail_order_provider.dart` / `detail_order_screen.dart:119-165`.
- Order/job card display, price & deadline formatting, status chip colors → `detail_order_screen.dart:209-682` + `model/detail_order.dart`.
- "Edit Order" doesn't update detail screen → return value check at `detail_order_screen.dart:592-603`.
- Save / discard / unsaved-changes guard bugs → `update_order_screen.dart:42-80` + `update_order_provider.dart:121-152`.
- Dirty-state (`anyChanges`) wrong → `update_order_provider.dart:115-119` + value equality in `model/update_detail_order.dart:90-116, 182-208`.
- Job form fields, chips, custom service, price parsing → `edit_job_bottom_sheet.dart`.
- Status chips on edit cards / normalization → `edit_job_card.dart:231`.
- Category / service chips missing or wrong → `update_order_provider.dart:28-50` + `clothes_category_api.dart:18` / `service_type_api.dart:18`.
- API request/response parsing issues → `order_api.dart:111-174`.

---

## 1. `detail_order/` — Presentation 1: Order Detail Screen

### Purpose
Displays a single order: **customer info, deadline, job/status counts, total cost, and the job list**. It is the read-only landing screen for an order and the **entry point into editing** via the **"Edit Order"** button.

### Files
- `detail_order/detail_order_state.dart` — `DetailOrderState` + `DetailOrderStatus` (`initial`, `loading`, `loaded`, `error`).
  - Fields: `status`, `detailOrder` (`DetailOrder?`), `message` (`String?`).
  - `copyWith` uses `??` for every field, so `message` and `detailOrder` can never be cleared back to `null`.
- `detail_order/detail_order_provider.dart` — `DetailOrderNotifier` (`AutoDisposeFamilyNotifier<DetailOrderState, String>`):
  - `build(orderId)` (line 10): returns `loading` state and schedules `fetchDetailOrder(orderId)` via `Future.microtask` (line 11).
  - `fetchDetailOrder(orderId)` (line 15): reads token via `storageServiceProvider.getToken()`, calls `orderApi.getUserOrderDetail(orderId, token: token)` (line 23), parses `DetailOrder.fromJson(data)` (line 24), sets `loaded` + `detailOrder` (line 26) or `error` + `message = e.toString()` (line 31).
  - Exposed as `detailOrderProvider` (line 39) — `NotifierProvider.autoDispose.family`, keyed by `orderId` `String`.
- `detail_order/screen/detail_order_screen.dart` — `DetailOrderScreen` (`ConsumerWidget`, line 11) with `required String orderId`.
  - Watches `detailOrderProvider(orderId)` at line 18. No explicit `initState`; loading is triggered by the provider's `build`.
  - `RefreshIndicator` (line 39) calls `fetchDetailOrder(orderId)` at line 43.
  - AppBar (`_buildAppBarTitle`, line 54): order `name` if non-empty else `customerName`; subtitle `job_count` (`"{count} item"` / `"{count} item"` in EN) when loaded; while loading shows `order_detail`. Actions: status chip at line 34, only when `status == loaded` and `detailOrder != null`.
  - Body switch on status (`_buildBody`, line 98): `initial`/`loading` → centered `CircularProgressIndicator` (line 104); `error` → `_buildErrorState` (line 119) showing `state.message` or `error_load_detail` plus a **"Retry"** button that re-calls `fetchDetailOrder` at line 141; `loaded` → `_buildEmptyState` if `detailOrder == null` (line 113, effectively unreachable) else `_buildContent` (line 193).
  - Header card (`_buildOrderHeaderCard`, line 209): customer name (`customer_name_label`), optional phone (`phone_label`, hidden when null/empty), optional deadline formatted `EEEE, d MMMM yyyy` with `id_ID` locale; **"Total Items"** = `items.length`; **"Completed"** = count of items whose normalized status is `completed`/`selesai`/`done` over `items.length` (computed at line 212 — `taken`/`sudahdiambil` is **not** counted as completed); **"Total Cost"** = `order.totalPrice` formatted as `Rp `, `id_ID`, 0 decimals.
  - Job list (`_buildJobListSection`, line 376): `job_list` heading; empty → card with `no_job_items`; otherwise `_buildJobItemCard` (line 413) per item:
    - `#index`, plus status chip if `item.status` is non-empty (line 453).
    - Garment title = `item.clothesCategoryName ?? (clothesFor if non-empty else categoryName ?? default_garment_fallback)` — category name wins; `clothesFor` is only the title fallback when no category name exists.
    - Service title = `customServiceName` if non-empty, else `serviceTypeName`, else `'-'`.
    - Recipient row `Untuk:` uses the odd translation trick `context.tr('for_recipient_prefix', params: {'name': ''}) + replaceAll('{name}', '')` — relies on the `{name}` placeholder existing in the translation.
    - Cost row (`price_label`) formatted `Rp ` `id_ID`; optional notes box with `note_alt_outlined` icon.
  - Status chip (`_buildStatusChip`, line 634): normalizes by trim/lowercase/removing `_`; `inprogress` → `status_processed`; `completed`/`selesai` → `status_done`; `taken`/`sudahdiambil` → `status_picked_up`; `pending`/anything else → `status_not_started`.
  - Bottom bar (`_buildBottomBar`, line 570), rendered only when loaded + order non-null (line 46-49): outlined **"Edit Order"** button (line 592) does `await Navigator.push<bool>(UpdateOrderScreen(detailOrder: detailOrder))` (lines 593-598); if the result is `true`, re-fetches the detail (lines 600-603).

### UI perspective
> Opened whenever you tap an order card on **Home** or in **Order Search**. A spinner appears while the order loads; a failure shows an error message with a **"Retry"** button, and pull-to-refresh reloads at any time.
>
> Once loaded, the app bar shows the order name (or customer name) with the item count and a colored status chip. The header card lists the customer's name and phone (if any), the deadline, total items, completed count (e.g. **"2 / 5"**), and the total cost in Rupiah. Below it, the **"Order Item List"** shows each job as a card with its number, status chip, garment category, service type, recipient, cost, and notes; if there are no items, a "No order items" message is shown.
>
> At the bottom, the **"Edit Order"** button opens the edit screen. After you save changes there and return, the detail refreshes automatically to show the updated items; discarding changes leaves the detail as-is.

### APIs Used
All HTTP calls go through `lib/core/data/order_api.dart`: base URL from `API_URL` (`.env` via `flutter_dotenv`), `Content-Type: application/json`, `Authorization: Bearer <token>` read from `storageServiceProvider.getToken()` when non-empty, 15-second timeout, and non-2xx responses raise `ApiException` with `message`/`error` from the body or a fallback string.

| API / Integration | Endpoint & method | Usage |
|---|---|---|
| `OrderApi.getUserOrderDetail` | `GET /order/detail/{orderId}` | Initial load (provider line 23), pull-to-refresh, retry, and post-edit reload. Returns `body['data']` map (or `{}` if absent) → `DetailOrder.fromJson`; non-2xx throws `ApiException` surfaced as the error state message. |

Note: an empty `{}` response still parses into a non-null placeholder `DetailOrder` (`orderId: ''`, `customerName: '-'`, `status: 'pending'`, empty items), so the not-found/empty state is never shown.

### Provider Lifecycle
- **`detailOrderProvider`** — `NotifierProvider.autoDispose.family<DetailOrderNotifier, DetailOrderState, String>`, **auto-dispose, keyed by `orderId`**.
  - Created on the first `ref.watch` in `DetailOrderScreen.build`; `build` immediately schedules `fetchDetailOrder` in a microtask.
  - Disposed when the screen is popped (no more listeners); re-opening the order creates a fresh provider and re-fetches. **Good pattern:** no stale detail state across visits.
  - **Debugging note:** `fetchDetailOrder` has no `ref.mounted`/cancellation guard after its `await` points (token read, HTTP call). If the screen is popped mid-request, it can attempt a state write on a disposed notifier.
  - **Debugging note:** `copyWith` cannot clear `message`, so an earlier error message stays in state after a successful reload (harmless today because UI only reads it in `error` state, but it will resurface on a later error that produces a null message).
  - **Debugging note:** the `loaded` + `detailOrder == null` empty state is unreachable — `loaded` is always set with a parsed non-null `DetailOrder`. A backend "not found"/empty payload displays an order with blank/dash fields instead.
  - **Not best practice:** performing the fetch side effect inside `build()` (microtask) instead of an explicit load call/controller hook; and no cancellation/mounted guard for in-flight requests.
- **`orderApiProvider`** — `Provider<OrderApi>` (global, never disposed) holding an `http.Client()` that is **never closed** via `ref.onDispose` — **not best practice**.

---

## 2. `update_order/` — Presentation 2: Edit Order Screen

### Purpose
Lets the user edit an order's **job items** (add, edit, delete, change status) in memory and persist them with a full **"Save Order"** update. Includes an unsaved-changes guard on back navigation.

### Files
- `update_order/update_order_state.dart` — `UpdateOrderState` + `UpdateOrderStatus` (`initial`, `loading`, `loaded`, `updating`, `success`, `error`).
  - Fields: `status`, `anyChanges`, `errorMessage`, `orderId` (required), `existingDetailOrder`, `updatedDetailOrder`, `categories`, `serviceTypes`, `isLoadingReferences`.
  - `existingDetailOrder` is the dirty baseline; `updatedDetailOrder` is the editable copy.
  - `copyWith` uses `??`, so `errorMessage` (and the order snapshots) can never be reset to `null`.
  - `isLoadingReferences` is set by the provider but **never read by any widget**.
- `update_order/update_order_provider.dart` — `UpdateOrderNotifier` (`AutoDisposeFamilyNotifier<UpdateOrderState, DetailOrder>`; family key is the whole `DetailOrder` object):
  - `build(initialOrder)` (line 15): converts with `UpdateDetailOrder.fromDetailOrder(initialOrder)` (generates `localId = 'item_<index>_<millis>'` per item), returns `loaded` state with both `existingDetailOrder` and `updatedDetailOrder` set to that copy, and schedules `loadReferences()` via `Future.microtask` (line 18).
  - `loadReferences()` (line 28): reads token, fetches categories (`GET /category/list`) and service types (`GET /service/list`) in parallel with `Future.wait` (lines 37-40), stores them, clears `isLoadingReferences` (line 45); catches all errors silently and only clears the loading flag (lines 47-49).
  - Item mutations (all bounds-checked by `index` and recompute `anyChanges`): `addJobItem(item)` (line 52), `updateJobItem(index, item)` (line 67), `removeJobItem(index)` (line 83), `updateItemStatus(index, newStatus)` (line 99).
  - `_checkDirty(updated)` (line 115): `existingDetailOrder != updated`, relying on value equality of `UpdateDetailOrder` / `UpdateOrderItem` (which compare all fields **except `localId`**).
  - `submitUpdate()` (line 121): requires `updatedDetailOrder != null`; sets `updating`; reads token; sends payload = `updatedDetailOrder.toPayloadJson()` — a **`List<Map<String, dynamic>>` of items only** — to `orderApi.updateOrder(state.orderId, payload, token: token)` (line 136). On success sets `status: success`, `anyChanges: false`, `existingDetailOrder: updatedDetailOrder`, returns `true` (lines 138-143); on error sets `error` + `errorMessage` and returns `false` (lines 145-149).
  - Exposed as `updateOrderProvider` (line 154) — `NotifierProvider.autoDispose.family` keyed by `DetailOrder`.
- `update_order/screens/update_order_screen.dart` — `UpdateOrderScreen` (`ConsumerWidget`, line 13) with `required DetailOrder detailOrder`.
  - Watches `updateOrderProvider(detailOrder)` (line 20), reads the notifier (line 21), and `ref.listen`s (line 24) to show a red snackbar with `errorMessage` whenever `status == error && errorMessage != null`.
  - `PopScope` (line 42) with `canPop: !state.anyChanges` (line 43): system back with changes calls `ExitConfirmationDialog.show(context)` (line 47); `true` → `submitUpdate()` and pops `true` on success (lines 51-53); `false` → pops `false` (line 56); `null` (dialog dismissed) → stays.
  - AppBar custom leading back button (line 66) mirrors the same logic (lines 67-79); with no changes it pops immediately and returns no result (line 79). Title shows `updatedDetailOrder.name` (or customer name fallback), subtitle `deadline_prefix` with the `id_ID`-formatted deadline when present (line 83+).
  - Body: full-width **"Add Item"** (`btn_add_job`) button (lines 114-138) opens `EditJobBottomSheet.show(...)` (line 119) with `categories`, `serviceTypes`, and `defaultClothesFor: detailOrder.customerName`; a non-null result is appended via `notifier.addJobItem` (line 126). If `order == null || order.orderItems.isEmpty` shows an `empty_jobs_added` card; otherwise maps `EditJobCard`s (line 175):
    - `onEdit` opens `EditJobBottomSheet.show(initialItem: item, ...)` (line 179) → `notifier.updateJobItem(index, updatedItem)` (line 187).
    - `onDelete` → `notifier.removeJobItem(index)` immediately, no confirmation (line 190).
    - `onStatusChanged` → `notifier.updateItemStatus(index, newStatus)` (line 192).
  - Bottom bar (`_buildBottomBar`, line 204): **"Save Order"** button disabled while `status == updating` (spinner replaces the label); otherwise calls `submitUpdate()` (line 232), and on success shows `order_updated_success` snackbar (line 236) and pops `true` (line 240).
- `update_order/widgets/edit_job_card.dart` — `EditJobCard` (`StatelessWidget`, line 7) with `index`, `item`, `onEdit`, `onDelete`, `onStatusChanged`.
  - Header `#index` + delete icon calling `onDelete` immediately; the body is an `InkWell(onTap: onEdit)` (edit has no dedicated button).
  - Displays garment title = `categoryName` or `default_garment_fallback` (does **not** fall back to `clothesFor`), service title = `customServiceName` else `serviceName` else `'-'`, recipient line `for_recipient_prefix`, cost formatted `Rp ` `id_ID`, and a 2-line ellipsized notes snippet (`notes_label_colon`).
  - Four status chips from `_getStatusOptions`: `pending`, `inprogress`, `completed`, `taken` with localized labels; `_normalizeStatus` (line 231) maps `progress`/`diproses`, `selesai`/`done`, `sudahdiambil` variants (also stripping `_`), defaulting unknown to `pending`. Tapping a chip fires `onStatusChanged` immediately (in-memory only).
- `update_order/widgets/exit_confirmation_dialog.dart` — `ExitConfirmationDialog` (`StatelessWidget`, line 5) with static `show(context)` → `Future<bool?>` (line 8) using `showDialog<bool>` (barrier-dismissible by default, returning `null` if tapped outside).
  - Title `dialog_unsaved_title` ("Save Changes?"), content `dialog_unsaved_message`; **"Discard"** (`btn_discard`) pops `false` (line 44), **"Save"** (`save`) pops `true` (line 64).
- `update_order/widgets/edit_job_bottom_sheet.dart` — `EditJobBottomSheet` (`StatefulWidget`, line 9) with static `show(context, {initialItem, categories, serviceTypes, defaultClothesFor})` → `Future<UpdateOrderItem?>` (line 23). Uses `showModalBottomSheet` with `isScrollControlled: true`, transparent background, `MediaQuery.viewInsets.bottom` padding for the keyboard, max sheet height 90% of screen, rounded-top (24) surface.
  - `_EditJobBottomSheetState` (line 52), `initState` (line 67): creates 5 `TextEditingController`s (category text, clothesFor, customService, notes, price) seeded from `initialItem` or defaults — recipient falls back to `defaultClothesFor` (customer name), price is seeded as `price.toInt().toString()`; parses `categoryId`/`serviceId` to ints; enters custom-service mode when `customServiceName` is non-empty. All 5 controllers are disposed in `dispose()` (lines 103-110) — **good**.
  - Form sections in order: Garment Type (free-text `TextField` + horizontal category `FilterChip`s when `categories` non-empty; chip selected if ID matches or text matches name case-insensitively) → Job Type chips (`_buildServiceChips`, line 540) → recipient field (`recipient_optional_title`/hint) → notes multiline (`notes_optional_title`/hint) → cost field (`cost_optional_title`, `digitsOnly`, `Rp` prefix, hint `'50000'`) → **"Save Item"** / **"Update Item"** button (`btn_save_job` / `btn_update_job`).
  - Service chip behavior: API services shown when `serviceTypes` is non-empty; if none is named `lainnya` (case-insensitive), an extra `category_other` chip is appended — tapping it calls `_onSelectLainnyaService` (line 129), which clears `serviceId`, sets `serviceName = 'Lainnya'`, enables `_isCustomService`, and reveals the custom-service `TextField`. Tapping a normal service calls `_onServiceSelected` (line 120), which clears the custom text and leaves custom mode. **Chips do not toggle off** when tapping the already-selected chip.
  - Fallback when `serviceTypes` is empty: a static list of 8 entries (`service_new_tailoring`, `service_taper_in`, `service_let_out`, `service_shorten`, `service_replace_zipper`, `service_overlock`, `service_patch`, `category_other`). Labels are localized via `context.tr`, but the non-Lainnya chips store the Indonesian literal (`'Jahit baru'`, etc.) in `_selectedServiceName` with `serviceId` null, so payload `service_id` is `""`.
  - `_save` (line 137): parses price as `double` (default 0), trims fields, builds `UpdateOrderItem` — preserves `initialItem.localId` or generates `'item_<millis>'`, preserves `status` (default `pending`) and `saveCustomerNotes` (default `false`), sets `serviceName: 'Lainnya'` (hardcoded, not localized) in custom mode, `customServiceName` only if custom mode + non-empty. Pops with the result at line 163. No validation; barrier dismiss/swipe returns `null`.

### UI perspective
> Opened by tapping **"Edit Order"** on the detail screen. The app bar shows the order name with a deadline subtitle; the body starts with an **"Add Item"** button, followed by the order's job cards (or a "No order items added yet" box if empty).
>
> Each job card shows the item number, a delete icon, the garment category, service type, recipient, cost, and notes. Tapping the card body opens the slide-up **"Edit Order Item"** sheet; tapping a status chip (**"Not Started"**, **"In Progress"**, **"Completed"**, **"Picked Up"**) immediately changes that item's status in the form. Tapping the delete icon removes the item immediately without confirmation. **"Add Item"** opens the same sheet in add mode, with the recipient pre-filled from the customer name.
>
> The sheet contains a garment type field with category chips, job-type chips (plus an **"Other"** chip that reveals a custom job name field), recipient, notes, and a Rupiah-prefixed cost field. **"Save Item"** / **"Update Item"** closes the sheet and applies the item to the list.
>
> Changes live only in the form until you tap **"Save Order"** at the bottom (which disables and spins while saving). On success, a green "Order updated successfully" message appears and you return to the detail screen, which reloads. If you press back while there are unsaved changes, a **"Save Changes?"** dialog appears with **"Discard"** and **"Save"**; dismissing the dialog keeps you on the edit screen. If saving fails, an error message appears in a snackbar and you stay on the screen.

### APIs Used
All HTTP calls go through `lib/core/data/*_api.dart` with the same conventions as Presentation 1: `API_URL` from `.env`, `Content-Type: application/json`, `Authorization: Bearer <token>` from `storageServiceProvider.getToken()`, 15-second timeout, non-2xx throws `ApiException`.

| API / Integration | Endpoint & method | Usage |
|---|---|---|
| `ClothesCategoryApi.getCategories` | `GET /category/list` | Loads category options for the sheet's category chips via `loadReferences` (provider line 38). Errors are swallowed; categories stay empty (chips hidden). |
| `ServiceTypeApi.getServiceTypes` | `GET /service/list` | Loads service options for the sheet's service chips via `loadReferences` (provider line 39). Errors are swallowed; chips fall back to the static Indonesian list in the sheet. |
| `OrderApi.updateOrder` | `PUT /order/update/{orderId}` | Sends the full item list as a JSON array (`UpdateDetailOrder.toPayloadJson()`, model line 174): each item `{clothes_for, notes, service_id, custom_service_name, category_id, price (int via toInt()), save_customer_notes}`. The request contains **only items** — order name, customer, and deadline are not sent. Non-2xx throws `ApiException` shown in the error snackbar; success sets `success` and pops. |

### Provider Lifecycle
- **`updateOrderProvider`** — `NotifierProvider.autoDispose.family<UpdateOrderNotifier, UpdateOrderState, DetailOrder>`, **auto-dispose, keyed by the `DetailOrder` object**.
  - Created on first `ref.watch` in `UpdateOrderScreen.build`; state is seeded from the passed `detailOrder` snapshot and `loadReferences()` runs once in a microtask.
  - Disposed when the edit screen is popped; unsaved in-memory edits are discarded. **Good pattern:** family state does not leak across edit sessions.
  - **Debugging note (critical):** the family key is the whole `DetailOrder` instance, and `DetailOrder` does **not** override `==`/`hashCode` (`model/detail_order.dart:43`), so the key is object identity. If `UpdateOrderScreen` is ever rebuilt/pushed with a fresh `DetailOrder` instance (e.g. after a parent reload creates a new object), a new provider is created from scratch and all unsaved edits disappear. Keying by `orderId` would avoid this.
  - **Debugging note:** `loadReferences()` swallows every exception and `isLoadingReferences` is never read by the UI, so option loading failures are silent — the service chips quietly degrade to a static list with no service IDs, and the category chips disappear. A saved item from the fallback chips sends `service_id: ""`.
  - **Debugging note:** `submitUpdate()` and `loadReferences()` have no mounted/cancellation guard after their `await`s; popping the screen while a request is in flight can write state to a disposed notifier.
  - **Debugging note:** `UpdateOrderState.copyWith` cannot clear `errorMessage` (`??`), so the error snackbar triggered by `ref.listen` (`update_order_screen.dart:24`) fires whenever the state enters `error` with the retained message.
  - **Not best practice:** `submitUpdate()` is reachable from three places — bottom bar (disabled only while `updating`), the `PopScope` callback, and the AppBar back handler — and the latter two don't check `updating`, so a second back with unsaved changes while a save is in flight can trigger a concurrent `submitUpdate()`.
- **Good disposals:** all five `TextEditingController`s in `_EditJobBottomSheetState` are disposed in `dispose()` (lines 103-110); `EditJobCard` and `ExitConfirmationDialog` are stateless.
- **API providers** (`orderApiProvider`, `clothesCategoryApiProvider`, `serviceTypeApiProvider`) — global `Provider<T>`; each holds an `http.Client()` that is **never closed** via `ref.onDispose` — **not best practice**.

---

## Cross-Presentation Relationships

| Presentation | Entry point (UI trigger) | State provider | Key output |
|---|---|---|---|
| `detail_order` | Home / Order Search order card tap (`home_screens.dart:264`, `order_search_screen.dart:311`) | `detailOrderProvider(orderId)` (autoDispose family by `orderId`) | Loaded `DetailOrder`; pushes `UpdateOrderScreen`; re-fetches on `true` result |
| `update_order` | Detail screen **"Edit Order"** (`detail_order_screen.dart:592`) | `updateOrderProvider(detailOrder)` (autoDispose family by `DetailOrder` object) | `PUT /order/update/{orderId}` with updated item list; pops `true` (save) / `false` (discard) |

### Data flow
- `detail_order` fetches the order via `GET /order/detail/{orderId}` and passes the immutable loaded `DetailOrder` snapshot into `UpdateOrderScreen`; `updateOrderProvider` copies it into `existingDetailOrder` and `updatedDetailOrder` via `UpdateDetailOrder.fromDetailOrder`.
- All edits (add item via the sheet, edit item via the sheet, delete, status chip taps) mutate `updatedDetailOrder` in memory; `anyChanges` is recomputed each time by comparing it against `existingDetailOrder`, which drives `PopScope.canPop`.
- Category and service options are fetched by `UpdateOrderNotifier.loadReferences()` and passed into `EditJobBottomSheet.show` as **widget props** (the sheet has no provider dependency of its own).
- The sheet returns a single `UpdateOrderItem` to `UpdateOrderScreen`, which calls `addJobItem` or `updateJobItem`; the exit dialog returns `bool?` controlling save/discard.
- On save (from the bottom bar, the `PopScope` dialog, or the AppBar dialog), the provider sends the updated item array via `PUT`; success resets the dirty baseline and pops the screen with `true`. `DetailOrderScreen` then re-fetches the detail only when the result `== true`.
- The **Home / Order Search** lists are **not** refreshed by this flow — only the detail screen reloads, so list cards can remain stale until the user refreshes them.
