-- Heavenly Axis V3 controlled Studio fixture. Put this LocalScript in StarterPlayerScripts.
-- These GUI controls are mocks. They do not verify Roblox internal touch regions or movement.
local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local previous = _G.__HEAVENLY_AXIS_TEST_HUD
if previous then previous:Destroy() end

local fixture = {connections = {}, hudConnections = {}, arrangementConnections = {}, screens = {}, destroyed = false}
local function connect(signal, callback)
    local connection = signal:Connect(callback)
    fixture.connections[#fixture.connections + 1] = connection
    return connection
end
local function make(class, props, parent)
    local object = Instance.new(class)
    for key, value in pairs(props) do object[key] = value end
    object.Parent = parent
    return object
end
local function screen(name, inset, order)
    local gui = make("ScreenGui", {
        Name = name, ResetOnSpawn = false, DisplayOrder = order,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        ScreenInsets = inset, SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
    }, playerGui)
    fixture.screens[#fixture.screens + 1] = gui
    return gui
end
local gui = screen("AxisFixtureHUD", Enum.ScreenInsets.CoreUISafeInsets, 4)
fixture.gui = gui
function fixture:Destroy()
    if self.destroyed then return end
    self.destroyed = true
    for _, connection in ipairs(self.connections) do connection:Disconnect() end
    self.connections = {}
    for _, connection in ipairs(self.hudConnections) do connection:Disconnect() end
    self.hudConnections = {}
    for _, connection in ipairs(self.arrangementConnections) do connection:Disconnect() end
    self.arrangementConnections = {}
    for _, screenGui in ipairs(self.screens) do screenGui:Destroy() end
    self.screens = {}
    if _G.__HEAVENLY_AXIS_TEST_HUD == self then _G.__HEAVENLY_AXIS_TEST_HUD = nil end
end
_G.__HEAVENLY_AXIS_TEST_HUD = fixture

local cyan = Color3.fromRGB(62, 218, 240)
local dark = Color3.fromRGB(24, 37, 46)
local white = Color3.fromRGB(234, 243, 247)
local function rounded(object, radius)
    make("UICorner", {CornerRadius = UDim.new(0, radius or 12)}, object)
    return object
end
local function label(parent, name, text, position, size)
    return make("TextLabel", {
        Name = name, Text = text, Position = position, Size = size,
        BackgroundTransparency = 1, TextColor3 = white, Font = Enum.Font.Gotham,
        TextSize = 13, TextWrapped = true,
    }, parent)
end
local hud, abilityScenarios, appearanceScenarios
local abilityPage, appearanceScenariosVisible = 0, false
local function pointer(input)
    return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end
local function button(parent, name, text, position, size, callback, connections)
    local object = rounded(make("TextButton", {
        Name = name, Text = text, Position = position, Size = size,
        BackgroundColor3 = dark, TextColor3 = white, Font = Enum.Font.GothamMedium,
        TextSize = 13, AutoButtonColor = true,
    }, parent))
    if callback then
        local connection = object.Activated:Connect(callback)
        local list = connections or (hud and object:IsDescendantOf(hud) and fixture.hudConnections or fixture.connections)
        list[#list + 1] = connection
    end
    return object
end

local admin = rounded(make("Frame", {
    Name = "FixtureControls", Position = UDim2.new(0.5, 0, 0, 4), AnchorPoint = Vector2.new(0.5, 0),
    Size = UDim2.new(1, -16, 0, 88), BackgroundColor3 = dark,
}, gui))
make("UISizeConstraint", {MaxSize = Vector2.new(560, 88)}, admin)
label(admin, "Notice", "STUDIO FIXTURE · Mock HUD controls", UDim2.fromOffset(8, 0), UDim2.new(1, -16, 0, 20))
local status = label(admin, "FixtureStatus", "Gameplay activations: 0", UDim2.fromOffset(8, 66), UDim2.new(1, -16, 0, 20))
local function adminButton(column, name, text, callback)
    return button(admin, name, text, UDim2.new((column - 1) / 8, 4, 0, 20), UDim2.new(1 / 8, -8, 0, 44), callback)
end
local count = 0
local function activate(name)
    count = count + 1
    fixture.activationCount, fixture.lastActivation = count, name
    status.Text = "Gameplay activations: " .. count .. " · " .. name
end

local abilityNames = {"Leap", "Burst", "Ward", "Dash"}
local function makeAbilityScenarios(parent)
    local region = rounded(make("Frame", {
        Name = "AbilityFixtures", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53),
        Size = UDim2.new(1, -26, 0, 188), BackgroundColor3 = Color3.fromRGB(28, 45, 57),
        Visible = abilityPage > 0, ZIndex = 4,
    }, parent))
    make("UISizeConstraint", {MaxSize = Vector2.new(420, 188)}, region)
    local firstPage = make("Frame", {Name = "FreeAndList", Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1, Visible = abilityPage == 1}, region)
    local secondPage = make("Frame", {Name = "FlexAndGrid", Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1, Visible = abilityPage == 2}, region)
    local function decorate(control, index, split)
        local visuals = make("Frame", {Name = "Visuals", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Active = false}, control)
        rounded(make("Frame", {Name = "Shadow", Position = UDim2.fromScale(.06, .09), Size = UDim2.fromScale(.93, .87),
            BackgroundColor3 = Color3.fromRGB(10, 19, 25), BackgroundTransparency = .25, Active = false}, visuals), 12)
        local face = rounded(make("Frame", {Name = "Face", Size = UDim2.fromScale(1, .94),
            BackgroundColor3 = Color3.fromRGB(23, 54, 67), BackgroundTransparency = .08, Active = false, ZIndex = 2}, visuals), 12)
        make("UIStroke", {ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = cyan, Thickness = 1, Transparency = 0.36}, face)
        local number = label(visuals, "Number", tostring(index), UDim2.fromScale(.04, .04), UDim2.fromScale(.23, .25))
        number.TextColor3, number.TextScaled, number.Active, number.ZIndex = cyan, true, false, 3
        local icon = make("ImageLabel", {Name = "Icon", Position = UDim2.fromScale(.29, .19), Size = UDim2.fromScale(.42, .43),
            BackgroundTransparency = 1, Image = "rbxasset://textures/ui/GuiImagePlaceholder.png", ImageTransparency = .18,
            ImageColor3 = cyan, ScaleType = Enum.ScaleType.Fit, Active = false}, visuals)
        icon.ZIndex = 3
        -- Burst deliberately splits a painted caption outside the visual frame.
        local caption = label(split and control or visuals, "AbilityName", abilityNames[index], UDim2.fromScale(.10, .71), UDim2.fromScale(.8, .23))
        caption.TextScaled, caption.Active, caption.ZIndex = true, false, 3
        local cover = make("Frame", {Name = "CooldownOverlay", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            Active = false, ZIndex = 5}, visuals)
        local cooldown = label(cover, "Cooldown", (index == 3 and "2s" or "Ready"), UDim2.fromScale(.55, .03), UDim2.fromScale(.4, .23))
        cooldown.TextScaled, cooldown.TextTransparency, cooldown.Active = true, .15, false
        if index ~= 3 then cooldown.TextColor3 = Color3.fromRGB(169, 198, 206) end
        return visuals
    end
    local function bar(page, name, title, top, class, props)
        label(page, name .. "Caption", title, UDim2.fromOffset(8, top), UDim2.new(1, -16, 0, 19))
        local frame = rounded(make("Frame", {
            Name = name, Position = UDim2.fromOffset(12, top + 20), Size = UDim2.new(1, -24, 0, 60),
            BackgroundColor3 = Color3.fromRGB(42, 64, 78),
        }, page), 8)
        if class then make(class, props, frame) end
        local buttons = {}
        for index = 1, 4 do
            local function activateAbility() activate(name .. " · " .. abilityNames[index]) end
            local layoutOwned = class ~= nil
            local control = make("Frame", {Name = "Ability" .. index, Size = UDim2.fromOffset(58, 53),
                Position = layoutOwned and UDim2.new() or UDim2.fromScale((index - .5) / 4, .5),
                AnchorPoint = layoutOwned and Vector2.new(0, 0) or Vector2.new(.5, .5),
                BackgroundTransparency = 1, Active = false, LayoutOrder = index}, frame)
            local visuals = decorate(control, index, layoutOwned and index == 2)
            -- Leap and Dash have separate touch areas. Ward deliberately nests
            -- its button inside the visuals so moving them would also move input.
            local inputParent = layoutOwned and index == 3 and visuals or control
            local hit = button(inputParent, "TapRegion", "", UDim2.new(), UDim2.fromScale(1, 1), activateAbility)
            hit.BackgroundTransparency, hit.AutoButtonColor, hit.Active = 1, false, true
            buttons[index] = control
        end
        make("Frame", {Name = name .. "TransparentCover", Position = frame.Position, Size = frame.Size,
            BackgroundTransparency = 1, Active = false, ZIndex = 8}, page)
        return buttons
    end
    bar(firstPage, "FreeAbilityBar", "Free · Move, resize, or pinch an ability", 5)
    local plain = bar(firstPage, "PlainListAbilityBar", "List · Leap can move artwork; its tap stays put", 94, "UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 5),
    })
    plain[2].AutomaticSize = Enum.AutomaticSize.X
    make("UIAspectRatioConstraint", {AspectRatio = 1.1}, plain[3])
    make("UISizeConstraint", {MinSize = Vector2.new(28, 28), MaxSize = Vector2.new(64, 64)}, plain[3])
    make("UIScale", {Scale = 0.85}, plain[4])
    bar(secondPage, "FlexAbilityBar", "Flex · The row owns the ability positions and widths", 5, "UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal, HorizontalFlex = Enum.UIFlexAlignment.Fill,
        VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 5),
    })
    bar(secondPage, "GridAbilityBar", "Grid · The layout owns cell dimensions", 94, "UIGridLayout", {
        CellSize = UDim2.new(0.225, 0, 0, 53), CellPadding = UDim2.new(0.02, 0, 0, 0),
        FillDirectionMaxCells = 4, HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder,
    })
    return region
