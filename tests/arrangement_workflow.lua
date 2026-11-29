-- Exercise the shipped editor and native GuiButton callbacks with the structural
-- Roblox mock. Studio must still verify native hit dispatch and layout reflow.
local Roblox = require("support/Roblox")
local mock = Roblox.new(960, 440)
local checks = 0
local function check(value, message) checks = checks + 1; assert(value, message) end
local function near(a, b) return math.abs(a - b) < 1.5 end

local warnings, files, tokens = {}, {}, {}
local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, child in pairs(value) do result[key] = copy(child) end
    return result
end
function mock.services.HttpService:JSONEncode(value)
    tokens[#tokens + 1] = copy(value)
    return string.format('{"fixture":%d}', #tokens)
end
function mock.services.HttpService:JSONDecode(text)
    return copy(assert(tokens[tonumber(text:match('^%{"fixture":(%d+)%}$'))], "Unknown fixture JSON token"))
end
local env = {
    isfile = function(path) return files[path] ~= nil end,
    readfile = function(path) return assert(files[path], path) end,
    writefile = function(path, value) files[path] = value end,
    delfile = function(path) files[path] = nil end,
}
game, task = mock.game, mock.task
getgenv = function() return env end
warn = function(message) warnings[#warnings + 1] = tostring(message) end
local launch = assert(loadfile("dist/HeavenlyAxis.lua"))
local coldLoad = assert(loadfile("Source"))

local function node(class, name, parent)
    local object = Instance.new(class)
    object.Name, object.Parent = name, parent
    return object
end
local function shape(object)
    local p, s = object.AbsolutePosition, object.AbsoluteSize
    return {x = p.X, y = p.Y, w = s.X, h = s.Y}
end
local function sameRect(object, rect)
    local sample = shape(object)
    return near(sample.x, rect.x) and near(sample.y, rect.y) and near(sample.w, rect.w) and near(sample.h, rect.h)
end
local function contains(object, x, y)
    local rect = shape(object)
    return x >= rect.x and y >= rect.y and x <= rect.x + rect.w and y <= rect.y + rect.h
end
local function text(parent, name, textValue, x, y, w, h)
    local object = node("TextLabel", name, parent)
    object.Position, object.Size = UDim2.fromScale(x, y), UDim2.fromScale(w, h)
    object.Text, object.TextTransparency, object.BackgroundTransparency, object.Active = textValue, 0, 1, false
    return object
end

local abilityNames = {"Sub Zero", "Ice Javelin", "Frost Counter", "Frost Burst"}
local function makeScene()
    local scene = {buttons = {}, cards = {}, activations = {}}
    scene.screen = node("ScreenGui", "AxisFixtureArrangement", mock.playerGui)
    local root = node("Frame", "SixFingerFree", scene.screen)
    root.Size, root.BackgroundTransparency, root.Active = UDim2.fromScale(1, 1), 1, false
    local bar = node("Frame", "AbilityBar", root)
    bar.Position, bar.Size, bar.BackgroundTransparency = UDim2.fromOffset(105, 128), UDim2.fromOffset(237, 174), 1
    local function action(parent, name, label, x, y, width, height)
        local object = node("TextButton", name, parent)
        object.Position, object.Size, object.Active = UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), true
        object.Activated:Connect(function() scene.activations[#scene.activations + 1] = label or name end)
        scene.buttons[#scene.buttons + 1] = object
        return object
    end
    for i, name in ipairs(abilityNames) do
        local slot = action(bar, "Ability" .. i, name, ((i - 1) % 2) * 73, math.floor((i - 1) / 2) * 66, 47 + i, 44 + i)
        slot.LayoutOrder = i
        local icon = node("ImageLabel", "Icon", slot)
        icon.Position, icon.Size = UDim2.fromScale(.28, .28), UDim2.fromScale(.48, .36)
        icon.Image, icon.ImageTransparency, icon.BackgroundTransparency = "rbxasset://textures/ui/GuiImagePlaceholder.png", .16, 1
        icon.Active = false
        text(slot, "Number", tostring(i), .06, .04, .2, .21)
        text(slot, "AbilityName", name, .05, .68, .9, .28)
        local cooldown = node("Frame", "CooldownOverlay", slot)
        cooldown.Size, cooldown.BackgroundTransparency = UDim2.fromScale(1, 1), 1
        text(cooldown, "Cooldown", "2s", .64, .04, .31, .21)
        scene.cards[i] = {root = slot, detail = icon}
    end
    local cover = node("Frame", "TransparentAbilityCover", root)
    cover.Position, cover.Size, cover.Active, cover.BackgroundTransparency, cover.ZIndex = bar.Position, bar.Size, false, 1, 21
    scene.ultimate = action(root, "Ultimate", nil, 276, 262, 70, 46)
    scene.dash = action(root, "Dash", nil, 43, 261, 53, 45)
    scene.joystick = action(root, "JoystickFixture", nil, 22, 320, 82, 82)
    scene.jump = action(root, "Jump", nil, 817, 130, 58, 47)
    scene.block = action(root, "Block", nil, 801, 235, 62, 46)
    scene.punch = action(root, "Punch", nil, 821, 306, 57, 44)
    scene.bar = bar
    return scene
end

local scene = makeScene()
local app = assert(launch(), table.concat(warnings, " | "))
mock:flush()
local ui, uis = app.ui, mock.services.UserInputService
ui.onboarding.skip.Activated:Fire()
mock:flush()
check(app.editing and ui.canvas.Visible and not ui.onboarding:isActive(), "bundled editor opens on the six-finger fixture")

local function begin(object, x, y)
    local rect = shape(object)
    local input = {UserInputType = Enum.UserInputType.Touch,
        Position = mock.vec(x or rect.x + rect.w / 2, y or rect.y + rect.h / 2)}
    object.InputBegan:Fire(input)
    return input
end
local function canvasPress(object)
    local rect = shape(object)
    return begin(ui.canvas, rect.x + rect.w / 2, rect.y + rect.h / 2)
end
local function finish(input)
    uis.InputEnded:Fire(input)
    mock:flush()
end
local function tap(object) finish(canvasPress(object)) end
local function drag(object, dx, dy)
    local finger = canvasPress(object)
    finger.Position = mock.vec(finger.Position.X + dx, finger.Position.Y + dy)
    uis.InputChanged:Fire(finger)
    finish(finger)
end
local function selectedObject()
    local record = app.selection[1] and app.discovery:get(app.selection[1])
    return record and record.object
end

local first, second = scene.cards[1], scene.cards[2]
local firstBefore, secondBefore = shape(first.root), shape(second.root)
tap(first.detail)
check(selectedObject() == first.root and app:selectionScopes().current == "whole", "a visual child selects the complete Sub Zero control")
ui:setCollapsed(true)
drag(first.detail, -11, 13)
check(near(first.root.AbsolutePosition.X, firstBefore.x - 11) and sameRect(second.root, secondBefore)
    and #app.history.past == 1, "independent drag moves the actual ability root without moving its neighbor")
ui.multiButton.Activated:Fire()
for i = 2, #scene.cards do tap(scene.cards[i].detail) end
check(#app.selection == 4 and app:arrangeInfo().kind == "free", "touch multi-select finds four independently movable ability roots")
ui:setCollapsed(false)
check(ui.arrangeButton.Visible and ui.arrangeButton.Interactable, "Quick Edit exposes Arrange for the four complete controls")
local draggedBefore = shape(first.root)
ui.arrangeButton.Activated:Fire()
local arrange = ui.arrangeDialog
check(arrange and arrange.plan and #arrange.markers == 4 and sameRect(first.root, draggedBefore),
    "Arrange shows four ghost bounds without writing the authored controls")
ui.dialogActions.Cancel.Activated:Fire()
check(not ui.arrangeDialog and sameRect(first.root, draggedBefore) and #app.history.past == 1, "Cancel removes preview without an undo entry")
ui.arrangeButton.Activated:Fire()
arrange = ui.arrangeDialog
arrange.gapX.object:FindFirstChild("Increase").Activated:Fire()
arrange.gapY.object:FindFirstChild("Increase").Activated:Fire()
arrange.equalSize.Activated:Fire()
local planned = arrange.plan
check(planned.columns == 2 and planned.rows == 2 and planned.gapX == 10 and planned.gapY == 10
    and planned.equalSize and sameRect(first.root, draggedBefore), "spacing and size controls update only the two-by-two preview")
ui.dialogActions.Apply.Activated:Fire()
mock:flush()
check(not ui.arrangeDialog and #app.history.past == 2, "Apply verifies this arrangement as one undoable transaction")
for i, card in ipairs(scene.cards) do
    check(sameRect(card.root, planned.rects[i]), "verified layout matches planned cell " .. i)
end
app:undo(); mock:flush()
check(sameRect(first.root, draggedBefore), "Undo restores the pre-arrangement ability placement")
app:redo(); mock:flush()
check(sameRect(first.root, planned.rects[1]), "Redo restores the verified arrangement")
ui.multiButton.Activated:Fire()
ui:setCollapsed(true)

local moves = {{scene.ultimate, -58, -49}, {scene.dash, -25, -85}, {scene.block, 6, -42}, {scene.punch, 55, -83}}
for _, move in ipairs(moves) do
    local button, dx, dy = move[1], move[2], move[3]
    local before = shape(button)
    drag(button, dx, dy)
    check(near(button.AbsolutePosition.X, before.x + dx) and near(button.AbsolutePosition.Y, before.y + dy),
        button.Name .. " can be independently placed beside or away from the abilities")
end
local saved = {}
for _, button in ipairs(scene.buttons) do saved[button] = shape(button) end
ui.saveButton.Activated:Fire()
mock:flush()
check(not app.dirty and files["HeavenlyAxis-v3.json"], "Save checkpoints the complete mixed-control arrangement")
ui.doneButton.Activated:Fire()
check(not app.editing and not ui.canvas.Visible and ui.launcher.Visible, "Done releases the editing canvas before game activation")

local function fixtureTap(x, y)
    -- This helper simulates native hit routing at the measured bounds. The
    -- original GuiButton handlers, which the editor does not own, are intact.
    if app.editing or ui.canvas.Visible then return false end
    for _, button in ipairs(scene.buttons) do
        if button.Active and contains(button, x, y) then button.Activated:Fire(); return true end
    end
    return false
end
local arranged = planned.rects[4]
check(fixtureTap(arranged.x + arranged.w / 2, arranged.y + arranged.h / 2) and scene.activations[1] == "Frost Burst",
    "mock hit routing reaches the original Frost Burst activation handler at its relocated bounds")
check(not fixtureTap(615, 300), "the fixture's right-thumb camera area is unoccupied")
finish(begin(ui.launcher))
check(app.editing and app.ui == ui and sameRect(scene.cards[4].root, arranged), "launcher reopens with the same arranged HUD")

local savedInOrder = {}
for index, button in ipairs(scene.buttons) do savedInOrder[index] = saved[button] end
app:Destroy()
scene.screen:Destroy()
scene = makeScene()
app = assert(coldLoad(), table.concat(warnings, " | "))
mock:flush()
for index, button in ipairs(scene.buttons) do
    check(sameRect(button, savedInOrder[index]), "recreated fixture restores " .. button.Name .. " from the saved profile")
end
app:select(app.discovery.byObject[scene.cards[4].root].key, false)
app:resetAll(); mock:flush()
check(#app.selection == 0 and not app.ui.selectionBounds.Visible and sameRect(scene.cards[1].root, firstBefore)
    and env.__HEAVENLY_AXIS_V3 == app, "Reset All restores original geometry and clears selection in the rebuilt fixture")
app:Destroy()
scene.screen:Destroy()
mock:flush()
check(mock.activeConnections == 0 and #warnings == 0, "fixture and bundled editor release their connections cleanly")

return checks
