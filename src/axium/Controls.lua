local Native = require("axium/Native")
local Theme = require("axium/Theme")
local Icon = require("axium/Icon")
local Scope = require("axium/Scope")
local Layout = require("axium/Layout")

local Controls = {}
local Base = {}
local Button = setmetatable({}, {__index = Base})
Button.__index = Button
local Field = setmetatable({}, {__index = Base})
Field.__index = Field
local Slider = setmetatable({}, {__index = Base})
Slider.__index = Slider

function Base:_connect(signal, callback, key)
    if not signal then return end
    local function run(...)
        if self.dead then return end
        if self.connect then return callback(...) end
        local ok, problem = pcall(callback, ...)
        if not ok and self.context.onError then self.context.onError(problem) end
    end
    local connection = self.connect and self.connect(signal, run) or signal:Connect(run)
    self.scope:add(connection, key)
end

function Base:_dispose(keepObject)
    if self.dead then return end
    self.dead = true
    self.context.owners:remove(self, true)
    self.scope:destroy()
    if self.scale then self.context.motion:cancel(self.scale) end
    self.context.motion:cancel(self.object)
    if not keepObject then self.object:Destroy() end
end

function Base:destroy()
    self:_dispose(false)
end

local function controller(class, context, object, options)
    local self = setmetatable({context = context, object = object, connect = options.connect,
        scope = Scope.new(context.onError), enabled = true}, class)
    local owner = options.scope or (not options.connect and context.owners)
    if owner then
        owner:add(function() self:destroy() end, self)
        self:_connect(Native.signal(object, "Destroying"), function()
            owner:remove(self, true)
            self:_dispose(true)
        end)
        if owner ~= context.owners then
            self.scope:add(function() owner:remove(self, true) end)
        end
    end
    return self
end

local function name(text, fallback)
    local safe = tostring(text or ""):gsub("[^%w]", "")
    return safe ~= "" and safe or fallback
end

local function variantColors(theme, variant)
    local c = theme.colors
    if variant == "primary" then return c.cyan, c.ink, 0 end
    if variant == "quiet" then return c.raised, c.text, 1 end
    if variant == "danger" then return c.raised, c.danger, 0 end
    return c.raised, c.text, 0
end

function Button:tintIcon()
    local color = self.object.TextColor3
    if self.icon and self.icon.BackgroundColor3 ~= color then Icon.setColor(self.icon, color) end
end

function Button:setIcon(iconName, size, options)
    if self.dead then return end
    options = options or {}
    if self.icon then self.icon:Destroy(); self.icon = nil end
    local object, theme = self.object, self.context.theme
    object.TextYAlignment, object.TextSize = self.textAlignment, self.textSize
    if self.iconPadding then self.iconPadding:Destroy(); self.iconPadding = nil end
    if not Icon.has(iconName) then return end
    local centered = options.centered == true
    self.icon = Icon.mount(object, iconName, {size = size or 17, color = object.TextColor3,
        position = options.position or (centered and UDim2.fromScale(.5, .5) or UDim2.new(.5, 0, 0, 6)),
        anchor = options.anchor or Vector2.new(.5, centered and .5 or 0)})
    if self.icon and not centered and object.Text ~= "" then
        object.TextYAlignment, object.TextSize = Enum.TextYAlignment.Bottom, theme.text.caption
        self.iconPadding = Native.make("UIPadding", {PaddingBottom = UDim.new(0, 4)}, object)
    end
    return self.icon
end

function Button:setEnabled(enabled, options)
    if self.dead then return end
    options = options or {}
    enabled = enabled ~= false
    self.enabled = enabled
    local object, theme = self.object, self.context.theme
    local color = enabled and (options.color or (self.selected and theme.colors.cyan) or self.defaultTextColor) or theme.colors.quiet
    local autoColor = enabled and not self.pressFeedback
    if object.AutoButtonColor ~= autoColor then object.AutoButtonColor = autoColor end
    local interactable = options.interactable
    if interactable == nil then interactable = enabled end
    if self.interactable ~= interactable then
        pcall(function() object.Interactable = interactable end)
        self.interactable = interactable
    end
    if object.TextColor3 ~= color then object.TextColor3 = color end
    self:tintIcon()
    if not enabled and self.pressInput then
        self.pressInput = nil
        self.scope:remove("press-state")
        self:setPressed(false, false)
    end
