-- Standalone native Roblox UI components. The host owns app state and canvas gestures.
local Theme = require("axium/Theme")
local Icon = require("axium/Icon")
local Scope = require("axium/Scope")
local Native = require("axium/Native")
local Motion = require("axium/Motion")
local Layout = require("axium/Layout")
local Controls = require("axium/Controls")
local Toast = require("axium/Toast")

local Axium = {Theme = Theme, Icon = Icon, Scope = Scope, Motion = Motion,
    Layout = Layout, Toast = Toast, make = Native.make }
Axium.VERSION = "0.2.0"
local Context = {}
Context.__index = Context

function Axium.new(options)
    options = options or {}
    local self = setmetatable({theme = Theme.new(options.theme), onError = options.onError,
        services = options.services or {}, owners = Scope.new(options.onError), ownsMotion = options.motion == nil}, Context)
    self.motion = options.motion or Motion.new(self.services, {reduced = options.reducedMotion, onError = options.onError})
    return self
end

function Context:scope()
    local scope = Scope.new(self.onError)
    self.owners:add(scope, scope)
    scope:add(function() self.owners:remove(scope, true) end)
    return scope
end

function Context:button(parent, options)
    return Controls.button(self, parent, options)
end

function Context:field(parent, options)
    return Controls.field(self, parent, options)
end

function Context:slider(parent, options)
    return Controls.slider(self, parent, options)
end

function Context:label(parent, options)
    options = options or {}
    local theme = self.theme
    return Native.make("TextLabel", Native.with({Name = "Label", Text = options.text or "", BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 28), TextColor3 = theme.colors.text, TextSize = theme.text.body, Font = theme.font.body,
        TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left}, options.props), parent)
end

function Context:panel(parent, options)
    options = options or {}
    local theme = self.theme
    local object = Native.make("Frame", Native.with({Name = "Panel", BackgroundColor3 = theme.colors.surface,
        BackgroundTransparency = .04, BorderSizePixel = 0}, options.props), parent)
    Theme.round(object, options.radius or theme.radius.surface)
    if options.outline ~= false then Theme.stroke(object, theme.colors.border, options.thickness or 1, options.strokeTransparency or .48) end
    return object
end

function Context:scroll(parent, options)
    options = options or {}
    return Native.make("ScrollingFrame", Native.with({Name = "Scroll", BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = self.theme.colors.border,
        Active = true, ScrollingEnabled = true, ClipsDescendants = true}, options.props), parent)
end

function Context:flow(parent, options)
    options = options or {}
    return Native.make("UIListLayout", Native.with({SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, self.theme.space.small)}, options), parent)
end

