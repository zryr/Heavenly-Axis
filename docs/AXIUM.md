# Axium 0.2.0

Axium builds themed native Roblox controls. Heavenly Axis uses it for editor presentation, dialogs, passive feedback, and tutorial chrome. The library takes a parent, services, state, and callbacks. A host can use it without creating the editor or loading a HUD, profile, or history.

## Build and run

From the repository root:

```sh
python3 tools/build.py --axium work/Axium.lua
python3 tools/build.py --showcase work/AxiumShowcase.client.lua
python3 tools/build.py --check --axium work/Axium.lua
python3 tools/build.py --check --showcase work/AxiumShowcase.client.lua
```

For another project, paste the first file into a ModuleScript named `Axium`. For the showcase, paste the second file into a LocalScript under `StarterPlayerScripts` in an owned test place and press Play. The demo includes controls and theme tabs, a draggable panel, slider and scroll arbitration, a toggle, fields, disclosure, a mode menu, a stepper, a dialog, feedback, and disabled states. Use Studio Device Simulator in short landscape and portrait, then test mouse input on desktop.

[Source-derived showcase preview](axium-showcase-v0.2.png)

The main build embeds Axium with Heavenly Axis in the existing single-script release. The showcase is built from a distinct entry point and excluded from the production script. Both library and showcase generation use the same deterministic module packager.

## A panel with one action

```lua
local Axium = require(script.Parent:WaitForChild("Axium"))
local ax = Axium.new({
    services = {
        GuiService = game:GetService("GuiService"),
        TweenService = game:GetService("TweenService"),
    },
    theme = Axium.Theme.new({colors = {cyan = Color3.fromRGB(132, 230, 240)}}),
})

local panel = ax:panel(script.Parent, {
    outline = true,
    props = {Size = UDim2.fromOffset(256, 112)},
})
ax:button(panel, {
    text = "Save layout",
    icon = "save",
    variant = "primary",
    pressFeedback = true,
    onActivated = function()
        print("Save requested")
    end,
})

panel.Destroying:Connect(function()
    ax:destroy()
end)
```

## Components and ownership

| API | Purpose |
| --- | --- |
| `Axium.Theme.new(overrides)` | Create a per-context theme from default color, type, size, radius, spacing, touch and motion tokens. |
| `Axium.new(options)` | Construct a component context with services, theme, optional reduced motion and an error handler. |
| `ax:panel`, `ax:label` | Create surfaces and text. The caller or parent owns the resulting Roblox instances. |
| `ax:button`, `ax:field`, `ax:toggle` | Create interactive components with state controllers and owned subscriptions. Buttons keep meaningful text with an optional icon. |
| `ax:slider`, `ax:segments` | Compose a controlled slider and selection strip. The slider returns its hit target, track, fill, thumb, and coordinate-to-fraction helper. |
| `ax:stepper` | Create a labeled numeric control with touch-size buttons, a bounded value, formatting and one change callback. Use `setValue(value)` for host synchronization and `canChange` to pause input during an edit. |
| `ax:dialog`, `Axium.Toast.new` | Display modal or passive feedback. Set callbacks and close or destroy the controller when its owning view ends. |
| `Axium.Icon.mount`, `Axium.Icon.setColor` | Draw a pinned Lucide glyph from local native geometry. A missing optional glyph leaves the action label available. |
| `Axium.Layout`, `Axium.Scope` | Compute clamped bounds and slider fractions. Own resources and release them in reverse construction order. |
| `ax.motion` | Play or cancel a channel on a target. A later transition replaces the previous one on the same channel. Reduced motion applies its final value immediately. |

Components take a `props` table for native sizing, positioning, and layout order. Use controllers for state changes so pressed, selected, and disabled presentation stays coherent. For a dynamic view, destroy its controllers or register their cleanup in an Axium scope. Destroy the context when its screen ends. Parent destruction handles native children.

Axium draws tracks, knobs, panels, and state feedback. The host owns pointer identity, horizontal-versus-vertical arbitration, and high-frequency geometry. Heavenly Axis uses a single Input owner for the canvas and editing panels. Those paths update directly. Discrete state feedback uses short, replaceable TweenService transitions. [Source research](REFERENCE-DESIGN.md) · [Lucide source and license](ICON-SYSTEM.md)

## Development boundary

`src/axium/` contains the native controls, theme, motion, lifecycle, layout, icon data, and feedback components. The packager checks the Axium dependency boundary. Editor-specific selection, compatibility, and save decisions belong in the Heavenly Axis modules. Use the targeted Axium tests and the full release regression before changing shared behavior.