end

function Button:setSelected(selected, animate)
    if self.dead then return end
    selected = selected == true
    if self.selected == selected then return end
    self.selected = selected
    local c, object = self.context.theme.colors, self.object
    local goals = {BackgroundColor3 = selected and c.selected or self.defaultColor,
        BackgroundTransparency = selected and 0 or self.defaultTransparency}
    if animate == false then self.context.motion:snap(object, "selection", goals)
    else self.context.motion:play(object, "selection", goals, {duration = self.context.theme.motion.select}) end
    self:setEnabled(self.enabled)
end

function Button:setPressed(pressed, animate)
    if self.dead or not self.scale then return end
    local target = pressed and self.enabled and .97 or 1
    local goals = {Scale = target}
    if self.pressTarget == target then return end
    self.pressTarget = target
    if animate == false then self.context.motion:snap(self.scale, "press", goals)
    else self.context.motion:play(self.scale, "press", goals, {duration = self.context.theme.motion.press}) end
end

function Controls.button(context, parent, options)
    options = options or {}
    local theme, text = context.theme, options.text or ""
    local color, foreground, transparency = variantColors(theme, options.variant)
    local object = Native.make("TextButton", Native.with({Name = name(text, "Button"), Text = text,
        Size = UDim2.new(1, 0, 0, theme.touch.minimum), BackgroundColor3 = color,
        BackgroundTransparency = transparency, BorderSizePixel = 0, TextColor3 = foreground,
        TextSize = theme.text.control, Font = theme.font.medium, TextWrapped = true, AutoButtonColor = true}, options.props), parent)
    Theme.round(object, options.radius or theme.radius.control)
    local self = controller(Button, context, object, options)
    self.defaultColor, self.defaultTextColor, self.defaultTransparency = object.BackgroundColor3, object.TextColor3, object.BackgroundTransparency
    self.textAlignment, self.textSize = object.TextYAlignment, object.TextSize
    if options.icon then self:setIcon(options.icon, options.iconSize, options.iconOptions) end
    if options.pressFeedback then
        self.pressFeedback = true
        self.pressTarget = 1
        self.scale = Native.make("UIScale", {Scale = 1}, object)
        local function release()
            self.pressInput = nil
            self.scope:remove("press-state")
            self:setPressed(false)
        end
        self:_connect(Native.signal(object, "InputBegan"), function(input)
            local kind = input.UserInputType
            if self.pressInput or not self.enabled or (kind ~= Enum.UserInputType.Touch and kind ~= Enum.UserInputType.MouseButton1) then return end
            self.pressInput = input
            self:setPressed(true)
            local ok, signal = pcall(function() return input:GetPropertyChangedSignal("UserInputState") end)
            if ok and signal then
                self:_connect(signal, function()
                    local state = input.UserInputState
                    if state == Enum.UserInputState.Cancel or state == Enum.UserInputState.End then release() end
                end, "press-state")
            end
        end)
        self:_connect(Native.signal(object, "InputEnded"), function(input)
            if input == self.pressInput then release() end
        end)
    end
    if options.onActivated then
        self:_connect(object.Activated, function(...)
            if self.enabled or options.dispatchDisabled then options.onActivated(...) end
        end)
    end
    if options.selected then self:setSelected(true, false) end
    if options.enabled == false or options.pressFeedback then self:setEnabled(options.enabled ~= false) end
    return object, self
end

function Field:sync(text)
    if self.dead or self.object:IsFocused() then return false end
    self.presented = tostring(text or "")
    if self.object.Text ~= self.presented then self.object.Text = self.presented end
    return true
end

function Field:setEnabled(enabled)
    if self.dead then return end
    enabled = enabled ~= false
    self.enabled = enabled
    local object, c = self.object, self.context.theme.colors
    object.TextEditable = enabled
    object.TextColor3 = enabled and self.textColor or c.quiet
    if not enabled and object:IsFocused() then object:ReleaseFocus() end
end

