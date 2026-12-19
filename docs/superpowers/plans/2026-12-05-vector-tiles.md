# Vector Tiles (flutter_map_vector_tiles) Integration Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the five OSM raster `TileLayer` surfaces with the `flutter_map_vector_tiles` 2.12.0 MapLibre-style vector tile layer, using OpenFreeMap's public instance (light `liberty` and dark `dark` styles, no API key), and load a native dark style instead of the current `darkModeTileBuilder` color inversion.

**Architecture:** A single app-owned style-loading service owns the `vt.Style` for the whole app so all map surfaces share one fetch, one sprite set and one glyph set, and so widget tests can inject a pre-loaded fake style instead of hitting the network. Each `FlutterMap` still gets its own `vt.VectorTileLayer` and disposes nothing it does not own (the shared style is disposed only by the service, once, on app teardown). The "Map theme" setting (`SettingsProvider.mapThemeMode`) selects the style URL: `liberty` for light, `dark` for dark, `system` resolved through the existing `mapBrightness` helper.

**Tech Stack:** Flutter / Dart ^3.8.0, `flutter_map` 8.4.0, `flutter_map_vector_tiles` ^2.12.0, `latlong2`, `provider`, `flutter_test`. No native code, no new platform configuration.

**Spec:** Findings section below — the decisions (source, scope, dark-mode handling, style lifecycle) were confirmed with the user on 2026-12-05. Confirmed scope: **all 5 map surfaces**, **OpenFreeMap source**, **native dark style**. Confirmed wiring: the style service is registered in the **root `MultiProvider`** (app-lifetime, no per-map dispose), and the attribution tap links to **OpenFreeMap** (`https://openfreemap.org/`).

## Findings this implements (the spec)

1. **Five raster map surfaces to convert.** `lib/features/map/widgets/map_canvas.dart:72` (the main map page, the only one that applies the dark filter via `darkModeTileBuilder`), `lib/features/trips_add/widgets/mini_map_box.dart:187` (`MiniMapBox`) and `:298` (`FullscreenMapOverlay`), `lib/features/trips_add/cupertino/widgets/route_overview_map.dart:67`, and `lib/features/trips_add/cupertino/widgets/glass_map_picker.dart:116`. All five use the same OSM template `https://tile.openstreetmap.org/{z}/{x}/{y}.png` and `errorTileCallback: (tile, error, stackTrace) {}`.
2. **Map theme is a three-state setting, not a two-state.** `SettingsProvider.mapThemeMode` (`lib/core/providers/settings_provider.dart:31, 81, 297-315`) is `ThemeMode.light | dark | system`, persisted as `map_theme`. `mapBrightness` (`lib/ui/adaptive/map_theme.dart:13-22`) already resolves `system` to the app theme's brightness. The plan keeps this semantics and maps brightness → style URL.
3. **Dependency compatibility confirmed.** `flutter_map` 8.4.0 (needs `^8.2.0`), `latlong2` 0.10.1 (needs `>=0.9.1 <0.11.0`), `intl` 0.20.2 (needs `>=0.19.0 <1.0.0`), `http` 1.4.0 (needs `^1.2.0`), `path_provider` 2.1.2 (needs `^2.1.0`). No version conflict; add `flutter_map_vector_tiles: ^2.12.0` and resolve.
4. **Style URLs.** OpenFreeMap public instance serves MapLibre style JSON directly (no `.json` suffix, no key): light `https://tiles.openfreemap.org/styles/liberty`, dark `https://tiles.openfreemap.org/styles/dark`. The package's `StyleReader(uri: ...).read()` fetches the URI and parses it; the `tiles.` hostname must be used by clients (per OpenFreeMap's quick-start) and is required for the package's own network path.
5. **Lifecycle.** The package's `Style` must be disposed to release HTTP clients, sprite images and glyphs (`style.dispose()`). The `VectorTileLayer` itself takes `theme`, `tileProviders`, `rasterSources`, `sprites`, `glyphs` and needs no per-map disposal. This means the style must live outside the individual `StatelessWidget` maps (several of which are ephemeral and re-created on every build).
6. **Widget tests must not hit the network.** Existing map tests render real `FlutterMap` + `TileLayer` (e.g. `test/map_page_views_test.dart:167-263`) and rely on the raster tile loader failing silently. A `VectorTileLayer` requires a parsed `vt.Style`; the network `StyleReader` cannot run in `testWidgets` without `HttpOverrides`/`runAsync`. A load-once style service with injectable fake styles keeps those tests green.

