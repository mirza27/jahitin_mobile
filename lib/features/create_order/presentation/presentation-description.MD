# Create Order — Presentation Layer Documentation

This module implements the multi-step flow for creating a new order. The `presentation/` layer is divided into **4 presentation groups**, each owning a distinct part of the flow:

1. `create_order/` — Step 1 screen (order identity, customer, deadline)
2. `select_customer/` — Customer picker/creator widget embedded in Step 1
3. `create_order_item/` — Step 2 screen (order detail: items, totals, submit)
4. `handle_order_item/` — Bottom sheet modal for adding/editing a single order item

**Overall user flow (UI journey):**
```
Home (tap "Create New Order")
   └── create_order (Step 1 of 2: order name, pick customer via select_customer, deadline)
          └── create_order_item (Step 2 of 2: summary, item list, total, create)
                 └── handle_order_item bottom sheet (add / edit an item)
```

---

## Start Here — Entry Map (for new developers)

Use this path to trace the feature from the first tap to order submission:

1. **Entry point (Home screen)** — `lib/features/home/presentation/home/screens/home_screens.dart:175`
   - The "New Order" button (`_buildNewOrderButton`) does `Navigator.push(MaterialPageRoute(builder: (_) => const CreateOrderScreen()))`.
2. **Step 1 screen** — `lib/features/create_order/presentation/create_order/screen/create_order_screen.dart:12`
   - `initState` loads order name, requests contacts via `selectCustomerProvider`, and sets the default order name in `addPostFrameCallback`.
   - The bottom "Continue" button pushes Step 2 at line ~212: `CreateOrderDetailScreen()`.
3. **Step 2 screen** — `lib/features/create_order/presentation/create_order_item/screens/create_order_detail_screen.dart:16`
   - `initState` calls `loadCategoriesAndServices()` (line 31).
   - Add/edit job opens the sheet at line 46: `HandleOrderItemBottomSheet.show(...)`.
   - Submit happens via `submitOrder()` on the "Create Order" button (~line 188).
4. **Item sheet** — `lib/features/create_order/presentation/handle_order_item/handle_order_item_bottom_sheet.dart:14`
   - `HandleOrderItemBottomSheet.show` is the only way this widget is opened; it returns a `CreateOrderItem?`.

