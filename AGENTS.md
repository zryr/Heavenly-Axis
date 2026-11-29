# Heavenly Axis repository guidance

Heavenly Axis is an Android-first Roblox HUD editor for compatible PlayerGui objects, with mouse and keyboard support. Axium is the reusable native UI layer. Start with [project knowledge](docs/PROJECT_KNOWLEDGE.md), then read the architecture, source and verification for your change.

## Work in the right layer

- Edit maintained Lua in `src/` and controlled fixture code in `studio/`. `Source` and `dist/HeavenlyAxis.lua` are generated and byte-identical. Use the packager for changes to both.
- Keep Axium components and motion independent of the editor, the live HUD, and persistence. The editor owns selection, operation eligibility, gesture transactions, and saved data.
- Use documented Roblox client APIs on accessible PlayerGui objects. Exercise changes in Studio fixtures and experiences you own or have permission to modify. Treat inaccessible or layout-owned operations as compatibility limits. Preserve the host layout, scripts and input behavior.
- Preserve the V3 configuration contract, exact identity matching, existing checkpoints and recovery. New format behavior needs validation, backward-read coverage and an explicit decision about downgrade compatibility.
- Keep arrangement previews read-only. Arrange complete controls atomically. For a layout-managed bar, require explicit selection of the owner and verify the resulting membership and bounds before committing the layout change.

## UI and performance

Start with short Android landscape, then check portrait, tablet and desktop. Keep the playable canvas visible. Use shared tokens, labeled Lucide actions and separate touch targets of at least 44 UI units where practical. Keep secondary workflows in the workspace. Account for safe insets and the software keyboard.

Input has a single gesture owner. A pinch or drag uses immutable start geometry and commits once. A cancel releases capture and restores the original state. UI treatments stay passive over the HUD. Respect reduced motion and dispose of each component's connections and owned animations.

Keep scans, list rebuilding, allocations, persistence, and diagnostics out of pointer updates. Profile representative cold, idle, gesture and reopen paths before adding ongoing work. Tie changes to repeatable measurements and report native frame time only from native measurements.

## Build and verify

From the repository root, with the development dependencies installed:

```sh
python3 tools/build.py
python3 tools/build.py --check
python3 tools/test.py
python3 tools/luau_check.py
```

See [development dependencies and test setup](docs/TESTING.md#automated-checks). For docs-only changes, verify that links and commands resolve. For runtime changes, run affected assertions, the full checks above, and the applicable Studio or device procedure. Report the environment and observed result. Mock geometry, Luau checks and native interaction are separate results.

Use public primary research with pinned revisions and licensing. Preserve attribution for imported assets. Consult [reference design](docs/REFERENCE-DESIGN.md) and [icon sources](docs/ICON-SYSTEM.md). Record durable conclusions in project knowledge and update the narrow reference and [verification record](docs/VERIFICATION.md) when behavior or evidence changes. The [portable handoff](docs/SECOND_BRAIN_HANDOFF.md) is the entry point for a new local Codex session.
