# Heavenly Axis Second Brain handoff

Heavenly Axis is an Android-first Roblox HUD editor for accessible, compatible PlayerGui objects. It also supports mouse and keyboard. Axium is its reusable native UI library for component styling, icon rendering and motion. The editor owns selection, transforms, groups, profiles and recovery. V3.7.0 adds Arrange on the existing draft PR and uses Axium 0.2.0. V3.6.0 is the comparison baseline. [Project knowledge](PROJECT_KNOWLEDGE.md) · [Release history](CHANGELOG.md)

## Open the project locally

Open the checked-out repository folder in VS Code and start OpenAI Codex from that workspace. Use the repository root containing `AGENTS.md`, `src/`, and `tools/`. Run `git status --short --branch` and `git log -1 --oneline` to establish the active revision and local changes. Then read [repository instructions](../AGENTS.md). [Codex IDE documentation](https://developers.openai.com/codex/ide/)

Use these documents in this order:

1. [Project knowledge](PROJECT_KNOWLEDGE.md) records requirements, architecture boundaries, compatibility lessons, and current uncertainties.
2. [Architecture](ARCHITECTURE.md) describes module responsibilities, coordinates, identities, persistence, and configuration.
3. [Reference design](REFERENCE-DESIGN.md) and [icon sources](ICON-SYSTEM.md) point to prior research, licenses, and the native icon pipeline.
4. [Verification](VERIFICATION.md) records executed results and method limits. [Testing](TESTING.md) gives the procedure for a new result.

For a Second Brain vault, save an index note that points to these repository files and records the branch or commit you are resuming. Use the checked-out files as the editable sources so notes and code can change together. Retain the folder structure if you export a read-only snapshot. Keep configuration dumps, credentials, and private recordings outside a shared handoff.

## Verify and package

In a Python 3.12 environment, run from the repository root:

```sh
python3 -m pip install -r requirements-dev.txt
python3 tools/build.py
python3 tools/build.py --check
python3 tools/test.py
python3 tools/luau_check.py
```

The packager emits byte-identical `Source` and `dist/HeavenlyAxis.lua` with the source digest in the header. Source changes belong in `src/`. Use `python3 tools/build.py --axium work/Axium.lua` for the reusable ModuleScript and `python3 tools/build.py --showcase work/AxiumShowcase.client.lua` for the development LocalScript. [Build implementation](../tools/build.py)

The Linux checks cover logic, mock input, and packaging. For rendered UI and input delivery, load the owned fixture and generated editor into a Roblox Studio test place on a supported host. Record the version, viewport, device and exact outcome. Physical Android, native composition and functional input-region changes need separate evidence. [Studio procedure](TESTING.md#controlled-studio-fixture) · [Evidence and limits](VERIFICATION.md)

## Preserve on the next change

- Retain exact identity matching, V3 configuration compatibility, durable readback, and recovery. Keep editor settings independent of HUD state.
- Keep one gesture owner and one transaction for a canvas gesture, pinch, or applied arrangement. A preview leaves live properties untouched. Preserve capture, cancellation and cleanup behavior when changing a visual component.
- Test compact landscape first. Keep an editable canvas, labeled Lucide actions, reachable touch targets and separate primary and workspace controls.
- Use the smallest supported component and motion primitives. Measure object counts, connection counts and pointer work before broad optimization. Time real rendering in a real host.
- Support authorized PlayerGui editing through documented APIs and controlled fixtures. Keep clear capability messages when a property is layout-owned or a GUI is inaccessible.

## Open work to carry forward

- Independent ability movement and the requested six-finger layout in Heroes Battlegrounds remain unverified. The product can select a recognized whole ability while its movement is restricted. Compare the free, list, flex and grid fixtures, and record the supported operation at each level. A visual sub-target and an effective input target have separate outcomes. Start with the owned fixture and the [2 × 2 acceptance sequence](TESTING.md#complete-arrangement-workflow).
- Verify short landscape, notches, orientation changes, keyboard avoidance, direct rotation and opacity, plus loss of focus or recreation during a gesture on a native host.
- Establish native frame time and first-open cost after Axium integration. Re-run idle and reopen checks and confirm ownership cleanup when panels, dialogs and motion are replaced.

Codex can discover a repository-local reusable workflow under `.agents/skills/<name>/SKILL.md`, with `name` and `description` in YAML front matter. Keep a skill focused on repeatable procedures. Leave project decisions and version-specific evidence in the documents above. The repository handoff works with or without a separately installed skill. [Codex repository skills guidance](https://developers.openai.com/blog/skills-agents-sdk)

When you finish a change, add the reproducible finding to the document closest to it. Update this handoff only when the entry points, current state, durable constraints, or outstanding validation have materially changed.
