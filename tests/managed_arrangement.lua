-- The fixture models reflow separately from the editor's planner. GuiObject
-- position/size remain authored values even when the layout changes its cells.
local mock = require("support/Roblox").new(960, 440)
local Config = require("Config")
local checks = 0
local function check(value, message) checks = checks + 1; assert(value, message) end
local function make(class, name, parent, props)
    local object = Instance.new(class)
    object.Name = name
    for key, value in pairs(props or {}) do object[key] = value end
    object.Parent = parent
    return object
end
local files, payloads = {}, {}
function mock.services.HttpService:JSONEncode(value)
    payloads[#payloads + 1] = value
    return ('{"id":%d}'):format(#payloads)
end
function mock.services.HttpService:JSONDecode(text)
    return assert(payloads[tonumber(text:match('^%{"id":(%d+)%}$'))])
end
local env = {isfile = function(path) return files[path] ~= nil end,
    readfile = function(path) return assert(files[path]) end,
    writefile = function(path, value) files[path] = value end,
    delfile = function(path) files[path] = nil end}
local warnings = {}
game, task = mock.game, mock.task
getgenv = function() return env end
warn = function(message) warnings[#warnings + 1] = tostring(message) end
local layoutOwners, mismatch = {}, nil
function mock.layoutOf(object)
    local parent = object.Parent
    local controller = layoutOwners[parent]
    if not controller or not object:IsA("GuiObject") then return end
    local index = 0
    for _, child in ipairs(parent:GetChildren()) do
        if child:IsA("GuiObject") and child.LayoutOrder < object.LayoutOrder then index = index + 1 end
    end
    local origin, extent = parent.AbsolutePosition, parent.AbsoluteSize
    local vertical, col, row = controller.FillDirection == Enum.FillDirection.Vertical
    local width, height, dx, dy = object.Size.X.Offset, object.Size.Y.Offset, 0, 0
    if controller.ClassName == "UIGridLayout" then
        width = controller.CellSize.X.Scale * extent.X + controller.CellSize.X.Offset
        height = controller.CellSize.Y.Scale * extent.Y + controller.CellSize.Y.Offset
        dx, dy = controller.CellPadding.X.Offset, controller.CellPadding.Y.Offset
        local cap = controller.FillDirectionMaxCells
        if vertical then col, row = math.floor(index / cap), index % cap
        else col, row = index % cap, math.floor(index / cap) end
    else
        dx, dy = controller.Padding.Offset, controller.Padding.Offset
        if vertical then col, row = 0, index
        elseif controller.Wraps then
            local cap = math.max(1, math.floor((extent.X + dx) / (width + dx)))
            col, row = index % cap, math.floor(index / cap)
        else col, row = index, 0 end
    end
    return {x = origin.X + col * (width + dx) + (object == mismatch and 12 or 0),
        y = origin.Y + row * (height + dy), w = width, h = height}
end
local function scene()
    local screen = make("ScreenGui", "ManagedFixtures", mock.playerGui)
    local function bar(name, x, w, class, properties)
        local owner = make("Frame", name, screen, {Position = UDim2.fromOffset(x, 155), Size = UDim2.fromOffset(w, 179)})
        properties.FillDirection, properties.SortOrder = Enum.FillDirection.Horizontal, Enum.SortOrder.LayoutOrder
        properties.HorizontalAlignment, properties.VerticalAlignment = Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top
        local layout = make(class, "AbilityLayout", owner, properties)
        layoutOwners[owner] = layout
        local children = {}
        for index = 1, 4 do
            children[index] = make("TextButton", "Ability" .. index, owner, {Size = UDim2.fromOffset(44, 44),
                Position = UDim2.fromOffset(index, 3), LayoutOrder = index, Text = "Ability " .. index, Active = true})
        end
        return owner, layout, children
    end
    local grid, gridLayout, slots = bar("AbilityGrid", 165, 244, "UIGridLayout", {CellSize = UDim2.fromOffset(48, 48),
        CellPadding = UDim2.fromOffset(6, 6), FillDirectionMaxCells = 4, StartCorner = Enum.StartCorner.TopLeft})
    local wrap, list = bar("WrappingList", 520, 125, "UIListLayout", {Wraps = false, Padding = UDim.new(0, 8),
        HorizontalFlex = Enum.UIFlexAlignment.None, VerticalFlex = Enum.UIFlexAlignment.None,
        ItemLineAlignment = Enum.ItemLineAlignment.Automatic})
    return screen, grid, gridLayout, slots, wrap, list
end
local function open(path)
    local app = assert(assert(loadfile(path))(), table.concat(warnings, " | "))
    mock:flush()
    if app.ui.onboarding:isActive() then app.ui.onboarding.skip.Activated:Fire() end
    return app
end
local screen, grid, controller, slots, wrap, list = scene()
local app = open("dist/HeavenlyAxis.lua")
local function key(object) return assert(app.discovery.byObject[object]).key end
local rootKey = key(grid)
local function select(object) app:selectMany({key(object)}) end
select(slots[1])
local child = app:arrangeInfo()
check(not child.supported and child.barKey == rootKey and not app:capability(key(slots[1]), "move").supported,
    "the layout owns child position, and explicit bar selection is offered")
check(app.ui.arrangeButton.Text == "Arrange bar" and app.ui.arrangeButton.Visible, "Quick Edit exposes the bar action beside its slot")
app.ui.arrangeButton.Activated:Fire()
check(app.selection[1] == rootKey and app.ui.arrangeDialog.info.count == 4 and controller.FillDirectionMaxCells == 4,
    "Arrange bar intentionally selects the owner and previews all four cells before changing it")
app.ui:closeModal()
check(app:arrangeInfo().kind == "managed" and app:arrangeInfo().count == 4, "the selected grid reflects its complete scope")
local opts = {mode = "grid", columns = 2, gapX = 8, gapY = 9, cellWidth = 44, cellHeight = 43}
local position, size = slots[1].Position, slots[1].Size
local plan = assert(app:previewArrange(opts))
check(plan.kind == "managed" and plan.columns == 2 and plan.rows == 2 and controller.FillDirectionMaxCells == 4,
    "managed preview computes two columns without applying writes")
local oldGridPosition = grid.Position
grid.Position = UDim2.fromOffset(175, 155)
check(not app:applyArrange(opts, nil, plan) and controller.FillDirectionMaxCells == 4,
    "a changed geometry invalidates the displayed plan")
grid.Position = oldGridPosition
local completed
check(app:applyArrange(opts, function(ok) completed = ok end, plan), "the grid awaits stabilized observation")
local camera = mock.services.Workspace.CurrentCamera
camera.ViewportSize = mock.vec(950, 440)
camera.changed:Fire()
mock:flush()
check(completed == false and controller.FillDirectionMaxCells == 4 and #app.history.past == 0,
    "a viewport change cancels an unsettled arrangement and leaves its original settings")
check(app:applyArrange(opts, function(ok) completed = ok end, plan), "the preview can be applied explicitly")
mock:flush()
check(completed and controller.FillDirectionMaxCells == 2 and controller.CellSize.Y.Offset == 43
    and slots[1].Position == position and slots[1].Size == size and slots[3].AbsolutePosition.Y > slots[1].AbsolutePosition.Y,
    "managed change verifies reflow using controller properties and preserves authored child geometry")
local saved = app:getState().layout[rootKey]
check(Config.validateLayout({[rootKey] = saved}) and saved.arrangement.class == "UIGridLayout" and #saved.arrangement.members == 4
    and #app.history.past == 1, "one verified managed transaction stores validated membership-aware data")
local Util = require("Util")
local forged = Util.copy(saved.arrangement)
forged.members[1] = "DifferentOwner:Frame:1/Ability:TextButton:1"
check(not Config.validateArrangement(forged, rootKey), "configuration refuses unrelated or nested members in a preset")
local report = assert(app:layerDetails(rootKey))
check(report:find("AbilityLayout", 1, true) and report:find("requested", 1, true) and report:find("actual", 1, true)
    and report:find("Gameplay touch region · Unverified", 1, true), "diagnostics report verified bounds separately from touch")
app:undo(); mock:flush()
check(controller.FillDirectionMaxCells == 4 and controller.CellSize.Y.Offset == 48, "Undo restores authored layout properties")
app:redo(); mock:flush()
check(controller.FillDirectionMaxCells == 2 and controller.CellPadding.Y.Offset == 9, "Redo reapplies the same managed preset")
local extra = make("TextButton", "Other", grid, {Size = UDim2.fromOffset(45, 45), LayoutOrder = 5})
mock:flush()
check(controller.FillDirectionMaxCells == 4, "adding a different managed member releases the old preset")
extra:Destroy(); mock:flush()
check(controller.FillDirectionMaxCells == 2, "exact roster recovery reapplies the saved working arrangement")
local competing = make("UIListLayout", "AlternatingLayout", grid)
mock:flush()
check(controller.FillDirectionMaxCells == 4 and not app:arrangeInfo().supported,
    "introducing a second layout releases the owned preset without editing the new controller")
competing:Destroy(); mock:flush()
check(controller.FillDirectionMaxCells == 2, "removing a competing layout restores the exact preset")
app:save(); mock:flush()
check(files["HeavenlyAxis-v3.json"] and not app.dirty, "managed changes can be checkpointed to storage")
app:Destroy(); screen:Destroy()
layoutOwners = {}
screen, grid, controller, slots, wrap, list = scene()
app = open("Source")
check(controller.FillDirectionMaxCells == 2 and controller.CellPadding.Y.Offset == 9,
    "a fresh release restores the preset only on the exact recreated managed roster")
select(grid)
app:reset(); mock:flush()
check(controller.FillDirectionMaxCells == 4 and not app:getState().layout[key(grid)].arrangement,
    "Reset Element restores the selected bar's original layout and removes its active stored preset")
app:undo(); mock:flush()
check(controller.FillDirectionMaxCells == 2, "Undo of Reset Element restores the preset")
select(wrap)
local wrapSpec = {mode = "grid", columns = 2, gapX = 8, gapY = 8}
local wrapPlan = assert(app:previewArrange(wrapSpec))
check(wrapPlan.rows == 2 and not list.Wraps and app:applyArrange(wrapSpec, nil, wrapPlan),
    "a compatible existing plain list offers a fit-checked wrapping layout")
mock:flush()
check(list.Wraps, "the verified list operation uses the documented Wraps property")
app:resetAll(); mock:flush()
check(not list.Wraps and controller.FillDirectionMaxCells == 4 and #app.selection == 0 and not app.ui.selectionBounds.Visible,
    "Reset All restores both types of layout and deselects everything")
app:undo(); mock:flush()
check(list.Wraps and controller.FillDirectionMaxCells == 2 and #app.selection == 0, "Undo replays both layouts without reselecting")
select(grid)
local failed
local rollbackSpec = {mode = "grid", columns = 2, cellWidth = 39, cellHeight = 43}
local rollbackPlan = assert(app:previewArrange(rollbackSpec))
local beforeHistory = #app.history.past
check(app:applyArrange(rollbackSpec, function(ok) failed = ok == false end, rollbackPlan), "verification waits for client layout")
mismatch = slots[4]
mock:flush()
check(failed and controller.CellSize.X.Offset == 44 and #app.history.past == beforeHistory and not app:arrangeInfo().supported,
    "a persistent geometry mismatch rolls back the controller and blocks repeated attempts")
app:Destroy(); screen:Destroy()
return checks