## Global Constraints

- Add exactly one new dependency: `flutter_map_vector_tiles: ^2.12.0`. No other pub changes.
- The style must be fetched **once** per app run and shared across all five map surfaces; do not call `StyleReader.read()` per map or per build.
- `vt.Style.dispose()` is owned by the app-level service only, not by individual maps.
- Preserve existing user-visible behavior: same "Map theme" three-state setting, same camera/min/max zoom behavior in `MapOptions`, same markers/polylines/attribution overlays layered **above** the vector layer.
- Attribution: the vector layer's sources require showing attribution. Keep the existing `OsmMark`/`SimpleAttributionWidget`-style credit (currently `OsmMark` per map) and extend the text to `© OpenFreeMap · © OpenMapTiles · © OpenStreetMap contributors`. OpenFreeMap's terms require attribution for non-MapLibre clients.
- Dark mode uses the **native dark style** (load `dark` URL), replacing the `darkModeTileBuilder` filter. Remove the filter code from `map_canvas.dart`.
- Tests: `flutter analyze` (no new issues) and the full `flutter test` stay green, including `test/map_page_views_test.dart`, `test/map_page_controller_test.dart`, and any architecture tests. Widget tests inject a fake style; do not let `StyleReader` network run inside `testWidgets`.
- Run everything from the repo root.

## Review Focus

Conditions a reasonable person would expect to work that no single task's happy path covers — each owned by a test named in the task:

1. **The style is shared, not re-fetched.** The main map, a mini-map and a full-screen picker must reuse one `vt.Style` (one sprite/glyph set, one dispose). The service must expose a stable object identity; owner: Task 2 `"…returns the same Style instance"`.
2. **Dark vs light style switches with the theme.** Flipping `SettingsProvider.mapThemeMode` between light/dark/system (including `system` resolving through the app theme) must load the corresponding URL; owner: Task 2 `"…style URL follows the map theme"`.
3. **Map options are preserved under the new layer.** `minZoom: 0, maxZoom: 22`, keep-alive, interaction options, `onPositionChanged` and `onMapEvent` (rotation → compass) still work with `VectorTileLayer` in place; owner: Task 3 widget test asserting the map still mounts and the compass still updates on rotation.
4. **Attribution and overlays stay visible.** Polylines, markers (user position, searched place), direction chevrons and the `OsmMark` credit render **above** the vector layer and are not swallowed; owner: Task 3 + Task 4 widget tests asserting marker/overlay presence alongside `VectorTileLayer`.
5. **No leak on teardown.** Creating and disposing maps must not dispose the shared style or double-dispose it; owner: Task 2 service test asserting a single dispose and `Task 4` reuse through `FullscreenMapOverlay`.
6. **Every surface works offline-in-tolerant mode.** A failed style fetch degrades gracefully (existing maps' empty-tile tolerance), not a crash; owner: Task 2 service error-path test.

---

### Task 1: Add the dependency and pin the style URLs

**Files:**
- Modify: `pubspec.yaml`
- New: `lib/features/map/vector_tiles/vector_tile_style.dart` (constants + typedef only)
- Verify: `pubspec.lock`

**Interfaces:**
- Produces: `const String kVtLightStyleUrl = 'https://tiles.openfreemap.org/styles/liberty'` and `const String kVtDarkStyleUrl = 'https://tiles.openfreemap.org/styles/dark'`; a typedef `typedef VectorTileThemeMode = ThemeMode;` if needed (not required — reuse `ThemeMode`).

- [ ] **Step 1: Add the dependency.**
  Add `flutter_map_vector_tiles: ^2.12.0` under `dependencies:` in `pubspec.yaml` (alphabetical order, after `flutter_map`). Run `flutter pub get` and confirm `pubspec.lock` gains `flutter_map_vector_tiles` (transitive deps it pulls are already present: `characters`, `meta`, etc.). Confirm `flutter analyze` still passes.

- [ ] **Step 2: Create the style URL constants file.**
  Create `lib/features/map/vector_tiles/vector_tile_style.dart` holding the two OpenFreeMap style URLs as `const` strings with a doc comment naming OpenFreeMap as the source and noting no API key is required. This is the single place the hosts are pinned.

**Definition of done:** `flutter pub get` resolves cleanly; the constants file compiles under `flutter analyze`; no map behavior changed yet.

---

### Task 2: App-level vector-tile style service

**Files:**
- New: `lib/features/map/vector_tiles/vector_tile_style_service.dart`
- New: `test/vector_tile_style_service_test.dart`
- (Optional) register in the app's top-level `MultiProvider`.

**Interfaces:**
- Produces: `class VectorTileStyleService` with:
  - `VectorTileStyleService({vt.StyleReader Function(String uri)? reader})` — injectable reader for tests.
  - `Future<vt.Style> styleFor(ThemeMode mode)` — resolves `system` via a supplied brightness callback (defaults to reading the app theme), fetches `liberty`/`dark`, caches the result keyed by URL so switching theme reuses already-loaded styles, and memoizes a single in-flight `Future` so concurrent callers get the same instance.
  - `Brightness Function()? brightness` — injected resolver for `ThemeMode.system` in tests.
  - `vt.Style? get cachedStyle` and `int get fetchCount` (both `@visibleForTesting`).
  - `Future<void> dispose()` — disposes each cached `vt.Style` once (idempotent) and clears the cache. Callers (map pages) must **not** dispose the style themselves.
- Consumes: `kvVtLightStyleUrl`/`kVtDarkStyleUrl` from Task 1; the package's `vt.StyleReader`.

- [ ] **Step 1: Write the failing tests first (TDD).**
  In `test/vector_tile_style_service_test.dart`, build the service with a fake `reader` that returns a lightweight `vt.Style` (a style with an empty theme, empty providers, no sprites/glyphs — sufficient for identity tests and for the fake-style injection used by the widget tests in Tasks 3–4). Tests:
  - `"returns the same Style instance for concurrent calls"` — two awaited `styleFor(ThemeMode.light)` calls return `identical` styles and `fetchCount == 1`.
  - `"dark and light load different URLs"` — `styleFor(ThemeMode.light)` and `styleFor(ThemeMode.dark)` pass the correct URLs to the fake reader; `fetchCount == 2`.
  - `"system resolves through the injected brightness"` — inject `brightness: () => Brightness.dark` and assert `styleFor(ThemeMode.system)` used the dark URL.
  - `"dispose is idempotent and single"` — call `dispose()` twice; the fake style's dispose is invoked exactly once per cached style; a subsequent `styleFor` after `dispose` returns a fresh style.
  - `"a failed fetch surfaces the error and allows retry"` — reader throws; `styleFor` rethrows; the next `styleFor` retries (fetchCount increments) rather than caching the failure.

- [ ] **Step 2: Implement the service.**
  Implement caching (per-URL), a shared in-flight future (dedupe), brightness resolution for `ThemeMode.system`, idempotent dispose, and the `@visibleForTesting` knobs. Keep the service free of BuildContext; the app wires `brightness` from `mapBrightness`.

- [ ] **Step 3: Wire it into the app's root `MultiProvider`.**
  Register the service in the app's root `MultiProvider`, so all map surfaces read the same instance. Because it is app-lifetime, no per-map dispose is needed; dispose happens on app teardown (the app's `main`/root teardown calls `service.dispose()`). Keep the service free of `BuildContext`; the root wires its `brightness` resolver to `mapBrightness`.