end

local function makeAppearanceScenarios(parent)
    local region = rounded(make("Frame", {Name = "Appearance fixtures", AnchorPoint = Vector2.new(.5, .5),
        Position = UDim2.fromScale(.5, .46), Size = UDim2.new(.92, 0, 0, 172), BackgroundColor3 = dark,
        Visible = appearanceScenariosVisible, ZIndex = 5}, parent))
    make("UISizeConstraint", {MaxSize = Vector2.new(390, 172)}, region)
    label(region, "Instructions", "Rotate the samples. Fade the row or its contents.", UDim2.fromOffset(8, 4), UDim2.new(1, -16, 0, 29))
    local row = make("Frame", {Name = "Transparent ability row", Position = UDim2.fromOffset(12, 38),
        Size = UDim2.new(1, -24, 0, 58), BackgroundTransparency = 1}, region)
    make("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8)}, row)
    local icon = rounded(make("ImageButton", {Name = "Ability icon", Size = UDim2.fromOffset(54, 54),
        Image = "rbxasset://textures/ui/GuiImagePlaceholder.png", ImageTransparency = .2,
        BackgroundTransparency = 1, AutoButtonColor = false}, row), 8)
    make("UIStroke", {ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = cyan, Thickness = 2, Transparency = .1}, icon)
    local press = button(row, "Ability text and stroke", "Ability 2", UDim2.new(), UDim2.fromOffset(98, 54), function() activate("Opacity fixture") end)
    press.BackgroundTransparency, press.TextTransparency, press.TextStrokeTransparency = .3, .15, .45
    press.TextStrokeColor3 = cyan
    local group = make("CanvasGroup", {Name = "Existing CanvasGroup", Position = UDim2.fromOffset(12, 104),
        Size = UDim2.new(1, -24, 0, 54), BackgroundTransparency = .35, BackgroundColor3 = cyan, GroupTransparency = .18}, region)
    local nested = make("CanvasGroup", {Name = "Nested CanvasGroup", Position = UDim2.fromOffset(8, 6),
        Size = UDim2.new(1, -16, 1, -12), BackgroundTransparency = 1, GroupTransparency = .3}, group)
    label(nested, "Nested label", "Existing nested CanvasGroup", UDim2.new(), UDim2.fromScale(1, 1)).TextTransparency = .12
    return region
end

local arrangementScreen = screen("AxisFixtureArrangement", Enum.ScreenInsets.CoreUISafeInsets, 3)
arrangementScreen.Enabled = false
local arrangementModes = {"Free", "Grid", "Row", "Column", "Wrap"}
local arrangementMode, arrangementRoot, baselineWasVisible = 0, nil, true
local arrangementNames = {"Sub Zero", "Ice Javelin", "Frost Counter", "Frost Burst"}

local function destroyArrangement()
    for _, connection in ipairs(fixture.arrangementConnections) do connection:Disconnect() end
    fixture.arrangementConnections = {}
    if arrangementRoot then arrangementRoot:Destroy(); arrangementRoot = nil end
end

local function makeArrangement()
    destroyArrangement()
    local mode = arrangementModes[arrangementMode]
    arrangementScreen.Enabled = mode ~= nil
    if not mode then return end
    if hud then hud.Visible = false end
    arrangementRoot = make("Frame", {Name = "SixFinger" .. mode, Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1, Active = false}, arrangementScreen)
    local bar = make("Frame", {Name = "AbilityBar", Position = UDim2.new(0, mode == "Column" and 118 or 64, .24, 0),
        Size = UDim2.fromOffset(mode == "Wrap" and 117 or 237, 214), BackgroundTransparency = 1, Active = false}, arrangementRoot)
    if mode == "Grid" then
        make("UIGridLayout", {Name = "AbilityGrid", FillDirection = Enum.FillDirection.Horizontal,
            FillDirectionMaxCells = 4, CellSize = UDim2.fromOffset(52, 46), CellPadding = UDim2.fromOffset(8, 8),
            SortOrder = Enum.SortOrder.LayoutOrder}, bar)
    elseif mode ~= "Free" then
        make("UIListLayout", {Name = "AbilityList", FillDirection = mode == "Column" and Enum.FillDirection.Vertical
            or Enum.FillDirection.Horizontal, Wraps = mode == "Wrap", Padding = UDim.new(0, 8),
            SortOrder = Enum.SortOrder.LayoutOrder}, bar)
    end
    local function action(parent, name, caption, position, size, anchor, activationName)
        local object = button(parent, name, caption, position, size,
            function() activate("Six-finger " .. mode .. " · " .. (activationName or caption)) end, fixture.arrangementConnections)
        object.BackgroundColor3, object.AnchorPoint, object.Active = Color3.fromRGB(23, 54, 67), anchor or Vector2.new(0, 0), true
        return object
    end
    for index, title in ipairs(arrangementNames) do
        local position = mode == "Free" and UDim2.fromOffset(((index - 1) % 2) * 73, math.floor((index - 1) / 2) * 60) or UDim2.new()
        local slot = action(bar, "Ability" .. index, "", position, UDim2.fromOffset(52, 46), nil, title)
        slot.LayoutOrder, slot.Text, slot.TextSize = index, "", 12
        -- In the authorized fixture the actual GuiButton owns the entire hit
        -- area. All artwork is passive and moves with that same instance.
        rounded(make("Frame", {Name = "Shadow", Position = UDim2.fromScale(.08, .10), Size = UDim2.fromScale(.84, .68),
            BackgroundColor3 = Color3.fromRGB(13, 26, 34), BackgroundTransparency = .32, Active = false}, slot), 6)
        local number = label(slot, "Number", tostring(index), UDim2.fromScale(.04, .03), UDim2.fromScale(.21, .23))
        number.TextScaled, number.TextColor3, number.ZIndex, number.Active = true, cyan, 2, false
        make("ImageLabel", {Name = "Icon", Position = UDim2.fromScale(.31, .14), Size = UDim2.fromScale(.40, .42),
            BackgroundTransparency = 1, Image = "rbxasset://textures/ui/GuiImagePlaceholder.png", ImageTransparency = .16,
            ImageColor3 = cyan, ScaleType = Enum.ScaleType.Fit, Active = false, ZIndex = 2}, slot)
        local caption = label(slot, "AbilityName", title, UDim2.fromScale(.05, .61), UDim2.fromScale(.90, .34))
        caption.TextScaled, caption.ZIndex, caption.Active = true, 2, false
        local cooldown = make("Frame", {Name = "CooldownOverlay", BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1), Active = false, ZIndex = 3}, slot)
        local seconds = label(cooldown, "Cooldown", index == 4 and "2s" or "", UDim2.fromScale(.69, .03), UDim2.fromScale(.24, .23))
        seconds.TextScaled, seconds.Active = true, false
    end
    make("Frame", {Name = "TransparentAbilityCover", Position = bar.Position, Size = UDim2.fromOffset(237, 110),
        BackgroundTransparency = 1, Active = false, ZIndex = 4}, arrangementRoot)
    action(arrangementRoot, "Ultimate", "Ultimate", UDim2.new(0, 210, .50, 0), UDim2.fromOffset(69, 48))
    local joystick = action(arrangementRoot, "JoystickFixture", "Joystick", UDim2.new(0, 16, 1, -16),
        UDim2.fromOffset(91, 91), Vector2.new(0, 1))
    joystick:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(.5, 0)
    action(arrangementRoot, "Dash", "Dash", UDim2.new(0, 3, .34, 0), UDim2.fromOffset(52, 49))
    local right = Vector2.new(1, 0)
    action(arrangementRoot, "Jump", "Jump", UDim2.new(1, -71, .24, 0), UDim2.fromOffset(65, 50), right)
    action(arrangementRoot, "Block", "Block", UDim2.new(1, -71, .41, 0), UDim2.fromOffset(65, 50), right)
    action(arrangementRoot, "Punch", "Punch", UDim2.new(1, -6, .47, 0), UDim2.fromOffset(59, 47), right)
