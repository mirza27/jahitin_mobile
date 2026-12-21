# Prompt: Generate Presentation Layer Documentation

You are a senior engineer writing onboarding documentation for a feature module's presentation layer. Produce **one** Markdown file that a new developer can use to understand the user journey, trace the code from first tap to final action, and spot lifecycle problems.

This prompt is project-agnostic. Substitute the bracketed inputs and adapt the framework terminology (see "Framework adaptation" at the end).

## Inputs

- `TARGET_DIR`: `<path to the presentation/feature module root>` — contains several subdirectories, each a presentation group (screen, page, sheet, widget, flow step).
- `FEATURE_ROOT`: `<parent feature directory>` — contains models, requests, etc. referenced by the presentation layer.
- `APP_ROOT`: `<project root>` — used to trace entry points, navigation callers, shared providers, API clients, and storage.
- `OUTPUT_FILE`: `<TARGET_DIR>/presentation-description.MD`
- `FEATURE_TITLE`: `<human-readable feature name>` (e.g. "Create Order")

## Objective

Create `OUTPUT_FILE` that documents every presentation group in `TARGET_DIR` from **two angles simultaneously**:

1. **UI / user perspective** — what the user sees, taps, and experiences, step by step.
2. **File-by-file technical breakdown** — state, actions, screens, widgets, API calls, provider lifecycle, and concrete debugging notes with `file:line` references.

The document must be accurate to the code, concise but dense, and explicitly call out places that are **not best practice** (leaked resources, global providers with no disposal, stale state, unclosed clients, etc.).

## Process (do this before writing)

1. **Inventory everything.** Recursively list all files in `TARGET_DIR`. Group files into the presentation subdirectories. Plan one numbered section per subdirectory, ordered by the **user flow**, not alphabetically.
2. **Read every file in full.** Do not skim. Read all state files, providers/notifiers/controllers/blocs, screens/pages, bottom sheets/dialogs, and every widget. Note exported types, public actions, fields, getters, computed properties, `initState`/`init`, `dispose`/`onClose`, listeners, timers, controllers, and navigation calls.
3. **Trace the end-to-end journey.** Find the external entry point (e.g. Home screen button) that navigates into the feature. Follow every `Navigator.push` / route / `showModalBottomSheet` / dialog call until the flow ends (submit, success, pop). Record exact `file:line` for each hop.
4. **Map each subdirectory.** For every presentation group, identify:
   - Its purpose in one or two sentences.
   - Every file's role and important details (state fields, status enums, provider actions, widget behaviors, text/validation/formatting behavior).
   - How it is opened/closed and what it returns or mutates.
   - Whether it is a standalone screen or an embedded component.
5. **Extract APIs / integrations.**
   - HTTP: endpoint, method, request body, response fields consumed, error behavior, timeout/headers, where the API client lives.
   - Device/platform integrations: permission requests, plugin calls, local storage.
   - Local-only behavior (in-memory mutations) vs persisted behavior.
   - Any dead/stub API methods that exist but are unused — call them out.
6. **Audit state/provider lifecycle.** For every provider/notifier/store/controller:
   - Declaration type and whether it is auto-disposed / lifecycle-bound.
   - Where and when it is created, seeded, and reset.
   - Whether it is disposed/reset when the user leaves the flow.
   - Resource leaks: text controllers, timers/debounce, focus nodes, subscriptions, HTTP clients, streams.
   - State coupling hazards (e.g. watching another provider in `build()` so upstream changes wipe local state).
   - Missing cancellation/mounted guards for async calls.
   - Explicitly mark good patterns and **not best practice** findings.
7. **Write the document** using the exact structure below.
8. **Verify** every claim against the source; add/adjust line numbers; confirm no file was omitted.

## Required Output Structure

Use exactly this skeleton, filling each bracketed part. Repeat the per-presentation block once per subdirectory.

```markdown
# <FEATURE_TITLE> — Presentation Layer Documentation

<1–2 sentence summary of what the module implements.> The `presentation/` layer is divided into **<N> presentation groups**, each owning a distinct part of the flow:

1. `<dir-1>/` — <one-line role>
2. `<dir-2>/` — <one-line role>
3. `<dir-3>/` — <one-line role>
4. `<dir-4>/` — <one-line role>

**Overall user flow (UI journey):**
```
<Starting screen> (tap "<entry action>")
   └── <dir-1> (<step description: key inputs>)
          └── <dir-2> (<step description>)
                 └── <dir-3> (<modal/sheet description>)