**Definition of done:** the five service tests pass; `flutter analyze` clean.

---

### Task 3: Main map page — swap `TileLayer` for `VectorTileLayer` with native dark style

**Files:**
- Modify: `lib/features/map/widgets/map_canvas.dart`
- Modify: `lib/features/map/map_page.dart` (style loading + brightness wiring) only if the canvas cannot read the service directly
- Test: `test/map_page_views_test.dart` (extend existing suite) and `test/map_page_controller_test.dart` (unchanged, must stay green)

**Interfaces:**
- Consumes: `VectorTileStyleService` from Task 2; `mapBrightness` from `lib/ui/adaptive/map_theme.dart`; the package `vt.VectorTileLayer`.
- Produces: a private `_VectorTileBackdrop` widget (or equivalent) that: reads the service, `FutureBuilder`s `styleFor(mode)`, renders `vt.VectorTileLayer(theme:, tileProviders:, rasterSources:, sprites:, glyphs:)`, and on error renders a neutral background so the map never crashes (mirrors the existing empty-tile tolerance).

- [ ] **Step 1: Write the failing widget tests.**
  Extend `test/map_page_views_test.dart`'s `pump` harness to register a fake `VectorTileStyleService` (returning a lightweight `vt.Style`) instead of hitting the network. Add:
  - `"the map mounts with a vector tile layer"` — after `pump`, `find.byType(vt.VectorTileLayer)` is present; no uncaught network error is surfaced.
  - `"a dark map theme loads the dark style"` — set `settings.setMapTheme(ThemeMode.dark)` and assert the fake service received the dark URL (via a captured call list on the fake reader).
  - `"markers and polyline overlays still render above the vector layer"` — with a searched place and a fake user position set, assert the user-position `MarkerLayer` and the searched-place marker are still found alongside `vt.VectorTileLayer`.