**Debugging shortcuts:**
- Entry/flow bugs (can't open, wrong screen, back behavior) → start in `home_screens.dart` then `create_order_screen.dart`.
- Step 1 data bugs (order name, customer, deadline) → `create_order_provider.dart` / `create_order_state.dart`.
- Contact permission / customer list bugs → `select_customer_provider.dart`.
- Item list / submit / payload bugs → `create_order_detail_provider.dart` + `create_order/model/create_order_request.dart`.
- Item form bugs (recipient, service, category, cost, notes) → `handle_order_item_provider.dart` / `handle_order_item_state.dart`.

---

## 1. `create_order/` — Presentation 1: Step 1 Screen

### Purpose
The first screen of the order-creation flow. Collects the minimum required data to continue: **order name**, **customer**, and an optional **target deadline**.

### Files
- `create_order/create_order_state.dart` — Immutable state (`CreateOrderState`) + `CreateOrderStatus` enum (`initial`, `loading`, `ready`, `error`).
  - Fields: `orderName`, `selectedCustomer`, `deadline`, `selectedQuickDays`, `errorMessage`.
  - `isValid` getter requires non-empty `orderName` and a non-null `selectedCustomer` — this drives the bottom button enabled/disabled state.
  - `deadlineOrEmpty` returns ISO string or empty string (deadline is optional).
- `create_order/create_order_provider.dart` — `CreateOrderNotifier` (Riverpod `Notifier`) with actions:
  - `updateOrderName(name)`
  - `selectCustomer(customer)` / `clearCustomer()`
  - `setDeadline(date)` / `clearDeadline()`
  - `setQuickDeadline(days)` (computes `today + days`)
  - `reset()` (clears back to initial state)
  - Exposed as `createOrderProvider`.
- `create_order/screen/create_order_screen.dart` — `CreateOrderScreen` (`ConsumerStatefulWidget`).
  - On `initState`: loads existing `orderName` into the controller, listens to text changes → updates provider.
  - On first frame (`addPostFrameCallback`): if order name empty, prefills with localized default (`default_order_name`); then calls `selectCustomerProvider.notifier.checkAndLoadContacts()` to request contact permission and load device contacts.
  - Listens to `selectCustomerProvider` (permission result): if denied/permanently denied, shows error snackbar and pops to the first route.
  - AppBar: back button, title "New Order", badge **"Step 1 of 2"**.
  - Body: Order Name field → `CustomerSearchField` (from `select_customer/`) → `DeadlinePickerSection`.
  - Bottom action bar: "Continue to Detail" button, enabled only when `state.isValid`; tapping pushes `CreateOrderDetailScreen`.
- `create_order/widgets/deadline_picker_section.dart` — `DeadlinePickerSection`.
  - Three quick chips: 3 days, 1 week, 2 weeks (`QuickDateChip`). Tapping an active chip again clears the deadline.
  - Below chips: a date field showing formatted deadline (`EEEE, d MMMM yyyy`, `id_ID`) or placeholder. Tapping opens `showDatePicker` (from today to +2 years). When set, shows a close (X) icon to clear.
- `create_order/widgets/quick_date_chip.dart` — `QuickDateChip`, an animated selectable chip (primary border/fill when selected).

### UI perspective
> Shown when the user taps **"Create New Order"** on the Home screen. The user sees the **"New Order"** page with a **Step 1 of 2** badge.  
> They can type or keep the pre-filled order name, search/select a customer (the customer search field lives inside this screen but is powered by Presentation 2), and optionally set a target deadline using the quick chips or the calendar picker.  
> Until both name and customer are filled, the **"Continue"** button at the bottom is disabled. On the first open, the app requests contact permission; if denied, the user is notified and returned to Home.

### APIs Used
- **No direct HTTP API.** Order name and deadline live in local state only.
- Contacts are triggered indirectly on first frame: `create_order_screen.dart` calls `selectCustomerProvider.notifier.checkAndLoadContacts()`, which requests contacts permission and loads device contacts via the `flutter_contacts` plugin (the integration itself belongs to Presentation 2).

### Provider Lifecycle
- **`createOrderProvider`** — `NotifierProvider<CreateOrderNotifier, CreateOrderState>`, **global — never disposed** (no `autoDispose`).
  - Created on first `ref.read` in `CreateOrderScreen.initState`.
  - `reset()` is only called on successful submit (Step 2's `_handleSuccess`); `select_customer` also calls `clearCustomer()` on success.
  - **Debugging note:** backing out of Step 1 with the AppBar back button does **not** reset state, so reopening "New Order" shows the previous order name, customer, and deadline (stale state).
  - **Not best practice:** should be `NotifierProvider.autoDispose` or explicitly reset when leaving the flow.
- **Local controller disposal (good):** `_orderNameController` is disposed in `_CreateOrderScreenState.dispose()`.

---

## 2. `select_customer/` — Presentation 2: Customer Selection

### Purpose
Handles contact permission, loading device contacts into a searchable customer list, selecting an existing customer, or creating a new manual customer. It is **not a standalone screen** — it renders as the `CustomerSearchField` widget embedded in `create_order` Step 1, but it is its own presentation domain with its own state/provider.

### Files
- `select_customer/select_customer_state.dart` — `SelectCustomerState` with `SelectCustomerStatus` (`initial`, `loading`, `ready`, `error`) and `ContactPermission` (`initial`, `granted`, `denied`, `permanentlyDenied`).
  - Holds `customers: List<CustomerContact>`, `selectedCustomer`, `errorMessage`.
- `select_customer/select_customer_provider.dart` — `SelectCustomerNotifier`:
  - `checkAndLoadContacts()`: requests read permission via `flutter_contacts`, handles granted/limited → loads contacts; permanentlyDenied/denied → sets error + permission flags.
  - `_loadContactsFromDevice()`: fetches names + phones, maps contacts that have at least one phone to `CustomerContact` (fallback name "Tanpa Nama"), marks status `ready`.
  - `selectCustomer(customer)`, `clearCustomer()`
  - `createCustomer(name, phone, address?)`: creates a new `CustomerContact` (id from timestamp), adds it to the list, selects it.
  - `reset()`.
  - Exposed as `selectCustomerProvider`.
- `select_customer/widgets/customer_search_field.dart` — `CustomerSearchField` (`ConsumerStatefulWidget`).
  - Section header "Customer" with spinner while loading contacts, subtitle, and a **"New Customer"** button.
  - If a customer is already selected: shows a `ListTile` card (avatar initial, name, phone) with a close button that clears selection (in both `select_customer` and `create_order` providers).
  - Otherwise: a search `TextField`. Typing triggers a 300ms debounced filter over `customers` by name or phone, with an immediate loading state.
  - Suggestions dropdown: loading spinner while filtering; if no match → "Customer not found" + "Add New" button; if matches → tappable list; selection syncs to both `selectCustomerProvider` and `createOrderProvider`.
  - **Add Customer dialog**: form with name (required), phone (required), address (optional); on save calls `createCustomer` and selects it.

### UI perspective
> Inside Step 1, the **Customer** section shows a search box. When tapped and typed into, it filters the phone's contacts live (debounced, showing a spinner ~300ms) and displays matching name/phone suggestions; the user taps one to select it, which replaces the search box with the selected customer's card.  
> If the searched contact doesn't exist, a **"Customer not found → Add New"** prompt appears, opening a dialog to enter name, phone, and address manually; saving creates and selects that customer immediately.  
> On first entering Step 1, the app asks for contacts permission; granting loads contacts, denying shows an error snackbar and sends the user back to Home.

### APIs / Integrations Used
All calls here are **device integration**, not HTTP:
- `flutter_contacts` plugin:
  - `FlutterContacts.permissions.request(PermissionType.read)` — requests contacts read permission.
  - `FlutterContacts.getAll(properties: {ContactProperty.name, ContactProperty.phone})` — loads device contacts; only contacts with at least one phone are mapped to `CustomerContact` (fallback name "Tanpa Nama").
- `createCustomer(...)` is **local-only** — it adds a `CustomerContact` to the in-memory list and does not call the backend.
- `CustomerApi.getUserCustomerContacts()` / `syncUserCustomerContacts()` exist as stubs returning `{}` and are unused.

### Provider Lifecycle
- **`selectCustomerProvider`** — `NotifierProvider<SelectCustomerNotifier, SelectCustomerState>`, **global — never disposed** (no `autoDispose`).
  - Created/kept alive across the app; Step 1 calls `checkAndLoadContacts()` every time it opens.
  - `clearCustomer()` is called on successful submit; `reset()` is **never called**, so the loaded contacts list stays in memory until app restart.
  - **Debugging note:** contacts are loaded once per Step 1 open; search filters this in-memory list only (no API pagination/requery). On permission denial, the listener in `create_order_screen.dart` pops to the first route.
  - **Not best practice:** no `autoDispose`/reset when leaving the flow; stale contacts remain in memory and permission/error state may persist across sessions.
- **Good disposals:** `CustomerSearchField` cancels the debounce `Timer` and disposes `_searchController` / `_focusNode` in `dispose()`.
- **Not best practice:** `_showAddCustomerDialog` creates three local `TextEditingController`s (name/phone/address) and never disposes them when the dialog closes — should be owned by a stateful form widget or disposed on close.

---

## 3. `create_order_item/` — Presentation 3: Step 2 Order Detail Screen

### Purpose
The second (final) screen of the flow. Shows a summary of Step 1 data, lets the user manage the list of order items (add/edit/delete), shows total cost, and submits the order to the API.

### Files
- `create_order_item/create_order_detail_state.dart` — `CreateOrderDetailState` with `OrderDetailStatus` (`initial`, `loading`, `ready`, `submitting`, `success`, `error`).
  - Fields: `orderName`, `customer`, `deadline`, `orderItems`, `clothesCategories`, `serviceTypes`, `isLoadingOptions`, `optionsErrorMessage`, `customerNotes`.
  - Computed: `totalCost` (sum of item prices), `canSubmit` (has customer, at least one item, not currently submitting).
- `create_order_item/create_order_detail_provider.dart` — `CreateOrderDetailNotifier`:
  - `build()`: seeds state from `createOrderProvider` (order name, customer, deadline) via `ref.watch`.
  - `loadCategoriesAndServices()`: parallel fetches categories (`/category/list`), service types (`/service/list`), and — if customer has a phone — customer notes via `/customer/phone-search`. Populates `clothesCategories`, `serviceTypes`, `customerNotes`.
  - Item mutations: `addOrderItem`, `updateOrderItem`, `removeOrderItem`.
  - `buildCreateOrderRequest()`: maps state + items into `CreateOrderRequest` with timezone-offset deadline; converts items to `CreateOrderItemRequest` (custom service name only when no service id).
  - `submitOrder()`: requires `canSubmit`; sets `submitting`, calls `orderApi.createUserOrder`, sets `success` or `error`.
  - `reset()`.
  - Exposed as `createOrderDetailProvider`.
- `create_order_item/screens/create_order_detail_screen.dart` — `CreateOrderDetailScreen` (`ConsumerStatefulWidget`).
  - On init: calls `loadCategoriesAndServices()`.
  - AppBar: back button, title "Order Detail", badge **"Step 2 of 2"**.
  - Body:
    1. `CustomerSummaryCard` (customer avatar/name/phone, order name, deadline) with edit icon → pops back to Step 1.
    2. Jobs header with item count (`job_list_with_count`).
    3. Empty state prompt with checkroom icon + **"Add First Job"** button when no items; otherwise the list of `OrderItemCard`s + **"Add Another Job"** outline button.
    4. `PaymentBreakdownCard` showing total cost.
  - Bottom `BottomActionBar` (Create Order button, spinner while submitting).
  - `_openAddOrderItemSheet`: opens `HandleOrderItemBottomSheet`, passing existing item (for edit), default recipient name, categories/services, `isFirstItem`, and first-item customer notes. On result: updates existing item or adds new.
  - `_handleSuccess`: resets create_order, select_customer, detail providers; refreshes home orders; shows success snackbar; pops to first route.
- `create_order_item/widgets/customer_summary_card.dart` — Summary card of Step 1 data with editable icon.
- `create_order_item/widgets/order_item_card.dart` — Card per item: category name + service badge, recipient line, price (Rp formatted), notes snippet, overflow menu (edit/delete).
- `create_order_item/widgets/payment_breakdown_card.dart` — Total cost row.
- `create_order_item/widgets/bottom_action_bar.dart` — Bottom submit bar with `canSubmit`/`isSubmitting` state.

### UI perspective
> Shown after tapping **"Continue"** on Step 1. The user sees the **"Order Detail"** page with a **Step 2 of 2** badge.  
> At the top is a summary card of the customer, order name, and deadline (with an edit icon to jump back to Step 1).  
> Below is the **Jobs** section — initially an empty prompt with an **"Add First Job"** button; once items are added, they appear as cards showing category, service badge, recipient, price, and notes, each with a ⋮ menu for **Edit/Delete**. An **"Add Another Job"** button appends more items.  
> At the bottom, the total cost is displayed, and the **"Create Order"** button becomes active only when a customer exists and at least one item is listed. Tapping it submits to the API (button shows a spinner), then on success resets state, refreshes Home's order list, shows a success message, and returns to Home.

### APIs Used
All HTTP calls go through `lib/core/data/*_api.dart`: base URL from `API_URL` (`.env` via `flutter_dotenv`), `Content-Type: application/json`, `Authorization: Bearer <token>` from `storageServiceProvider.getToken()`, 15-second timeout, errors raise `ApiException`.

| API / Integration | Endpoint & method | Usage |
|---|---|---|
| `ClothesCategoryApi.getCategories` | `GET /category/list` | Loads clothes categories (id + name) for the item form chips in Presentation 4. |
| `ServiceTypeApi.getServiceTypes` | `GET /service/list` | Loads service types (id + name) for the item form chips in Presentation 4. |
| `CustomerApi.searchCustomerByPhone` | `POST /customer/phone-search` body `{ "phone": "<customer phone>" }` | Looks up the customer by phone and extracts `data.Notes` (or `notes`) to prefill the first item's notes. `404` returns `null`; errors are ignored so order creation isn't blocked. |
| `OrderApi.createUserOrder` | `POST /order/create` | Submits the order using `CreateOrderRequest.toJson()`: `name`, `deadline`, `customer` (`customer_name`, `customer_phone`), `order_items` (`clothes_for`, `notes`, `price`, `is_save_customer_notes`, optional `clothes_category_id`, `service_type_id`, `custom_service_name`). |
| `homeProvider.refreshOrders()` → `OrderApi.getUserOrders` | `GET /order/list` | After success, refreshes Home's order list. |

### Provider Lifecycle
- **`createOrderDetailProvider`** — `NotifierProvider<CreateOrderDetailNotifier, CreateOrderDetailState>`, **global — never disposed** (no `autoDispose`).
  - Created on Step 2 `ref.watch`; `loadCategoriesAndServices()` called in `initState` (post-frame).
  - `reset()` only on successful submit; going back to Step 1 leaves state alive.
  - **Debugging note (critical):** `build()` uses `ref.watch(createOrderProvider)`, so **any Step 1 state change re-runs `build()` and wipes Step 2 state — including `orderItems`**. If items disappear after editing Step 1, this is the cause.
  - **Success reset chain** (`_handleSuccess`): `createOrderProvider.reset()`, `selectCustomerProvider.clearCustomer()`, `createOrderDetailProvider.reset()`, `homeProvider.refreshOrders()`, `popUntil(isFirst)`.
  - **Not best practice:** `build()` should use `ref.read(createOrderProvider)` for one-time seeding (or watch only mirrored fields) to avoid wiping items; provider should be `autoDispose` or reset on leaving the flow.
- **API providers** (`orderApiProvider`, `customerApiProvider`, `clothesCategoryApiProvider`, `serviceTypeApiProvider`) — `Provider<T>`, global; each holds an `http.Client()` that is **never closed** via `ref.onDispose` (not best practice).
- **Not best practice:** `loadCategoriesAndServices()` / `submitOrder()` have no mounted/cancellation guard for in-flight calls if the provider is later made `autoDispose`.

---

## 4. `handle_order_item/` — Presentation 4: Add/Edit Order Item Bottom Sheet

### Purpose
A modal bottom sheet used to create a new order item or edit an existing one. Captures recipient, service type (or custom service), clothes category, cost, and notes.

### Files
- `handle_order_item/handle_order_item_state.dart` — `HandleOrderItemState`.
  - Fields: `itemId`, `recipientName`, `selectedCategoryId/categoryName`, `selectedServiceTypeId/serviceName`, `customServiceName`, `isCustomServiceMode`, `cost`, `notes`, `saveCustomerNotes`, `isFirstItem`, `categories`, `serviceTypes`.
  - `isEditMode` (`itemId != null`).
  - `toCreateOrderItem(fallbackRecipient)`: builds `CreateOrderItem`; generates id from timestamp when new; trims recipient/notes; nullable custom service name only in custom mode.
  - NOTE: `copyWith` uses nullable **function** parameters (e.g. `int? Function()?`) so fields can be explicitly set to `null`.
- `handle_order_item/handle_order_item_provider.dart` — `handleOrderItemProvider` (`NotifierProvider.autoDispose` so sheet state is discarded when closed).
  - `initialize(...)`: in edit mode hydrates from `existingItem` (detects custom-service mode); in create mode seeds recipient from default, categories/services, and customer notes for the first item.
  - Actions: `setRecipientName`, `selectCategory` (toggle), `selectServiceType` (toggle), `toggleCustomServiceMode`, `setCustomServiceName`, `setCost`, `setNotes`, `setSaveCustomerNotes`.
- `handle_order_item/handle_order_item_bottom_sheet.dart` — `HandleOrderItemBottomSheet` (`ConsumerStatefulWidget`) with static `show(...)` returning `Future<CreateOrderItem?>`.
  - Modal (`isScrollControlled`, transparent background, respects keyboard insets), max height 88% of screen, rounded top.
  - Header: drag handle, title "Add Job"/"Edit Job", close button.
  - Body: `RecipientInputField`, `ServiceTypeSelector`, `ClothesCategorySelector`, `CostInputField`, `NotesInputField`, then **"Save Job"** button which pops with the resulting `CreateOrderItem`.
  - On init calls provider `initialize(...)` in a post-frame callback.
- `handle_order_item/widgets/recipient_input_field.dart` — Text field for who the clothes are for (prefilled with customer name).
- `handle_order_item/widgets/service_type_selector.dart` — Selectable service chips + **"Lainnya (Kustom)"** chip that toggles a custom-service text field; cancel link resets selection.
- `handle_order_item/widgets/clothes_category_selector.dart` — Selectable category chips (optional), cancel link clears selection, fallback text if empty.
- `handle_order_item/widgets/cost_input_field.dart` — Cost field prefixed "Rp", digits-only with `ThousandsSeparatorInputFormatter` (id_ID grouping).
- `handle_order_item/widgets/notes_input_field.dart` — Multi-line notes field + (for the first item only) a **"Save customer notes"** checkbox with subtitle.

### UI perspective
> Shown as a slide-up sheet when the user taps **"Add First Job"**, **"Add Another Job"**, or an item's **⋮ → Edit** on Step 2.  
> The user fills a form: recipient name (pre-filled with the customer's name), selects a service type from chips or chooses **"Custom"** to type a custom service name, optionally selects a clothes category, enters a cost with automatic thousands separators (prefixed "Rp"), and writes notes. For the first item only, they also see a **"Save customer notes"** checkbox so notes are stored to the customer for future orders.  
> Tapping **"Save Job"** closes the sheet and returns the item to Step 2, where it appears in (or updates within) the jobs list.

### APIs Used
- **No API calls.** This presentation is pure local form state.
  - Categories and service types are passed in from Step 2 (which fetched them via `GET /category/list` and `GET /service/list`).
  - The resulting `CreateOrderItem` (including `saveCustomerNotes`) is returned to Step 2 and is only persisted when Step 2 calls `POST /order/create` (`is_save_customer_notes` in the item payload).

### Provider Lifecycle
- **`handleOrderItemProvider`** — `NotifierProvider.autoDispose<HandleOrderItemNotifier, HandleOrderItemState>`, **auto-dispose**.
  - Created when the bottom sheet widgets `ref.watch` it; initialized via `initialize(...)` in a post-frame callback.
  - Automatically disposed when the sheet closes and no listeners remain — **good pattern**, prevents stale form state between openings.
  - **Debugging note:** because it is auto-dispose, reading it outside the sheet (e.g. during `show()` before widgets mount) or in-flight async work after close has no state to update.
- **Text controllers (good):** `RecipientInputField`, `CostInputField`, `NotesInputField`, and `ServiceTypeSelector` create their controllers in `initState`, sync via `ref.listen`, and dispose them in `State.dispose()`.

---

## Cross-Presentation Relationships

| Presentation | Entry point (UI trigger) | State provider | Key output |
|---|---|---|---|
| `create_order` | Home → "Create New Order" | `createOrderProvider` | Step 1 data (name/customer/deadline) |
| `select_customer` | Embedded in Step 1 (Customer field) | `selectCustomerProvider` | Selected/new `CustomerContact` synced into `createOrderProvider` |
| `create_order_item` | Step 1 → "Continue" | `createOrderDetailProvider` | Order submission + success reset |
| `handle_order_item` | Step 2 → Add / Edit job | `handleOrderItemProvider` (autoDispose) | `CreateOrderItem` added/updated in Step 2 |

### Data flow
- Step 1 (`create_order`) watches/pushes to `createOrderProvider`; `select_customer` also writes selected customer into `createOrderProvider` so Step 1's `isValid` works.
- Step 2 (`create_order_item_detail`) reads `createOrderProvider` in `build()` to seed its state, then fetches options/notes via APIs and stores `CreateOrderItem`s locally.
- The bottom sheet (`handle_order_item`) isolates its form state in an auto-dispose provider and returns a single `CreateOrderItem` to Step 2.
- On successful submit, all three long-lived providers (`createOrder`, `selectCustomer`, `createOrderDetail`) are reset and Home orders are refreshed.