```

---

## Start Here — Entry Map (for new developers)

Use this path to trace the feature from the first tap to <final action>:

1. **Entry point (<where>)** — `<path/to/caller>:<line>`
   - The "<button/label>" button does `<navigation call / handler>`.
2. **<Step screen name>** — `<path/to/screen>:<line>`
   - `initState`/`init` <what it loads/requests>.
   - The "<button>" button <navigates to / triggers> `<target>` at line <n>.
3. **<Next screen/sheet>** — `<path>:<line>`
   - <key lifecycle call and line>.
   - <action> happens at line <n> via `<method>`.
4. **<Leaf component/sheet>** — `<path>:<line>`
   - `<static show / open method>` is the only way this widget is opened; it returns `<type>`.

**Debugging shortcuts:**
- <Symptom / area> → `<file>` / `<file>`.
- <Symptom / area> → `<file>`.
- <Symptom / area> → `<file>`.

---

## 1. `<dir-1>/` — Presentation 1: <Title>

### Purpose
<1–2 sentences. Bold the key inputs/decisions.>

### Files
- `<dir-1>/<state_file>` — `<StateClass>` + `<StatusEnum>` (`value1`, `value2`, ...).
  - Fields: `<field1>`, `<field2>`, ...
  - `<getter/computed>` <what it does and what UI behavior it drives>.
- `<dir-1>/<provider_file>` — `<Notifier/Controller>` with actions:
  - `<action1>(...)`
  - `<action2>(...)`
  - Exposed as `<providerName>`.
- `<dir-1>/<screen_file>` — `<ScreenClass>` (`<widget base class>`).
  - On init: <controller setup, listeners, post-frame callbacks>.
  - Listens to `<provider>`: <side effects>.
  - AppBar: <title, badge "<Step X of Y>", actions>.
  - Body: <sections in order>.
  - Bottom actions: <buttons, enabling condition, navigation>.
- `<dir-1>/<widget_file>` — `<WidgetClass>`.
  - <behavior, formatting, state, callbacks>.

### UI perspective
> <Present tense, second-person-ish walkthrough of what the user sees on open.>
> <What they can type/tap/select, in order, and the feedback they get.>
> <Disabled states, permission prompts, error behavior, and the transition to the next step.>

### APIs Used
- **No direct HTTP API.** <What lives in local state only.>
- <Indirect integration triggered from here: who calls what.>

<OR, when HTTP exists:>

All HTTP calls go through `<api client locations>`: base URL from `<config>`, headers/auth `<how>`, timeout `<value>`, errors `<how>`.

| API / Integration | Endpoint & method | Usage |
|---|---|---|
| `<ApiClass.method>` | `<METHOD> <path>` | <what it loads/submits, payload/response fields, error handling> |
| `<ApiClass.method>` | `<METHOD> <path>` | <...> |

<OR for device integrations only:>

All calls here are **device integration**, not HTTP:
- `<plugin>`:
  - `<call>` — <purpose and behavior>.
- <Local-only actions and unused stubs.>

### Provider Lifecycle
- **`<providerName>`** — `<declaration type>`, **<global — never disposed / auto-dispose / etc.>**.
  - Created on `<when>`.
  - `<action>` is called on `<condition>`; `<reset>` is <called/not called>.
  - **Debugging note:** <concrete consequence and where to look>.
  - **Not best practice:** <problem and what it should be>.
- **<Resource> (good):** <where disposed>.
- **Not best practice:** <leaked controller/timer/client>.

---

## 2. `<dir-2>/` — Presentation 2: <Title>

<same subsections: Purpose, Files, UI perspective, APIs Used (or APIs / Integrations Used), Provider Lifecycle>

---

## Cross-Presentation Relationships

| Presentation | Entry point (UI trigger) | State provider | Key output |
|---|---|---|---|
| `<dir-1>` | <trigger> | `<provider>` | <output> |
| `<dir-2>` | <trigger> | `<provider>` | <output> |

### Data flow
- <How presentation 1 writes state; how presentation 2 reads/seeds from it.>
- <How options/data are fetched and passed to sub-widgets.>
- <How the modal returns a value.>
- <What happens on success (reset chain, refresh, navigation).>
```

## Section-by-Section Rules

### Title, intro, and flow
- Use the exact H1 pattern: `# <Feature> — Presentation Layer Documentation`.
- Write a short intro naming the flow and the count of presentation groups.
- Number the groups in user-flow order and give each a one-line role.
- The ASCII flow uses `└──`, `──`, and indentation to show nesting; include the trigger in parentheses on the entry line.

### Start Here — Entry Map
- Numbered list; each item has a bold label, an em-dash, and `path:line` in backticks (use `~line` only when approximate).
- Briefly state what happens at that point (`initState`, navigation call, submit call).
- End with **Debugging shortcuts** — map symptoms to the exact files to inspect.