- [ ] **Step 2: Implement the swap.**
  In `map_canvas.dart`, replace the `TileLayer(...)` in `children` with the `_VectorTileBackdrop`. Remove the `darkModeTileBuilder`/`mapBrightness(context) == Brightness.dark ? ... : null` branch — dark mode is now a native style. Keep `MapOptions` unchanged (min/max zoom, keepAlive, interaction options, callbacks). Keep `RenderedPolylineLayer`, chevrons and both `MarkerLayer`s as direct children above the backdrop.

- [ ] **Step 3: Verify rotation/compass path.**
  Confirm the existing `"rotating alone shows the compass"` test still passes — `onMapEvent` on `MapOptions` is untouched, so rotation still propagates to `_rotation`.

**Definition of done:** extended `map_page_views_test.dart` passes; existing `map_page_views_test.dart` and `map_page_controller_test.dart` stay green; `flutter analyze` clean.

---

### Task 4: Trip-add mini maps, route overview and glass picker

**Files:**
- Modify: `lib/features/trips_add/widgets/mini_map_box.dart` (both `MiniMapBox` and `FullscreenMapOverlay`)
- Modify: `lib/features/trips_add/cupertino/widgets/route_overview_map.dart`
- Modify: `lib/features/trips_add/cupertino/widgets/glass_map_picker.dart`
- Test: `test/vector_tile_style_service_test.dart` (reuse) or a small new widget test for the shared backdrop

**Interfaces:**
- Consumes: the same shared `_VectorTileBackdrop` (or a shared public `VectorTileBackdrop` widget lifted out of Task 3 so it is reusable). To avoid duplicating the backdrop across files, promote it in Task 3 to `lib/features/map/vector_tiles/vector_tile_backdrop.dart` and reuse here.
- Produces: three surfaces that render `VectorTileBackdrop` in place of their `TileLayer`, layered under their existing markers/polylines/`OsmMark`.

- [ ] **Step 1: Reuse the backdrop (lift it public).**
  If Task 3 left the backdrop private, make it a public `VectorTileBackdrop` in `lib/features/map/vector_tiles/vector_tile_backdrop.dart` with the same fake-service-friendly constructor, so mini maps can use it without duplicating logic.