end

local function setArrangementMode(mode)
    if arrangementMode == 0 and mode > 0 then baselineWasVisible = hud and hud.Visible ~= false end
    arrangementMode = mode
    makeArrangement()
    if mode == 0 and hud then hud.Visible = baselineWasVisible end
end

local function makeHud()
    for _, connection in ipairs(fixture.hudConnections) do connection:Disconnect() end
    fixture.hudConnections = {}
    local function connectHud(signal, callback)
        local connection = signal:Connect(callback)
        fixture.hudConnections[#fixture.hudConnections + 1] = connection
        return connection
    end
    if hud then hud:Destroy() end
    hud = make("Frame", {
        Name = "RecreatedHUD", BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, 96), Size = UDim2.new(1, 0, 1, -96),
    }, gui)
    local controls = make("Frame", {
        Name = "TouchControlFrameMock", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
    }, hud)
    local jump = button(controls, "JumpStyle", "JUMP\n(mock)", UDim2.fromScale(0.88, 0.82), UDim2.fromOffset(96, 96), function() activate("JumpStyle") end)
    jump:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
    jump.BackgroundColor3 = Color3.fromRGB(25, 100, 115)
    jump.AnchorPoint = Vector2.new(0.5, 0.5)

    local classic = rounded(make("Frame", {
        Name = "ClassicJoystickStyle", Position = UDim2.new(0, 18, 1, -28), AnchorPoint = Vector2.new(0, 1),
        Size = UDim2.fromOffset(108, 108), BackgroundColor3 = dark, Active = true,
    }, controls), 54)
    local classicThumb = rounded(make("Frame", {
        Name = "Thumb", Position = UDim2.new(0.5, -23, 0.5, -23),
        Size = UDim2.fromOffset(46, 46), BackgroundColor3 = cyan,
    }, classic), 23)
    label(classic, "Caption", "CLASSIC\n(mock)", UDim2.new(0, 0, 1, 4), UDim2.new(1, 0, 0, 34))
    local activeClassic, classicStart
    connectHud(classic.InputBegan, function(input)
        if pointer(input) and not activeClassic then
            activeClassic = input
            classicStart = Vector2.new(input.Position.X, input.Position.Y)
            activate("Classic mock begin")
        end
    end)
    local function moveThumb(input)
        if not activeClassic then return end
        local touch = activeClassic.UserInputType == Enum.UserInputType.Touch
        if (touch and input ~= activeClassic) or (not touch and input.UserInputType ~= Enum.UserInputType.MouseMovement) then return end
        local delta = Vector2.new(input.Position.X, input.Position.Y) - classicStart
        local length = math.min(delta.Magnitude, classic.AbsoluteSize.X * 0.3)
        if delta.Magnitude > 0 then delta = delta.Unit * length end
        classicThumb.Position = UDim2.new(0.5, delta.X - 23, 0.5, delta.Y - 23)
    end
    connectHud(Input.InputChanged, moveThumb)
    connectHud(Input.InputEnded, function(input)
        if input == activeClassic or (activeClassic and activeClassic.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1) then
            activeClassic = nil
            if classicThumb.Parent then classicThumb.Position = UDim2.new(0.5, -23, 0.5, -23) end
        end
    end)

    local dynamic = rounded(make("Frame", {
        Name = "DynamicJoystickStyle", Position = UDim2.new(0.36, 0, 1, -88),
        Size = UDim2.fromOffset(142, 74), BackgroundColor3 = dark, Active = true,
    }, controls))
    label(dynamic, "Caption", "DYNAMIC REGION (mock)", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 30))
    local dot = rounded(make("Frame", {
        Name = "DynamicDot", Position = UDim2.new(0.5, -12, 0.5, 0),
        Size = UDim2.fromOffset(24, 24), BackgroundColor3 = cyan,
    }, dynamic), 12)
    connectHud(dynamic.InputBegan, function(input)
        if pointer(input) then
            dot.BackgroundColor3 = dot.BackgroundColor3 == cyan and white or cyan
            activate("Dynamic mock activated")
        end
    end)

    local nested = rounded(make("Frame", {
        Name = "NestedParent", Position = UDim2.new(0.15, 0, 0.05, 0),
        Size = UDim2.fromOffset(220, 120), BackgroundColor3 = Color3.fromRGB(53, 47, 75),
    }, hud))
    label(nested, "ParentCaption", "Nested parent (select with child)", UDim2.fromOffset(4, 4), UDim2.new(1, -8, 0, 28))
    button(nested, "NestedChild", "Child", UDim2.new(0.5, -42, 0.5, 0), UDim2.fromOffset(84, 48), function() activate("Nested child") end)
    local scaled = rounded(make("Frame", {
        Name = "ScaledParent", Position = UDim2.new(0.5, 10, 0.05, 0),
        Size = UDim2.fromOffset(160, 100), BackgroundColor3 = Color3.fromRGB(46, 65, 45),
    }, hud))
    make("UIScale", {Scale = 0.85}, scaled)
    local scaledChild = button(scaled, "ScaledChild", "Nested UIScale", UDim2.new(1, -10, 1, -12), UDim2.fromOffset(138, 54), function() activate("Scaled child") end)
    scaledChild.AnchorPoint = Vector2.new(1, 1)
    make("UIScale", {Scale = 1.2}, scaledChild)

    button(hud, "OverlapBack", "Back", UDim2.new(0.36, 0, 0.37, 0), UDim2.fromOffset(120, 64), function() activate("Overlap back") end).ZIndex = 1
    button(hud, "OverlapFront", "Front", UDim2.new(0.36, 28, 0.37, 24), UDim2.fromOffset(120, 64), function() activate("Overlap front") end).ZIndex = 2
    local layout = rounded(make("Frame", {
        Name = "LayoutManaged", Position = UDim2.new(0.72, 0, 0.05, 0),
        Size = UDim2.fromOffset(136, 160), BackgroundColor3 = dark,
    }, hud))
    make("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, layout)
    for index = 1, 3 do
        local managed = button(layout, "Managed" .. index, "Managed " .. index, UDim2.new(), UDim2.fromOffset(120, 44), function() activate("Managed") end)
        managed.LayoutOrder = index
    end
    local clip = rounded(make("Frame", {
        Name = "ClippingParent", Position = UDim2.new(0.02, 0, 0.2, 0),
        Size = UDim2.fromOffset(104, 48), BackgroundColor3 = Color3.fromRGB(70, 43, 58),
        ClipsDescendants = true,
    }, hud))
    local clipped = button(clip, "PartlyClippedChild", "Clipped", UDim2.fromOffset(28, 12), UDim2.fromOffset(110, 56), function() activate("Clipped") end)
    clipped.ZIndex = 2
    local tiny = button(hud, "TinyControl", "", UDim2.new(0.65, 0, 0.43, 0), UDim2.fromOffset(22, 22), function() activate("Tiny control") end)
    tiny.BackgroundColor3 = cyan
    local relative = button(hud, "RelativeXXControl", "RelativeXX", UDim2.new(0.61, 0, 0.28, 0), UDim2.new(0.05, 32, 0.03, 24), function() activate("RelativeXX") end)
    relative.SizeConstraint = Enum.SizeConstraint.RelativeXX
    local relativeYY = button(hud, "RelativeYYControl", "RelativeYY", UDim2.new(0.04, 0, 0.32, 0), UDim2.new(0.04, 38, 0.025, 26), function() activate("RelativeYY") end)
    relativeYY.SizeConstraint = Enum.SizeConstraint.RelativeYY
    label(hud, "LongElementName_For_Search_And_Hierarchy_With_A_Label_That_Must_Truncate_Cleanly",
        "Long name and decorative label", UDim2.new(0.35, 0, 0.68, 0), UDim2.fromOffset(160, 28))
    local constrained = button(hud, "Constrained", "Aspect constraint", UDim2.new(0.63, 0, 0.57, 0), UDim2.fromOffset(100, 60), function() activate("Constrained") end)
    make("UIAspectRatioConstraint", {AspectRatio = 1.8}, constrained)
    local rotated = button(hud, "Rotated", "Rotated 12°", UDim2.new(0.55, 0, 0.77, 0), UDim2.fromOffset(100, 50), function() activate("Rotated") end)
    rotated.Rotation = 12
    local hidden = button(hud, "HiddenControl", "Hidden", UDim2.fromOffset(0, 0), UDim2.fromOffset(90, 42))
    hidden.Visible = false
    button(hud, "OffscreenControl", "Recover me", UDim2.new(1, 80, 0.4, 0), UDim2.fromOffset(100, 48))
    for index = 1, 3 do
        button(hud, "GroupItem" .. index, "Group " .. index, UDim2.new(0.04, (index - 1) * 110, 0.44, index * 12), UDim2.fromOffset(88 + index * 6, 44 + index * 4), function() activate("Group") end)
    end
    abilityScenarios = makeAbilityScenarios(hud)
    appearanceScenarios = makeAppearanceScenarios(hud)
end
makeHud()

local menu
adminButton(1, "Recreate", "Recreate", function()
    fixture.rebuildGeneration = (fixture.rebuildGeneration or 0) + 1
    local generation = fixture.rebuildGeneration
    for _, connection in ipairs(fixture.hudConnections) do connection:Disconnect() end
    fixture.hudConnections = {}
    if hud then hud:Destroy(); hud = nil end
    destroyArrangement()
    status.Text = "HUD removed; returns after one second. Check delayed restoration."
    task.delay(1, function()
        if fixture.destroyed or generation ~= fixture.rebuildGeneration then return end
        makeHud()
        if arrangementMode > 0 then makeArrangement() end
        status.Text = "HUD recreated with identical names/classes. Check saved restoration."
    end)
end)
adminButton(2, "TemporaryMenu", "Menu", function()
    if menu and menu.Parent then menu:Destroy(); menu = nil; return end
    menu = rounded(make("Frame", {
        Name = "TemporaryMenu", Position = UDim2.new(0.5, -120, 0.5, -70),
        Size = UDim2.fromOffset(240, 140), BackgroundColor3 = Color3.fromRGB(77, 49, 53),
    }, gui))
    label(menu, "Notice", "Temporary menu\nDestroy and recreate using fixture button", UDim2.fromOffset(12, 12), UDim2.new(1, -24, 1, -24))
end)
adminButton(3, "ToggleHUD", "HUD", function()
    if hud then hud.Visible = not hud.Visible end
end)

local probes = {}
local probeSettings = {
    {inset = Enum.ScreenInsets.CoreUISafeInsets, label = "Core UI", x = 0.16, y = 0.32, height = 44, clipped = true},
    {inset = Enum.ScreenInsets.DeviceSafeInsets, label = "Device", x = 0.42, y = 0.32, height = 44, clipped = true},
    {inset = Enum.ScreenInsets.None, label = "None", x = 0.70, y = 0.32, height = 44, clipped = false},
    {inset = Enum.ScreenInsets.TopbarSafeInsets, label = "Top bar", x = 0.50, y = 0.50, height = 30, clipped = true},
}
for index, settings in ipairs(probeSettings) do
    local probeGui = screen("AxisFixtureInset_" .. settings.inset.Name, settings.inset, 8 + index)
    probeGui.ClipToDeviceSafeArea = settings.clipped
    probeGui.Enabled = false
    local probe = button(probeGui, "Probe_" .. settings.inset.Name, settings.label,
        UDim2.fromScale(settings.x, settings.y), UDim2.fromOffset(72, settings.height))
    probe.AnchorPoint = Vector2.new(0.5, 0.5)
    probe.BackgroundColor3 = Color3.fromRGB(91, 48, 104)
    probes[index] = probe
end

local probeEnabled = false
adminButton(4, "InsetProbes", "Insets", function()
    probeEnabled = not probeEnabled
    for _, probe in ipairs(probes) do probe.Parent.Enabled = probeEnabled end
    status.Text = probeEnabled and "Tap the purple probes and compare Studio Output." or "Inset probes hidden."
end)

local function xy(value)
    return string.format("(%.1f, %.1f)", value.X, value.Y)
end
local function describeHits(x, y)
    local hits, found = playerGui:GetGuiObjectsAtPosition(math.floor(x), math.floor(y)), {}
    for rank, object in ipairs(hits) do
        if rank <= 3 or table.find(probes, object) then found[#found + 1] = rank .. ":" .. object.Name end
    end
    return #hits .. " [" .. table.concat(found, ", ") .. "]"
end
connect(Input.InputBegan, function(input)
    if not probeEnabled or not pointer(input) then return end
    local camera = Workspace.CurrentCamera
    local insetTop, insetBottom = GuiService:GetGuiInset()
    local x, y = input.Position.X, input.Position.Y
    print(string.format("[Axis fixture] %s at %s, camera viewport %s, inset %s / %s", input.UserInputType.Name,
        xy(input.Position), camera and xy(camera.ViewportSize) or "unavailable", xy(insetTop), xy(insetBottom)))
    print("[Axis fixture] hit(raw)=" .. describeHits(x, y) .. " hit(raw − inset)=" .. describeHits(x - insetTop.X, y - insetTop.Y))
    for _, probe in ipairs(probes) do
        local inset = probe.Parent.ScreenInsets
        local area = GuiService:GetInsetArea(inset)
        print(string.format("[Axis fixture] %s position %s, size %s; inset area %s to %s", inset.Name,
            xy(probe.AbsolutePosition), xy(probe.AbsoluteSize), xy(area.Min), xy(area.Max)))
    end
end)

local stressGui = screen("AxisFixtureStress", Enum.ScreenInsets.CoreUISafeInsets, 5)
local stress
adminButton(5, "ToggleCollection", "240 items", function()
    if stress then
        stress:Destroy()
        stress = nil
        status.Text = "Removed 240 fixture elements."
        return
    end
    stress = make("Frame", {
        Name = "StressCollection", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.54),
        Size = UDim2.fromOffset(240, 120), BackgroundColor3 = dark,
    }, stressGui)
    for index = 1, 240 do
        local column, row = (index - 1) % 20, math.floor((index - 1) / 20)
        make("Frame", {
            Name = string.format("StressTile%03d", index),
            Position = UDim2.fromOffset(column * 12 + 1, row * 10 + 1), Size = UDim2.fromOffset(10, 8),
            BackgroundColor3 = index % 3 == 0 and cyan or white, BackgroundTransparency = 0.25,
            BorderSizePixel = 0,
        }, stress)
    end
    status.Text = "Added 240 fixture elements. Search StressTile197."
end)

adminButton(6, "AbilityScenarios", "Bars", function()
    if arrangementMode > 0 then setArrangementMode(0) end
    abilityPage = (abilityPage + 1) % 3
    if abilityPage > 0 then
        appearanceScenariosVisible = false
        if appearanceScenarios and appearanceScenarios.Parent then appearanceScenarios.Visible = false end
    end
    if abilityScenarios and abilityScenarios.Parent then
        abilityScenarios.Visible = abilityPage > 0
        abilityScenarios.FreeAndList.Visible = abilityPage == 1
        abilityScenarios.FlexAndGrid.Visible = abilityPage == 2
    end
    status.Text = ({"Ability bars hidden.", "Free moves the whole slot. List: test Leap, Burst and Ward separately.",
        "Flex and Grid own ability positions. Tap Bars to hide the fixture."})[abilityPage + 1]
end)

adminButton(7, "AppearanceScenarios", "Fade", function()
    if arrangementMode > 0 then setArrangementMode(0) end
    appearanceScenariosVisible = not appearanceScenariosVisible
    if appearanceScenariosVisible then
        abilityPage = 0
        if abilityScenarios and abilityScenarios.Parent then abilityScenarios.Visible = false end
    end
    if appearanceScenarios and appearanceScenarios.Parent then appearanceScenarios.Visible = appearanceScenariosVisible end
    status.Text = appearanceScenariosVisible and "Test element opacity, contents, rotation, and Recreate." or "Appearance samples hidden."
end)

adminButton(8, "SixFingerArrangement", "6-finger", function()
    local nextMode = (arrangementMode + 1) % (#arrangementModes + 1)
    setArrangementMode(nextMode)
    status.Text = nextMode == 0 and "Six-finger fixture hidden." or "Six-finger fixture · " .. arrangementModes[nextMode]
end)
