# Heavenly Axis project knowledge

## Identity and current baseline

Heavenly Axis customizes compatible Roblox PlayerGui controls. It is for players and creators who need a HUD layout that fits their screen and reach. Android landscape is the first design target. Portrait, tablet, and PC mouse and keyboard remain supported interface paths. Original by Syshi. V2 inspired by Danechka. The repository history retains attribution. [Product overview](../README.md) · [Release history](CHANGELOG.md)

V3.7.0 adds Arrange and uses Axium 0.2.0. V3.6.0 is the comparison baseline. Axium bundles independently and the editor retains its self-contained release. Check the entry modules and the generated source digest before comparing builds. The persistent configuration schema and application version are separate. [Editor source](../src/App.lua) · [Build tool](../tools/build.py)

The product direction is a dark, cyan-accented editing canvas with a compact toolbar, a contextual Quick Edit inspector, and a secondary workspace. Familiar actions should stay visible with short labels and purposeful Lucide icons. Use brief, optional motion and confirmed feedback. The local development target is VS Code with OpenAI Codex on a resource-constrained Linux laptop. Keep dependencies and setup small.

## Established product contract

| Workflow | Durable behavior |
| --- | --- |
| Select and inspect | A normal tap prefers a confidently inferred complete control. Whole control, Individual layer, and Entire container are distinct scopes. Scope switching preserves context without adding a layout edit. Select Through exposes alternatives and gives a passive, reversible outline preview before selection. |
| Smart Layers | Discover accessible PlayerGui descendants. Search, expand and filter the tree as needed. Ignore affects ordinary hit selection. Lock protects an object from direct edits and intentionally blocks operations that would change it through a parent or reflow. Editor rules remain separate from saved HUD layouts. |
| Direct editing | Touch drag, two-finger pinch, sliders and handles share one interaction owner. PC retains mouse handles, keyboard steps and box selection. Move, size, rotate and opacity have independent capability checks. Show the supported action or explain the restriction beside the control. |
| Groups | A selection can include unrelated controls. Temporary and named groups support group-level transforms, member editing, alignment and distribution. Prune descendants that already move with a selected ancestor. |
| Arrange | Plan row, column and grid placement for complete independently movable controls. Preview without writing live geometry. Apply as one transaction. A compatible existing layout is a separate container-level operation that affects a known sibling set. |
| Profiles and persistence | Resolve global, experience, place, device and orientation scopes in order. Save establishes a verified checkpoint or reports memory-only acceptance. Preview and import can be cancelled before Apply. JSON export is a portable representation of an accepted checkpoint. |
| Startup and recovery | Startup reserves one session and applies supported saved edits. Use a bounded wait and a clear result. A draft requires explicit recovery. Missing or ambiguous objects stay unresolved until matched safely or explicitly remapped. Safe Mode restores available originals and preserves stored layouts. |
| Reset | Reset a control to original values, reset the current HUD context through a confirmed transaction, or separately restore editor panel placement. Reset All clears live selection and transient gesture UI. Save keeps the context override and broader profiles remain available. |
| Learning and feedback | Optional Quick Start and resumable Guided Tour use isolated practice objects. Help remains available in the workspace. Notifications announce important outcomes with semantic title, accent and icon. Their lifetimes are bounded and their surfaces are noninteractive. |

For exact behavior, use the [user guide](../README.md) and the [architecture contracts](ARCHITECTURE.md).

## Architecture and state ownership

- **Application lifecycle.** `Bootstrap` acquires client services and prevents duplicate initialization. `App` coordinates current selection, scope, gestures, transactions, history, pending changes, UI and restoration. `Config`, `History`, `Storage`, `Profiles` and `EditorPreferences` implement plain-data configuration and recovery. No Roblox Instance belongs in portable state.
- **GUI and input.** `Discovery`, `SmartLayers`, and `ControlScopes` separate visible identity, hit ranking and contextual scope from editability. `Input` owns touch and mouse capture. `Transform`, `Geometry`, `Appearance`, and `TransformOpacity` work from original and transaction baselines. `Coordinates` maps between pointer, absolute GUI and local placement. `UILayout` decides responsive safe-area placement.
- **Presentation.** `UI`, `Onboarding`, `ActionReference`, and `Notifications` present editor actions and feedback. The shared native UI layer contains tokens, reusable component primitives, passive Lucide drawing, and owned motion. Axium is maintained under `src/axium/`. It exposes presentation and lifecycle primitives. Editor integration supplies actions and state without transferring PlayerGui indexing, HUD control, profiles, or startup to the library.
- **Packaging and tests.** `tools/build.py` creates the editor's embedded module factories and identical release files. Axium has a separate ModuleScript bundle and a development-only showcase bundle. Its dependency boundary is checked by the packager. `tests/` contains isolated Lua 5.4 suites. `tests/support/Roblox.lua` models GUI instances and signals. `studio/TestHUD.client.lua` exercises native controls in an owned test place. The Luau compiler separately checks target-language syntax. [Detailed module map](ARCHITECTURE.md#responsibility-boundaries) · [Build and test protocol](TESTING.md#automated-checks)