- [ ] **Step 2: `MiniMapBox` and `FullscreenMapOverlay`.**
  In `mini_map_box.dart`, replace the two `TileLayer` blocks (lines ~187 and ~298) with `VectorTileBackdrop`. Keep the centered movable pin, the maximize button, and the `OsmMark`. `FullscreenMapOverlay` reuses the same shared style (Task 2's per-URL cache means the fullscreen route from a mini-map adds no new fetch).

- [ ] **Step 3: `RouteOverviewMap`.**
  In `route_overview_map.dart`, replace the `TileLayer` (line ~67) with `VectorTileBackdrop`, keeping the dotted `PolylineLayer` and the `_Pin` `MarkerLayer` above it.

- [ ] **Step 4: `GlassMapPicker`.**
  In `glass_map_picker.dart`, replace the `TileLayer` (line ~116) with `VectorTileBackdrop`, keeping the centered pin, title glass, name field, coordinates text and `OsmMark`.

- [ ] **Step 5: Tests.**
  Add widget tests (or extend Task 2's test file) that render each surface with the fake service and assert: a `VectorTileLayer` is present, no network error surfaces, and each surface's own marker/overlay (`_Pin`, centered pin, `OsmMark`) is still found.

**Definition of done:** all three surfaces render the vector backdrop under their overlays; new tests pass; the full suite stays green; `flutter analyze` clean.

---

### Task 5: Attribution (native) and dark-mode cleanup

> **Decision (user, 2026-12-05):** use flutter_map's **native** attribution layer
> (`SimpleAttributionLayer`) instead of extending the custom `OsmMark`. The
> attribution lives inside the shared `VectorTileBackdrop` (Task 3), so it is
> present and correct on every vector surface, and the now-unused custom
> `OsmMark` widget files are deleted.

**Files:**
- Modify: `lib/features/map/vector_tiles/vector_tile_backdrop.dart` (native attribution already added in Task 3)
- Modify: `lib/features/map/vector_tiles/vector_tile_style.dart` (`kVtAttribution`, `kVtAttributionUrl`)
- Delete: `lib/widgets/osm_mark.dart`, `lib/widgets/cupertino/osm_mark_cupertino.dart`, `lib/widgets/material/osm_mark_material.dart`
- Test: `test/map_page_views_test.dart` (attribution assertion)

**Interfaces:**
- Consumes: OpenFreeMap/MapTiles/OSM attribution requirement; flutter_map's `SimpleAttributionLayer`.
- Produces: the vector surfaces render `SimpleAttributionLayer.singleLink(text: kVtAttribution, onTap: <OpenFreeMap>)` above the tiles — the native flutter_map credit box, not a custom widget.

- [ ] **Step 1: Native attribution.**
  The `VectorTileBackdrop` already layers flutter_map's `SimpleAttributionLayer.singleLink` (`kVtAttribution` → OpenFreeMap) above the `vt.VectorTileLayer`. Confirm it is present on all five surfaces via the backdrop.

- [ ] **Step 2: Remove the dark filter.**
  Grep the repo for `darkModeTileBuilder` and remove any remaining reference (it should already be gone after Task 3). Confirm nothing else imports it.

- [ ] **Step 3: Delete the dead custom credit.**
  Remove `lib/widgets/osm_mark.dart` and its material/cupertino variants; no remaining reference exists.

- [ ] **Step 4: Attribution test.**
  In `map_page_views_test.dart`, assert the credit text (e.g. `find.textContaining('OpenFreeMap')`) is present on the rendered map page.

**Definition of done:** native attribution text present and correct on all five surfaces; `darkModeTileBuilder` fully removed from the codebase; custom `OsmMark` deleted; tests pass; `flutter analyze` clean.

---

### Task 6: Full verification

**Files:** none (verification only).

- [ ] **Step 1: Static analysis.**
  From the repo root run `flutter analyze` and confirm no new issues (especially unused imports after the `TileLayer` removals and the `darkModeTileBuilder` removal).

- [ ] **Step 2: Full test suite.**
  Run `flutter test`. All existing tests plus the new vector-tile service/backdrop tests pass. Pay attention to `test/map_page_views_test.dart` (network-free fake style) and any architecture tests (`test/architecture_test.dart`).

- [ ] **Step 3: Manual smoke check (device/emulator, optional but recommended).**
  Run the app, open the map page in light and dark map theme, confirm: tiles load from OpenFreeMap (light `liberty` / dark `dark`), labels render crisp, the compass still rotates, markers/polylines/attribution show above the tiles, and a mini-map / glass picker / route overview in the trip-add flow render correctly. Confirm no style re-fetch on navigation (network tab shows one style load per theme).

**Definition of done:** `flutter analyze` clean, full `flutter test` green, manual smoke check passes.

---

### Task 7: Finish the development branch

**Files:** none (git workflow only).

**Context:** The vector-tiles work lives on a feature branch forked from
`loading-improvements` (which already carries the Task 1 commit that added the
dependency and style URLs). This task completes that branch using the
`finishing-a-development-branch` workflow. In this repo the branch is
`feat/maplibre-vector-tiles`, forked from `loading-improvements`.

- [ ] **Step 1: Final verification.**
  From the repo root run `flutter analyze` (no new issues) and `flutter test`
  (green) on the feature branch before integration.

- [ ] **Step 2: Present the finishing menu.**
  Offer exactly the three options from the `finishing-a-development-branch`
  skill (merge back to `loading-improvements` / push and open a PR / keep the
  branch as-is) and wait for the user's choice. The base branch is
  `loading-improvements`.

- [ ] **Step 3: Execute the chosen option.**
  Merge locally, push + open a PR, or leave as-is per the user's selection, and
  report the result (including any PR URL).

**Definition of done:** the user-selected integration action is executed and
reported; the full suite is green on the integrated result.

---

## Out of Scope (future follow-ups)

- **Bundled/offline styles:** shipping a `style.json` + PMTiles/MBTiles as app assets (fully offline) is a later enhancement; this plan uses the network style (with on-disk tile caching from the package).
- **Style selection UI:** only light/dark/system are used today via the existing "Map theme" setting; offering multiple MapLibre styles (Liberty/Bright/Positron/Fiord) is a future extension and does not change this plan's service shape.
- **Tap queries / feature state / 3D buildings:** the package supports these (`VectorTileLayerController`), but the app has no current need; not implemented here.