### Per-presentation sections
- Heading format: `## N. \`dir/\` — Presentation N: <Title>`.
- `### Purpose` — 1–2 sentences, bold the key inputs/outputs.
- `### Files` — one top-level bullet per file, ordered state → provider → screen/sheet → widgets. Use nested bullets for fields, actions, and behavior. Name the real classes/types. Call out non-obvious mechanics (toggle-off, fallback names, nullable-function `copyWith`, custom mode, debounce duration, formatting locale, validation, max height, keyboard insets).
- `### UI perspective` — a `>` blockquote. Describe the screen from the user's point of view in present tense: what appears, what they can do, what disables/enables controls, what feedback they get, and where they go next. Mention modal/sheet transitions and permission/error flows. Do not include code identifiers unless a visible label is a literal string (quote it in bold).
- `### APIs Used` / `### APIs / Integrations Used` — choose wording that fits:
  - No API: say **No direct HTTP API.** in bold, then describe local state and any indirect/device integration.
  - HTTP: start with a paragraph on the shared API client conventions (base URL source, headers/auth, timeout, exceptions). Then a markdown table: `API / Integration | Endpoint & method | Usage`. Every row names the method, the HTTP method + path, and what fields/behavior matter (including swallowed errors, 404 → null, refresh calls, payload shape).
  - Device integrations: bullet list of plugin calls with purpose and fallback behavior. Mention local-only mutations and unused stubs.
- `### Provider Lifecycle` — one bullet per provider/resource:
  - Bold the provider name, then declaration type, then disposal status in bold (`**global — never disposed**`, `**auto-dispose**`, etc.).
  - State when it is created, how it is initialized, and whether/when it is reset.
  - Add **Debugging note:** for concrete failure modes (stale state on reopen, an upstream `watch` wiping items, auto-dispose async race).
  - Add **Not best practice:** with the concrete problem and the recommended fix (e.g. should be `autoDispose` or reset on exit; controllers never disposed; `http.Client` never closed; no mounted/cancellation guard).
  - Add **Good disposals / good patterns:** for resources that are properly cleaned up.

### Cross-Presentation Relationships
- Table columns exactly: `Presentation | Entry point (UI trigger) | State provider | Key output`.
- `### Data flow` — bullets tracing writes/reads between groups, option loading, modal return value, and the success reset/refresh/navigation chain.

## Style Rules

- Use `---` horizontal rules between major top-level sections.
- Use em dashes in headings (`—`); use code formatting for paths, filenames, class names, methods, fields, endpoints, and literal UI labels in prose.
- Bold important identifiers, statuses, warnings, and literal button labels (e.g. **"Continue"**, **"Step 1 of 2"**).
- Keep prose tight and factual. Bullet points over paragraphs. Present tense.
- **Only document what the code actually does.** Do not invent behavior. If something is unused, stub, swallowed, or unreachable, say so explicitly.
- Distinguish observed behavior from best-practice judgment: label judgments with **Not best practice:** or **Debugging note:**.
- Include line numbers for entry points, lifecycle calls, and navigation triggers.
- Mention translated/visible strings as user-facing labels; note hardcoded fallbacks where they exist.
- Call out data/state coupling across groups (provider writes, `watch` dependencies, reset chains).
- Include any stale state or "works only by convention" notes a new developer would trip over.

## Final Quality Checklist

- [ ] Every file under `TARGET_DIR` is mentioned in its group's `### Files`.
- [ ] All presentation groups appear, numbered in user-flow order, with the same five subsections.
- [ ] The entry map traces from the external caller to the final submit/success with `file:line` references.
- [ ] Each `APIs Used` section accurately reflects HTTP, device integration, or local-only behavior; unused stubs are flagged.
- [ ] Each `Provider Lifecycle` section states disposal status and flags leaks/not-best-practice issues.
- [ ] `Cross-Presentation Relationships` table and `Data flow` bullets match the actual provider wiring.
- [ ] No invented features; ambiguous or approximate items are marked as such.

## Framework Adaptation

Keep the headings and structure identical, but map terminology to the target stack:

- Screen / Bottom sheet → Page, View, Screen, Dialog, Modal, Activity, Component.
- Provider / Notifier / State → Store, ViewModel, Bloc, Cubit, Controller, Hook, Reducer, Slice.
- `autoDispose` / lifecycle-bound → scoped/injected store, `dispose()` hook, route-scoped provider.
- `initState` / `dispose` → `useEffect`, `mounted`/`onUnmount`, `init`/`onClose`, component didMount/didUnmount.
- `ref.watch` / `ref.read` / listeners → subscriptions, selectors, observers, reactive bindings.
- Text controllers / timers → DOM refs, event listeners, debounce handles, subscriptions, streams.
- Widgets → child components / partials / composables.

Keep the "not best practice" audit, the UI-perspective blockquotes, and the `file:line` entry map regardless of framework.