An edit moves from pointer input through scope resolution and operation eligibility, then from a fixed baseline to property writes. The final verification step commits one history entry or rolls back. Panel placement, ignore rules and tutorial progress follow an independent editor-settings path. Arrange separates a pure preview from verified writes. Keep the preview stable for a given input, confirm the same objects and expected rectangles when applying, and keep the last verified checkpoint during rollback. A saved managed arrangement belongs to the identified layout owner and depends on compatible affected membership. An unmet prerequisite must not silently select a different write target.

## Technical decisions worth preserving

- **Identity and hierarchy.** Exact compatible descriptors include accessible ancestry and class. Recreated instances receive fresh original baselines and resolve through unique portable identities. Names, colors and apparent proximity alone cannot identify a control. Composite recognition uses actionable ancestors and bounded evidence from repeated visible structure. [Identity and scope contracts](ARCHITECTURE.md#portable-state-and-identities)
- **Coordinate spaces.** Work in Core UI inset coordinates. Normalize mouse input before hit testing. Subtract the overlay parent's absolute origin when drawing and keep the editor inside usable safe bounds. Anchors, UDim scale and offset, nested UIScale, clipping, and rotation change how a visual delta becomes a property write. Use actual supported geometry and keep normal writes idempotent. [Roblox GuiBase2d](https://create.roblox.com/docs/reference/engine/classes/GuiBase2d) · [Absolute and relative sizing](https://create.roblox.com/docs/ui/position-and-size) · [Size modifiers](https://create.roblox.com/docs/ui/size-modifiers)
- **Layout ownership.** A visible control can be identified even when its movement is controlled by a list, flex, grid, or table. A simple list can allow compatible child resizing while determining position. Flex and grid can determine both. AutomaticSize, constraints, and nested or rotated parents can further restrict operations. An explicitly selected, compatible container can provide group motion. A movable inner visual is a different target and its motion alone proves nothing about where the functional control receives input. [List and flex layouts](https://create.roblox.com/docs/ui/list-flex-layouts) · [Grid and table layouts](https://create.roblox.com/docs/ui/grid-table-layouts)
- **Reference arrangement.** The six-finger target places four abilities in a compact left-side 2 × 2 block, with Ultimate near it and joystick access below. Jump and Block stay reachable on the right while leaving camera space. Dash and Punch are existing controls for manual shoulder triggers. The editor provides general-purpose arranging. The reference art and its annotations do not belong in a generated HUD. [Authorized fixture and acceptance procedure](TESTING.md#complete-arrangement-workflow)
- **Managed presets.** A grid can adjust its existing fill direction, row or column limit, cells and gaps. A plain list can use fill direction, wrapping and one shared gap when the predicted arrangement fits. The preset records the exact owner, controller class and name, and direct member identities. Roster changes release the override, and exact compatible recreation can restore it. V3.7 reads older V3 configurations. A V3 configuration with the new `arrangement` field needs V3.7 or later. [Architecture](ARCHITECTURE.md) · [Layout source research](REFERENCE-DESIGN.md#layout-ownership-for-arrangement)
- **Rotation and opacity.** Use the authored rectangle center and stable gesture geometry. Preserve original alpha per supported visual surface. Relative opacity multiplies existing coverage and bounds the descendant plan. Distinguish per-surface opacity from CanvasGroup composition where pixels overlap. Fully faded targets remain available through explicit inspection. [Rotation API](https://create.roblox.com/docs/reference/engine/classes/GuiObject#Rotation) · [CanvasGroup API](https://create.roblox.com/docs/reference/engine/classes/CanvasGroup)
- **Touch and lifecycle.** Keep scroll, long hold, pan, pinch, slider, and modal ownership mutually coherent. Joining a pinch takes a fresh stable two-contact baseline. Lifting either finger commits once. Interruptions release capture and roll back. Keep scanner, storage, and pane rebuilding outside input updates. Debounce structural change. Disconnect and cancel owned resources when a component, dialog or session ends. [Touch and device checks](TESTING.md#common-manual-sequence)
- **Persistence.** Keep V3 readers compatible with existing full entries. Sparse overrides and explicit removals retain inheritance decisions. A staged write, backup, validation and readback protect the previous checkpoint. Damaged or ambiguous data remains recoverable. A profile changes the HUD. Editor settings change editor behavior. [Storage and recovery](ARCHITECTURE.md#storage-and-recovery)

## Previous failures and open questions

| Case | Lesson and regression location |
| --- | --- |
| A number, icon or label wins a normal tap | Independent editability is a poor proxy for intent. Rank composed controls using hierarchy and presentation. Keep exact layers accessible in the scope menu and picker. Test repeated abilities, overlays and alternative scopes in `tests/discovery.lua`, `tests/ui.lua` and `tests/release.lua`. |
| An ability selects correctly and a drag rolls back | Selection and movement have different requirements. Diagnose requested versus observed geometry and the controlling layout. Test a free composite, a list with allowed resizing, and layout-level reflow on a separately selected compatible grid. The exact Heroes Battlegrounds hierarchy and effective touch region remain unverified. |
| A second finger causes a jump or an extra undo entry | Freeze span, midpoint and current layout when the second contact joins. Both fingers share one transaction. Test inward and outward changes, either finger ending, scroll arbitration, recreation, and focus/cancel in `tests/input.lua`. |
| A decorative overlay wins a hit or captures touches | Inspect actual painted content and ancestor clipping. Decorative editor strokes, icons, masks and toasts are passive. An intentionally selected structural GUI can still be editable. Test overlap, picker preview and release cleanup separately. |
| Fading a group makes previously transparent surfaces visible | Keep the original transparency of each eligible surface and apply a bounded scope plan. Cover rollback, nested ownership and fully faded selections. Native composited pixels require a Studio comparison. |
| Reset leaves a stale selection outline, scope or active gesture | Complete the restore through history and clear transient feedback. Undo restores layout values without resurrecting stale selection. Check actual retained state and the completed notification in `tests/app.lua` and `tests/release.lua`. |
| Tiny targets and too many simultaneous panels obscure the canvas | Prefer one contextual inspector, secondary scrollable pages, clear dismissal and reachable controls. Short scope copy, adjacent active-tool fields and 44-unit targets are useful regressions on 640 × 360. |
| Icon geometry raises the idle object count | Native icon strokes add GUI descendants. V3.6 defers hidden workspace and selection-scope icons, reducing its idle count by 336 against eager mounting in the same fixture. Compare structural cost and native frame timing independently before further motion or icon changes. |

A later supplied screen recording shows a recognized whole Frost Burst with a reported parent-list position restriction. It also shows separate visual layers and a rollback while a different element is selected. The visible evidence distinguishes successful identification from a restricted edit. It does not identify the runtime hierarchy, prove the cause of the other rollback, or verify an effective touch region. Keep only the reproducible observations in repository documentation.

See [release evidence and historical measurements](VERIFICATION.md).

## Research decisions

[Reference design](REFERENCE-DESIGN.md) holds source URLs, exact checked revisions, licenses, implementation observations, and adoption trade-offs for WindUI, Rayfield Classic and Gen2, Fluent, Iris, Fusion, React Luau, and mobile visual editors. WindUI informed semantic roles and coherent control states. Rayfield informed feedback hierarchy and responsive slider grouping. Fluent informed compact reusable controls. The independent references informed composition, lifetime, and fit. The editor keeps a small native renderer and borrows interaction principles without depending on those libraries. Lucide is different. A pinned official glyph subset is included locally with its notices and checked generator. [Icon source and license](ICON-SYSTEM.md)

## Verification and maintenance

V3.6.0 passed 14 headless suites with 1,611 reported checks, 41 Lua syntax checks, and Luau compilation of 56 files. Both release paths matched a deterministic rebuild. Source-derived mocks reviewed 640 × 360 and 932 × 360 landscape, 393 × 852 portrait, 1024 × 768 tablet, and 1440 × 900 desktop. They exercised the owned fixture hierarchy and editor state, with approximations for typography and raster composition. Roblox Studio rendering, physical Android, live game compatibility and effective jump or joystick hit areas remain **Not Tested**. Protected targets and independently moving a layout-owned slot through its controlled position are **Unsupported**. Use the device protocol and current evidence record for the release in hand. [Verification record](VERIFICATION.md) · [Testing protocol](TESTING.md)

1. Read [repository instructions](../AGENTS.md) and the relevant architecture before changing behavior.
2. Reproduce the issue with plain logic, a shared mock or the controlled Studio fixture as appropriate. Note the operation, context and evidence.
3. Change maintained source, keep the existing boundaries, and run the affected assertions and broader regression suites.
4. Rebuild, check byte identity, and compile the maintained Lua with Luau. Use an authorized native run before claiming rendered or physical-device behavior.
5. Update the narrow technical document or verification record when evidence changes. Keep durable rationale and constraints here. Link to the reproducible check and retain earlier baselines.

From the repository root:

```sh
python3 -m pip install -r requirements-dev.txt
python3 tools/build.py
python3 tools/build.py --check
python3 tools/test.py
python3 tools/luau_check.py
```

For Axium development, the packager provides optional targets:

```sh
python3 tools/build.py --axium work/Axium.lua
python3 tools/build.py --showcase work/AxiumShowcase.client.lua
```