function Controls.field(context, parent, options)
    options = options or {}
    local t, placeholder = context.theme, options.placeholder or ""
    local object = Native.make("TextBox", Native.with({Name = name(placeholder, "Field"), Text = options.text or "",
        PlaceholderText = placeholder, PlaceholderColor3 = t.colors.muted, ClearTextOnFocus = false,
        Size = UDim2.new(1, 0, 0, t.touch.minimum), BackgroundColor3 = t.colors.field, BorderSizePixel = 0,
        TextColor3 = t.colors.text, TextSize = t.text.body, Font = t.font.body}, options.props), parent)
    Theme.round(object, options.radius or t.radius.field)
    local self = controller(Field, context, object, options)
    self.presented, self.textColor = object.Text, object.TextColor3
    local outline = Theme.stroke(object, t.colors.border, 1, .38)
    self:_connect(object.Focused, function()
        self.blockedFocus = not self.enabled or (options.canFocus and not options.canFocus())
        if self.blockedFocus then object:ReleaseFocus(); return end
        outline.Color, outline.Transparency = t.colors.cyan, .08
        if options.onFocus then options.onFocus(object) end
    end)
    self:_connect(object.FocusLost, function(enter)
        outline.Color, outline.Transparency = t.colors.border, .38
        if self.blockedFocus or not self.enabled then self.blockedFocus = nil; return end
        if options.onBlur then options.onBlur(object, enter) end
        local text = object.Text
        if options.onCommit and text ~= self.presented and (not options.canCommit or options.canCommit()) then
            if options.onCommit(text, enter) ~= false and self.presented ~= text and object.Text == text then self.presented = text end
        end
    end)
    if options.enabled == false then self:setEnabled(false) end
    return object, self
end

function Slider:setFraction(fraction)
    if self.dead or type(fraction) ~= "number" or fraction ~= fraction then return false end
    fraction = math.max(0, math.min(1, fraction))
    if self.fraction == fraction then return true end
    self.fraction = fraction
    self.fill.Size = UDim2.fromScale(fraction, 1)
    self.thumb.Position = UDim2.fromScale(fraction, .5)
    return true
end

function Slider:setEnabled(enabled)
    if self.dead then return end
    enabled = enabled ~= false
    if self.enabled == enabled then return end
    self.enabled = enabled
    local colors = self.context.theme.colors
    self.fill.BackgroundColor3 = enabled and colors.cyan or colors.quiet
    self.thumb.BackgroundColor3 = self.fill.BackgroundColor3
end

function Slider:fractionAt(position, left, length, offset)
    return Layout.fractionAt(position, left or self.track.AbsolutePosition.X, length or self.track.AbsoluteSize.X, offset)
end

function Slider:destroy()
    if self.dead then return end
    if self.borrowed then
        self:_dispose(true)
        self.track:Destroy()
    else self:_dispose(false) end
end

function Controls.slider(context, parent, options)
    options = options or {}
    local theme = context.theme
    local object = options.object
    if not object then
        object = Native.make("TextButton", Native.with({Name = "Slider", Text = "",
            Size = UDim2.new(1, 0, 0, theme.touch.minimum), BackgroundColor3 = theme.colors.field,
            BorderSizePixel = 0}, options.props), parent)
        Theme.round(object, theme.radius.control)
    end
    object.AutoButtonColor = false
    local track = Native.make("Frame", Native.with({Name = "Track", BackgroundColor3 = theme.colors.border,
        Position = UDim2.fromOffset(15, 26), Size = UDim2.new(1, -30, 0, 3), BorderSizePixel = 0}, options.trackProps), object)
    Theme.round(track, 2)
    local fill = Native.make("Frame", {Name = "Amount", BackgroundColor3 = theme.colors.cyan,
        Size = UDim2.fromScale(0, 1), BorderSizePixel = 0}, track)
    Theme.round(fill, 2)
    local size = options.thumbSize or 14
    local thumb = Native.make("Frame", {Name = "Thumb", BackgroundColor3 = theme.colors.cyan, BorderSizePixel = 0,
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(0, .5), Size = UDim2.fromOffset(size, size)}, track)
    Theme.round(thumb, size / 2)
    local self = controller(Slider, context, object, options)
    self.borrowed, self.track, self.fill, self.thumb = options.object ~= nil, track, fill, thumb
    self:setFraction(options.fraction or 0)
    if options.enabled == false then self:setEnabled(false) end
    return self
end

return Controls
