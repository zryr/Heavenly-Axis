local Roblox = require("support/Roblox")
local mock = Roblox.new(640, 360)
local Axium = require("axium/Axium")
local checks = 0
local function check(value, message) checks = checks + 1; assert(value, message) end

local parent = Instance.new("Frame")
parent.Size, parent.Parent = UDim2.fromOffset(440, 320), mock.playerGui
local accent = Color3.fromRGB(185, 241, 243)
local ax = Axium.new({services = mock.services, theme = Axium.Theme.new({colors = {cyan = accent}}),
    onError = error})
local act = 0
local panel = ax:panel(parent, {props = {Size = UDim2.fromScale(1, 1)}})
local button, buttonState = ax:button(panel, {text = "Save", icon = "save", variant = "primary",
    onActivated = function() act = act + 1 end})
check(Axium.VERSION == "0.2.0" and button.BackgroundColor3 == accent and button.AbsoluteSize.Y == 44,
    "custom theme applies to a native touch-size control")
check(Axium.Theme.colors.cyan ~= accent and buttonState.icon and not buttonState.icon.Active,
    "theme overrides are isolated and Lucide decorations are passive")
button.Activated:Fire()
buttonState:setEnabled(false)
button.Activated:Fire()
check(act == 1 and button.Interactable == false, "disabled controls suppress actions and native hit state")
buttonState:setIcon("missing-demo-glyph")
check(not buttonState.icon and button.Text == "Save", "unavailable icon keeps the action's visible label")
buttonState:setEnabled(true)

local fieldValue
local box, field = ax:field(panel, {text = "Existing", onCommit = function(value) fieldValue = value end})
box:CaptureFocus()
box.Focused:Fire()
box.Text = "Editing"
check(not field:sync("Remote") and box.Text == "Editing", "a focused input keeps the user's draft")
box:ReleaseFocus()
box.FocusLost:Fire(true)
check(fieldValue == "Editing" and field:sync("Restored") and box.Text == "Restored",
    "blur commits input once and later state sync updates it")

local slider = ax:slider(panel, {fraction = .25})
local beforeButtons = mock.activeConnections
slider:setFraction(.75)
check(slider.fill.Size.X.Scale == .75 and slider.thumb.Position.X.Scale == .75
    and slider:fractionAt(80, 20, 80, 20) == .5 and mock.activeConnections == beforeButtons,
    "slider position updates immediately and host can account for a thumb-grab offset")
local safe = {x = 10, y = 20, w = 315, h = 175}
local fit = Axium.Layout.clampRect({x = -20, y = 280, w = 150, h = 60}, safe)
check(fit.x == 10 and fit.y == 135 and Axium.Layout.dockRect(fit, safe, "right").x == 175,
    "floating layout clamps a panel and docks it within the host safe area")

local toggled, selection
local toggle, state = ax:toggle(panel, {text = "Reduced", onChanged = function(value) toggled = value end})
toggle.Activated:Fire()
check(state:value() and toggled, "toggle owns its state and dispatches a single change")
local segment = ax:segments(panel, {items = {{key = "base", label = "Base"}, {key = "tools", label = "Tools"}},
    onChanged = function(key) selection = key end})
segment.buttons.tools.object.Activated:Fire()
check(selection == "tools" and segment.selection == "tools" and segment.buttons.tools.selected,
    "segments update selection and expose one action")
local spacing, acceptSteps = nil, true
local stepper = ax:stepper(panel, {label = "Gap", value = 8, step = 2, minimum = 6, maximum = 10,
    format = function(value) return value .. " px" end,
    canChange = function() return acceptSteps end, onChanged = function(value) spacing = value end})
stepper.increase.object.Activated:Fire()
check(spacing == 10 and stepper.display.Text == "10 px" and not stepper.increase.enabled
    and stepper.decrease.object.AbsoluteSize.X == 44, "stepper changes through a labeled touch-size control and clamps at its bound")
acceptSteps = false
stepper.decrease.object.Activated:Fire()
check(stepper.value == 10, "a host can prevent another step while committing its edit")
stepper:setValue(0)
check(stepper.value == 6 and spacing == 10 and not stepper.decrease.enabled, "a controlled value clamps without issuing a duplicate host callback")
stepper:destroy()
check(stepper.object.Destroyed, "stepper destruction releases its surface and resources")
local confirmed = false
local dialog = ax:dialog(parent, {title = "Confirm", text = "Sample action",
    onConfirm = function() confirmed = true end})
dialog.confirmButton.Activated:Fire()
check(confirmed and dialog.closed and dialog.object.Destroyed and not dialog:close(),
    "dialog accepts once and cleans its owned view")

local originalConnections = mock.activeConnections
local motionServices = {GuiService = {}}
local tweens = {}
TweenInfo = {new = function(...) return {...} end}
motionServices.TweenService = {Create = function(_, object, _, goals)
    local tween = {Completed = mock.signal()}
    function tween:Play() self.played = true end
    function tween:Cancel() self.cancelled = true end
    function tween:Destroy() self.destroyed = true end
    function tween:finish()
        for property, value in pairs(goals) do object[property] = value end
        self.Completed:Fire(Enum.PlaybackState.Completed)
    end
    tweens[#tweens + 1] = tween
    return tween
end}
local motion = Axium.Motion.new(motionServices, {onError = error})
local completions = 0
local function complete() completions = completions + 1 end
local first = motion:play(button, "hover", {BackgroundTransparency = .22}, nil, complete)
local second = motion:play(button, "hover", {BackgroundTransparency = .33}, nil, complete)
check(first.cancelled and first.destroyed and second.played and mock.activeConnections == originalConnections + 1,
    "a motion channel replaces its previous tween and disconnects its completion listener")
first.Completed:Fire(Enum.PlaybackState.Completed)
second:finish()
check(completions == 1 and button.BackgroundTransparency == .33 and next(motion.active) == nil,
    "obsolete animation callbacks cannot interrupt the settled state")
local pending = motion:play(button, "hover", {BackgroundTransparency = .47}, nil, complete)
motion:setReduced(true)
check(pending.cancelled and completions == 2 and button.BackgroundTransparency == .47 and next(motion.active) == nil,
    "enabling reduced motion immediately settles active transitions")
motionServices.GuiService.ReducedMotionEnabled = true
motion:setReduced(false)
check(not motion:play(button, "hover", {BackgroundTransparency = .51}) and button.BackgroundTransparency == .51,
    "the native reduced-motion preference also uses immediate values")
motion:destroy()
local scope = Axium.Scope.new(error)
local disposals = {}
scope:add(function() disposals[#disposals + 1] = "old" end, "slot")
scope:add(function() disposals[#disposals + 1] = "new" end, "slot")
scope:add(function() disposals[#disposals + 1] = "last" end)
scope:destroy()
scope:destroy()
check(table.concat(disposals, ",") == "old,last,new", "replacement and reverse-order cleanup dispose each resource once")
ax:destroy()
panel:Destroy()
check(mock.activeConnections == 0 and button.Destroyed and slider.object.Destroyed, "context teardown releases every component connection")
return checks
