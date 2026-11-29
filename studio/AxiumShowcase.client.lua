-- Build this development-only LocalScript with tools/build.py --showcase PATH.
local Axium = require("axium/Axium")
local players, input = game:GetService("Players"), game:GetService("UserInputService")
local player = players.LocalPlayer
local playerGui = player and player:WaitForChild("PlayerGui", 10)
if not playerGui then return end

local previous = playerGui:FindFirstChild("AxiumShowcase")
if previous then previous:Destroy() end

local ax = Axium.new({
    services = {GuiService = game:GetService("GuiService"), TweenService = game:GetService("TweenService")},
    onError = warn,
})
local scope = Axium.Scope.new(warn)
local make = Axium.make
local c = Axium.Theme.colors

local screen = make("ScreenGui", {Name = "AxiumShowcase", ResetOnSpawn = false,
    ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, playerGui)
local root = make("Frame", {Name = "SafeCanvas", Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = c.field, BorderSizePixel = 0}, screen)

local panel = ax:panel(root, {outline = true, props = {Name = "ShowcasePanel", AnchorPoint = Vector2.new(.5, .5),
    Position = UDim2.fromScale(.5, .5), Size = UDim2.fromScale(.95, .92), Active = true}})
make("UISizeConstraint", {MaxSize = Vector2.new(660, 560)}, panel)

local function at(x, y, width, height)
    return {Position = UDim2.fromOffset(x, y), Size = UDim2.new(width or 1, width and 0 or -2 * x, 0, height)}
end

local grip = ax:button(panel, {text = "Axium " .. Axium.VERSION .. "  /  Drag panel", icon = "grip",
    props = at(12, 8, nil, 44)})

local scroll = ax:scroll(panel, {props = {Name = "Controls", Position = UDim2.fromOffset(12, 106),
    Size = UDim2.new(1, -24, 1, -118), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
}})
local content = make("Frame", {Size = UDim2.new(1, -5, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1}, scroll)
local flow = ax:flow(content, {Padding = UDim.new(0, 7)})

local themePage = make("Frame", {Name = "Theme", Position = scroll.Position, Size = scroll.Size,
    BackgroundTransparency = 1, Visible = false}, panel)
ax:segments(panel, {props = at(12, 57, nil, 44), selection = "controls",
    items = {{key = "controls", label = "Controls", icon = "sliders-horizontal"},
        {key = "theme", label = "Theme", icon = "droplet"}},
    onChanged = function(key)
        scroll.Visible, themePage.Visible = key == "controls", key == "theme"
    end})

local toast = Axium.Toast.new(root, ax.services, {
    motion = ax.motion,
    toLocal = function(x, y, parent) return x - parent.AbsolutePosition.X, y - parent.AbsolutePosition.Y end,
})
scope:add(function() toast:destroy() end)
local function notify(title, text, kind)
    local origin, size = root.AbsolutePosition, root.AbsoluteSize
    toast:layout({x = origin.X + 8, y = origin.Y + 8, w = size.X - 16, h = size.Y - 16})
    toast:show(text, {title = title, kind = kind})
end

ax:button(content, {text = "Confirm action", variant = "primary", icon = "check", pressFeedback = true,
    props = {LayoutOrder = 1}, onActivated = function()
        ax:dialog(root, {title = "Confirm action", text = "This sample reports its result in a passive toast.",
            confirmText = "Confirm", onConfirm = function() notify("Confirmed", "Axium completed the sample action.", "success") end})
    end})
ax:button(content, {text = "Disabled action", icon = "lock", enabled = false, props = {LayoutOrder = 2}})
ax:button(content, {text = "Show error feedback", icon = "triangle-alert", props = {LayoutOrder = 3},
    onActivated = function() notify("Unable to continue", "Try again when the sample is ready.", "error") end})
ax:toggle(content, {text = "Reduce motion", style = "switch", props = {LayoutOrder = 4}, onChanged = function(value)
    ax.motion:setReduced(value)
end})
local value = ax:label(content, {text = "Size 50%", props = {LayoutOrder = 5}})
local slider = ax:slider(content, {fraction = .5, props = {LayoutOrder = 6}})
ax:field(content, {placeholder = "Try a long label", text = "", props = {LayoutOrder = 7},
    onCommit = function(text) notify("Field updated", text == "" and "The field is empty." or text, "info") end})
local branchChild
ax:button(content, {text = "Show nested actions", icon = "layers", props = {LayoutOrder = 8},
    onActivated = function()
        branchChild.Visible = not branchChild.Visible
    end})
branchChild = ax:button(content, {text = "Nested action", icon = "arrow-right", props = {LayoutOrder = 9, Visible = false},
    onActivated = function() notify("Branch action", "The nested action shares the same button component.", "info") end})
local choice, options
choice = ax:button(content, {text = "Spacing · Regular", icon = "chevron-down", props = {LayoutOrder = 10},
    onActivated = function() options.object.Visible = not options.object.Visible end})
options = ax:segments(content, {props = {LayoutOrder = 11, Visible = false}, selection = "Regular",
    items = {{key = "Regular", label = "Regular"}, {key = "Relaxed", label = "Relaxed"}},
    onChanged = function(key)
        choice.Text, options.object.Visible = "Spacing · " .. key, false
        flow.Padding = UDim.new(0, key == "Relaxed" and 12 or 7)
    end})
ax:stepper(content, {label = "Example columns", value = 2, minimum = 1, maximum = 4, props = {LayoutOrder = 12},
    onChanged = function(count) notify("Columns updated", tostring(count) .. " columns selected.", "info") end})
ax:label(content, {text = "A long wrapping label at the end of a scrollable panel.",
    props = {LayoutOrder = 13, Size = UDim2.new(1, -8, 0, 48), TextWrapped = true}})

for index, name in ipairs({"surface", "raised", "selected", "cyan", "danger"}) do
    ax:label(themePage, {text = name, props = at(12, 3 + (index - 1) * 36, .5, 34)})
    local swatch = ax:panel(themePage, {props = {BackgroundColor3 = c[name],
        Position = UDim2.new(.62, 0, 0, 8 + (index - 1) * 36), Size = UDim2.new(.32, 0, 0, 24)}})
    swatch.Name = "Swatch_" .. name
end

-- Showcase owns its laboratory gestures. The editor uses its existing input owner.
local held, kind, start, panelStart, scrollWasEnabled
local function primary(pointer)
    return pointer.UserInputType == Enum.UserInputType.Touch or pointer.UserInputType == Enum.UserInputType.MouseButton1
end
local function updateSlider(pointer)
    local fraction = slider:fractionAt(pointer.Position.X)
    slider:setFraction(fraction)
    value.Text = string.format("Size %d%%", math.floor(fraction * 100 + .5))
end
local function finish()
    if kind == "slider" then scroll.ScrollingEnabled = scrollWasEnabled end
    held, kind = nil, nil
end
scope:add(grip.InputBegan:Connect(function(pointer)
    if held or not primary(pointer) then return end
    held, kind, start = pointer, "panel", pointer.Position
    panelStart = panel.AbsolutePosition - root.AbsolutePosition
end))
scope:add(slider.object.InputBegan:Connect(function(pointer)
    if held or not primary(pointer) then return end
    held, kind, start = pointer, "pending", pointer.Position
end))
scope:add(input.InputChanged:Connect(function(pointer)
    if not held or (pointer ~= held and not (held.UserInputType == Enum.UserInputType.MouseButton1
        and pointer.UserInputType == Enum.UserInputType.MouseMovement)) then return end
    local delta = pointer.Position - start
    if kind == "pending" and math.max(math.abs(delta.X), math.abs(delta.Y)) >= 6 then
        if math.abs(delta.X) <= math.abs(delta.Y) then kind = "scroll"
        else
            kind, scrollWasEnabled = "slider", scroll.ScrollingEnabled
            scroll.ScrollingEnabled = false
        end
    end
    if kind == "panel" then
        local bounds = Axium.Layout.clampRect({x = panelStart.X + delta.X, y = panelStart.Y + delta.Y,
            w = panel.AbsoluteSize.X, h = panel.AbsoluteSize.Y},
            {x = 0, y = 0, w = root.AbsoluteSize.X, h = root.AbsoluteSize.Y})
        panel.AnchorPoint = Vector2.new(0, 0)
        panel.Position = UDim2.fromOffset(bounds.x, bounds.y)
    elseif kind == "slider" then updateSlider(pointer) end
end))
scope:add(input.InputEnded:Connect(function(pointer)
    if pointer ~= held then return end
    if kind == "pending" and pointer.UserInputState ~= Enum.UserInputState.Cancel then updateSlider(pointer) end
    finish()
end))
scope:add(input.WindowFocusReleased:Connect(finish))
scope:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
    finish()
    panel.AnchorPoint, panel.Position = Vector2.new(.5, .5), UDim2.fromScale(.5, .5)
end))
if screen.Destroying then
    scope:add(screen.Destroying:Connect(function()
        scope:destroy()
        ax:destroy()
    end))
end
return screen