function Context:toggle(parent, options)
    local control, object
    local value = options.value == true
    local switch = options.style == "switch"
    local function caption()
        if switch then return options.text or "Toggle" end
        return (options.text or "Toggle") .. (value and "  On" or "  Off")
    end
    object, control = self:button(parent, {text = caption(), selected = not switch and value, props = options.props, scope = options.scope,
        icon = options.icon, enabled = options.enabled, connect = options.connect, onActivated = function()
            if not options.canChange or options.canChange() then control:setValue(not value, true) end
        end})
    local track, thumb, motion, colors
    if switch then
        motion, colors = self.motion, self.theme.colors
        object.TextXAlignment = Enum.TextXAlignment.Left
        Native.make("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 58)}, object)
        track = Native.make("Frame", {Name = "SwitchTrack", BackgroundColor3 = value and colors.control or colors.field,
            BorderSizePixel = 0, Position = UDim2.new(1, -9, .5, 0), AnchorPoint = Vector2.new(1, .5), Size = UDim2.fromOffset(42, 22)}, object)
        Theme.round(track, 11)
        thumb = Native.make("Frame", {Name = "SwitchThumb", BackgroundColor3 = value and colors.cyan or colors.muted,
            BorderSizePixel = 0, AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(value and .74 or .26, .5),
            Size = UDim2.fromOffset(14, 14)}, track)
        Theme.round(thumb, 7)
        control.track, control.thumb = track, thumb
        control.scope:add(function()
            motion:cancel(track)
            motion:cancel(thumb)
        end)
    end
    function control:value() return value end
    function control:setValue(selected, notify, animate)
        selected = selected == true
        if self.dead or value == selected then return end
        value = selected
        object.Text = caption()
        if switch then
            local update = animate == false and motion.snap or motion.play
            update(motion, track, "switch", {BackgroundColor3 = value and colors.control or colors.field})
            update(motion, thumb, "switch", {Position = UDim2.fromScale(value and .74 or .26, .5),
                BackgroundColor3 = value and colors.cyan or colors.muted})
        else self:setSelected(value, animate) end
        if notify and options.onChanged then options.onChanged(value) end
    end
    return object, control
end

function Context:segments(parent, options)
    local items = options.items
    assert(type(items) == "table" and #items > 0, "Axium segments require choices")
    local scope = self:scope()
    local theme = self.theme
    local row = self:panel(parent, {outline = false, radius = theme.radius.control,
        props = Native.with({Name = "Segments", BackgroundColor3 = theme.colors.field,
            Size = UDim2.new(1, 0, 0, theme.touch.minimum), BackgroundTransparency = 0}, options.props)})
    scope:add(row)
    local result = {object = row, buttons = {}, selection = nil}
    function result:setSelection(key, notify, animate)
        local button = self.buttons[key]
        if not button or key == self.selection then return false end
        local previous = self.buttons[self.selection]
        self.selection = key
        if previous then previous:setSelected(false, animate) end
        button:setSelected(true, animate)
        if notify and options.onChanged then options.onChanged(key) end
        return true
    end
    function result:destroy() scope:destroy() end
    local fraction = 1 / #items
    for index, item in ipairs(items) do
        local key = item.key or index
        assert(not result.buttons[key], "Axium segment keys must be unique")
        local _, button = self:button(row, {text = item.label or tostring(key), icon = item.icon, scope = scope, variant = "quiet",
            enabled = item.enabled, props = {Position = UDim2.fromScale((index - 1) * fraction, 0), Size = UDim2.fromScale(fraction, 1)},
            onActivated = function()
                if not options.canSelect or options.canSelect(key) then result:setSelection(key, true) end
            end})
        result.buttons[key] = button
    end
    result:setSelection(options.selection or items[1].key or 1, false, false)
    return result
end

function Context:stepper(parent, options)
    options = options or {}
    local theme = self.theme
    local scope = options.scope or self:scope()
    local width, height = theme.touch.minimum, theme.touch.minimum
    local row = self:panel(parent, {outline = false, radius = theme.radius.control,
        props = Native.with({Name = "Stepper", BackgroundColor3 = theme.colors.field,
            BackgroundTransparency = 0, Size = UDim2.new(1, 0, 0, height)}, options.props)})
    scope:add(row)
    local value = self:label(row, {props = {Name = "Value", Font = theme.font.strong,
        TextSize = theme.text.control, TextXAlignment = Enum.TextXAlignment.Center,
        Position = UDim2.fromOffset(width, options.label and 18 or 0),
        Size = UDim2.new(1, -2 * width, 0, options.label and 23 or height)}})
    if options.label then
        self:label(row, {text = options.label, props = {Name = "Caption", TextColor3 = theme.colors.muted,
            TextXAlignment = Enum.TextXAlignment.Center, TextSize = theme.text.caption,
            Position = UDim2.fromOffset(width, 3), Size = UDim2.new(1, -2 * width, 0, 16)}})
    end
    local minimum, maximum, step = options.minimum or 0, options.maximum or 100, options.step or 1
    local result = {object = row, display = value, enabled = options.enabled ~= false}
    local function updateButtons()
        result.decrease:setEnabled(result.enabled and result.value > minimum)
        result.increase:setEnabled(result.enabled and result.value < maximum)
    end
    function result:setEnabled(enabled)
        self.enabled = enabled ~= false
        updateButtons()
    end
    function result:setValue(nextValue, notify)
        if type(nextValue) ~= "number" or nextValue ~= nextValue then return false end
        nextValue = math.max(minimum, math.min(maximum, nextValue))
        local changed = nextValue ~= self.value
        self.value = nextValue
        value.Text = options.format and options.format(nextValue) or tostring(nextValue)
        updateButtons()
        if changed and notify and options.onChanged then options.onChanged(nextValue) end
        return changed
    end
    function result:destroy()
        if not options.scope then scope:destroy(); return end
        self.decrease:destroy()
        self.increase:destroy()
        row:Destroy()
    end
    local function change(direction)
        if not options.canChange or options.canChange() then result:setValue(result.value + direction * step, true) end
    end
    local _, decrease = self:button(row, {text = "−", icon = "minus", iconOptions = {centered = true}, scope = scope,
        pressFeedback = true,
        props = {Name = "Decrease", TextTransparency = Icon.has("minus") and 1 or 0,
            Size = UDim2.fromOffset(width, height)}, onActivated = function() change(-1) end})
    local _, increase = self:button(row, {text = "+", icon = "plus", iconOptions = {centered = true}, scope = scope,
        pressFeedback = true,
        props = {Name = "Increase", TextTransparency = Icon.has("plus") and 1 or 0,
            Position = UDim2.new(1, -width, 0, 0), Size = UDim2.fromOffset(width, height)}, onActivated = function() change(1) end})
    result.decrease, result.increase = decrease, increase
    result:setValue(options.value or minimum)
    return result
end

function Context:dialog(parent, options)
    local theme, scope = self.theme, self:scope()
    local overlay = Native.make("Frame", Native.with({Name = "DialogOverlay", Size = UDim2.fromScale(1, 1), Active = true,
        BackgroundColor3 = theme.colors.scrim, BackgroundTransparency = .3, BorderSizePixel = 0, ZIndex = 70}, options.modalProps), parent)
    scope:add(overlay)
    local panel = self:panel(overlay, {radius = theme.radius.dialog, props = Native.with({Name = "Dialog",
        Size = UDim2.new(.9, 0, 0, 190), AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5),
        BackgroundTransparency = 0}, options.panelProps)})
    Native.make("UISizeConstraint", {MaxSize = Vector2.new(432, 300)}, panel)
    self:label(panel, {text = options.title or "Confirm", props = {Position = UDim2.fromOffset(16, 10),
        Size = UDim2.new(1, -32, 0, 29), Font = theme.font.strong, TextSize = theme.text.title}})
    local body = self:scroll(panel, {props = {Position = UDim2.fromOffset(16, 45), Size = UDim2.new(1, -32, 1, -109),
        CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y}})
    self:label(body, {text = options.text or "", props = {TextColor3 = theme.colors.muted,
        AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, -5, 0, 40)}})
    local dialog = {object = overlay, panel = panel, closed = false}
    function dialog:close()
        if self.closed then return false end
        self.closed = true
        scope:destroy()
        return true
    end
    dialog.destroy = dialog.close
    local motion = self.motion
    local scale = Native.make("UIScale", {Scale = .97}, panel)
    scope:add(function() motion:cancel(scale) end)
    dialog.confirmButton = self:button(panel, {text = options.confirmText or "Confirm", variant = "primary", scope = scope,
        props = {Position = UDim2.new(.5, 0, 1, -54), Size = UDim2.new(.5, -14, 0, theme.touch.minimum)},
        onActivated = function()
            if dialog:close() and options.onConfirm then options.onConfirm() end
        end})
    dialog.cancelButton = self:button(panel, {text = options.cancelText or "Cancel", variant = "quiet", scope = scope,
        props = {Position = UDim2.new(0, 14, 1, -54), Size = UDim2.new(.5, -18, 0, theme.touch.minimum)},
        onActivated = function()
            if dialog:close() and options.onCancel then options.onCancel() end
        end})
    motion:play(scale, "dialog", {Scale = 1}, {duration = theme.motion.dialog})
    return dialog
end

function Context:destroy()
    self.owners:destroy()
    if self.ownsMotion then self.motion:destroy() end
end

return Axium
