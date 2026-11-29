-- Operates only on existing, uniquely identified layout controllers. Geometry
-- is predicted and observed in canvas coordinates, with no writes to members.
local Arrangement = require("Arrangement")
local Config = require("Config")
local Coordinates = require("Coordinates")
local Geometry = require("Geometry")
local Identity = require("Identity")
local Util = require("Util")

local TransformArrangement = {}
TransformArrangement.__index = TransformArrangement

local allowed = {
    UIGridLayout = {"FillDirection", "FillDirectionMaxCells", "CellSize", "CellPadding"},
    UIListLayout = {"FillDirection", "Wraps", "Padding"},
}
local layouts = {UIGridLayout = true, UIListLayout = true, UITableLayout = true, UIPageLayout = true}
local constraints = {UIScale = true, UISizeConstraint = true, UIAspectRatioConstraint = true, UIFlexItem = true}
local tolerance = 1.5

local function enumName(value)
    return value and tostring(value):match("[^.]+$")
end

local function controllerFor(owner, siblings)
    local controller
    for _, child in ipairs(siblings or owner:GetChildren()) do
        if layouts[child.ClassName] or child:IsA("UILayout") then
            if controller then return nil, "Multiple layouts control this container." end
            controller = child
        end
    end
    if not controller or not allowed[controller.ClassName] then return nil, "Select a container with an existing grid or list layout." end
    return controller
end

local function rectSize(rect)
    return rect and Util.finite(rect.x) and Util.finite(rect.y) and Util.finite(rect.w) and Util.finite(rect.h)
        and rect.w > 0 and rect.h > 0
end

local function layoutState(controller)
    local state = {}
    for _, field in ipairs(allowed[controller.ClassName]) do
        local value = controller[field]
        if field == "FillDirection" then value = enumName(value)
        elseif field == "CellPadding" or field == "CellSize" then
            value = {xs = value.X.Scale, xo = value.X.Offset, ys = value.Y.Scale, yo = value.Y.Offset}
        elseif field == "Padding" then value = {scale = value.Scale, offset = value.Offset} end
        if value == nil then error("Layout property unavailable") end
        state[field] = value
    end
    return state
end

local function nonzeroAngle(object)
    local degrees = object.AbsoluteRotation or object.Rotation or 0
    return not Util.finite(degrees) or math.abs(degrees % 360) > .001
end

local function innerRect(owner, siblings)
    local rect = Coordinates.rect(owner)
    if not rectSize(rect) then return nil, "The container has no usable bounds." end
    local padding
    for _, child in ipairs(siblings) do
        if child.ClassName == "UIPadding" then
            if padding then return nil, "The container has conflicting padding." end
            padding = child
        end
    end
    if padding then
        local function pixels(ud, length) return ud.Scale * length + ud.Offset end
        local l, r = pixels(padding.PaddingLeft, rect.w), pixels(padding.PaddingRight, rect.w)
        local t, b = pixels(padding.PaddingTop, rect.h), pixels(padding.PaddingBottom, rect.h)
        rect = {x = rect.x + l, y = rect.y + t, w = rect.w - l - r, h = rect.h - t - b}
        if not rectSize(rect) then return nil, "The container has no usable area inside its padding." end
    end
    return rect
end

function TransformArrangement.new(discovery)
    return setmetatable({discovery = discovery, originals = setmetatable({}, {__mode = "k"}),
        owned = setmetatable({}, {__mode = "k"}), owners = setmetatable({}, {__mode = "kv"}),
        failures = setmetatable({}, {__mode = "k"})}, TransformArrangement)
end

function TransformArrangement:_read(record)
    if not record or record.descriptor.ambiguous then return nil, "Select a uniquely identified container." end
    local owner = record.object
    if not owner.Parent or owner:IsA("ScrollingFrame") or nonzeroAngle(owner)
        or (owner.AutomaticSize and enumName(owner.AutomaticSize) ~= "None") then
        return nil, "Rotated, scrolling, or automatically sized containers need their original layout."
    end
    local siblings = owner:GetChildren()
    local controller, reason = controllerFor(owner, siblings)
    if not controller then return nil, reason end
    local scaleCheck = owner
    while scaleCheck and scaleCheck ~= self.discovery.root and scaleCheck:IsA("GuiObject") do
        for _, child in ipairs(scaleCheck == owner and siblings or scaleCheck:GetChildren()) do
            if child.ClassName == "UIScale" and child.Scale ~= 1 then return nil, "This container uses a UI scale that cannot be predicted safely." end
        end
        scaleCheck = scaleCheck.Parent
    end
    local rect, problem = innerRect(owner, siblings)
    if not rect then return nil, problem end
    local ordered, roster = {}, {}
    local children, siblingCache = {[owner] = siblings}, {}
    for index, child in ipairs(siblings) do
        if child:IsA("GuiObject") then
            if #ordered >= 48 then return nil, "This layout manages too many controls to preview safely." end
            if child.Visible == false or nonzeroAngle(child) or (child.AutomaticSize and enumName(child.AutomaticSize) ~= "None") then
                return nil, "Make every managed control visible and keep its original rotation and automatic size."
            end
            for _, nested in ipairs(child:GetChildren()) do
                if constraints[nested.ClassName] then return nil, "A managed member uses a scale, size constraint, or flex modifier." end
            end
            local descriptor = Identity.descriptor(child, self.discovery.root, children, siblingCache)
            local cell = Coordinates.rect(child)
            if not descriptor or descriptor.ambiguous or not rectSize(cell) then
                return nil, "Every managed control needs a unique path and readable geometry."
            end
            local key = Identity.key(descriptor)
            ordered[#ordered + 1] = {object = child, rect = cell, key = key, order = child.LayoutOrder or 0, index = index}
            roster[#roster + 1] = key
        end
    end
    if #ordered < 2 then return nil, "This layout needs at least two visible controls." end
    local sort = enumName(controller.SortOrder)
    table.sort(ordered, function(a, b)
        if sort ~= "Name" and a.order ~= b.order then return a.order < b.order end
        if sort == "Name" and a.object.Name ~= b.object.Name then return a.object.Name < b.object.Name end
        return a.index < b.index
    end)
    table.sort(roster)
    local state = layoutState(controller)
    local metrics = {class = controller.ClassName, name = controller.Name, rect = rect, members = {},
        horizontalAlignment = enumName(controller.HorizontalAlignment), verticalAlignment = enumName(controller.VerticalAlignment)}
    if controller.ClassName == "UIGridLayout" then
        metrics.startCorner = enumName(controller.StartCorner)
        metrics.cellSize, metrics.cellPadding = state.CellSize, state.CellPadding
        metrics.cellWidth, metrics.cellHeight = state.CellSize.xs * rect.w + state.CellSize.xo, state.CellSize.ys * rect.h + state.CellSize.yo
        metrics.gapX, metrics.gapY = state.CellPadding.xs * rect.w + state.CellPadding.xo, state.CellPadding.ys * rect.h + state.CellPadding.yo
    else
        metrics.horizontalFlex, metrics.verticalFlex = enumName(controller.HorizontalFlex), enumName(controller.VerticalFlex)
        metrics.itemLineAlignment, metrics.padding = enumName(controller.ItemLineAlignment), state.Padding
        local extent = state.FillDirection == "Vertical" and rect.h or rect.w
        local gap = state.Padding.scale * extent + state.Padding.offset
        metrics.gapX, metrics.gapY = gap, gap
    end
    for index, item in ipairs(ordered) do metrics.members[index] = item.rect end
    return {controller = controller, owner = owner, ordered = ordered, roster = roster, state = state, metrics = metrics}
end

local function publicModel(context, plan)
    local metrics, keys = context.metrics, {}
    for index, item in ipairs(context.ordered) do keys[index] = item.key end
    local modes = {"row", "column", "grid"}
    return {class = metrics.class, name = metrics.name, controller = context.controller, keys = keys, count = #keys, modes = modes,
        canSize = metrics.class == "UIGridLayout", rects = plan and plan.rects or metrics.members,
        columns = plan and plan.columns or math.min(2, #keys), rows = plan and plan.rows or math.ceil(#keys / 2),
        gapX = plan and plan.gapX or metrics.gapX, gapY = plan and plan.gapY or metrics.gapY,
        cellWidth = plan and plan.cellWidth or metrics.cellWidth, cellHeight = plan and plan.cellHeight or metrics.cellHeight}
end

function TransformArrangement:inspect(record, spec)
    local ran, context, reason = pcall(self._read, self, record)
    if not ran then return nil, "The layout and its children could not be read." end
    if not context then return nil, reason end
    if self.failures[context.controller] then return nil, self.failures[context.controller] end
    if context.metrics.class == "UIListLayout" then
        for _, field in ipairs({"horizontalFlex", "verticalFlex", "itemLineAlignment"}) do
            local value = context.metrics[field]
            if value ~= nil and value ~= "None" and value ~= "Automatic" then
                return nil, "This list uses flex or custom line alignment. Its layout must stay intact."
            end
        end
    end
    local plan
    if spec then
        plan, reason = Arrangement.managed(context.metrics, spec)
        if not plan then return nil, reason end
    end
    return publicModel(context, plan), nil, context, plan
end

function TransformArrangement:prepare(record, spec, authored)
    if not spec then
        local controller = self.owners[record.object]
        local original = controller and controller.Parent == record.object and self.originals[controller]
        if not original or not self.owned[controller] then return nil end
        local readable, before = pcall(layoutState, controller)
        if not readable then return nil, "The original layout properties are unavailable." end
        return {controller = controller, owner = record.object, before = before, after = original, previousOwned = self.owned[controller]}
    end
    local model, reason, context, plan = self:inspect(record, spec)
    if not model then return nil, reason end
    local normalized = {
        class = context.metrics.class, name = context.metrics.name, mode = plan.mode, members = context.roster,
        columns = plan.mode == "grid" and plan.columns or nil,
    }
    local properties = plan.properties
    if normalized.class == "UIGridLayout" then
        if spec.gapX ~= nil then normalized.gapX = plan.gapX end
        if spec.gapY ~= nil then normalized.gapY = plan.gapY end
        if spec.cellWidth ~= nil then normalized.cellWidth = plan.cellWidth or plan.width end
        if spec.cellHeight ~= nil then normalized.cellHeight = plan.cellHeight or plan.height end
    elseif properties.Padding then
        normalized.gapX, normalized.gapY = properties.Padding.offset, properties.Padding.offset
    end
    if not authored and (not Config.validateArrangement(spec, record.key)
        or spec.class ~= normalized.class or spec.name ~= normalized.name or not Util.equal(spec.members, context.roster)) then
        return nil, "The saved preset belongs to a different layout or set of managed controls."
    end
    if not Config.validateArrangement(normalized, record.key) then return nil, "The arrangement is outside the supported limits." end
    local controller = context.controller
    self.originals[controller] = self.originals[controller] or context.state
    return {controller = controller, owner = context.owner, before = context.state, after = properties,
        record = record, prior = context.ordered, spec = authored and normalized or spec, previousOwned = self.owned[controller]}
end

local function equivalent(value, target)
    if type(target) == "number" then return Util.finite(value) and math.abs(value - target) <= .00001 end
    if type(target) == "table" then
        if type(value) ~= "table" then return false end
        for key, item in pairs(target) do if not equivalent(value[key], item) then return false end end
        return true
    end
    return value == target
end

local function write(controller, values, tryAll)
    local ok, actual = pcall(layoutState, controller)
    if not ok then return false end
    for _, field in ipairs(allowed[controller.ClassName]) do
        local value = values[field]
        if value ~= nil and not equivalent(actual[field], value) then
            if field == "FillDirection" then value = Enum.FillDirection[value]
            elseif field == "CellPadding" or field == "CellSize" then value = UDim2.new(value.xs, value.xo, value.ys, value.yo)
            elseif field == "Padding" then value = UDim.new(value.scale, value.offset) end
            local set = pcall(function() controller[field] = value end)
            if not set and not tryAll then return false end
        end
    end
    local read, observed = pcall(layoutState, controller)
    return read and equivalent(observed, values)
end

function TransformArrangement:write(change)
    if change.controller.Parent ~= change.owner then return false end
    return write(change.controller, change.after)
end

function TransformArrangement:commit(change)
    self.owned[change.controller] = change.spec or nil
    self.owners[change.owner] = change.spec and change.controller or nil
end

function TransformArrangement:rollback(change)
    self.owned[change.controller] = change.previousOwned
    if change.controller.Parent ~= change.owner then return true end
    self.owners[change.owner] = change.previousOwned and change.controller or nil
    return write(change.controller, change.before, true)
end

function TransformArrangement:markFailed(change, reason)
    if change.spec and change.controller.Parent == change.owner then self.failures[change.controller] = reason end
end

function TransformArrangement:needsCheck(record, spec)
    local ok, controller = pcall(controllerFor, record.object)
    local previous = self.owners[record.object]
    if not ok or not controller then return previous and previous.Parent == record.object end
    if self.failures[controller] then return false end
    local prepared, current = pcall(self._read, self, record)
    local owned = self.owned[controller]
    if not owned then
        return prepared and current ~= nil and current.metrics.class == spec.class and current.metrics.name == spec.name
            and Util.equal(current.roster, spec.members) and Arrangement.managed(current.metrics, spec) ~= nil
    end
    return not prepared or not current or not Util.equal(current.roster, spec.members) or not Util.equal(owned, spec)
end

function TransformArrangement:observe(change)
    if change.controller.Parent ~= change.owner then return "The layout controller changed during editing.", "environment" end
    local readable, observed = pcall(layoutState, change.controller)
    if not readable or not equivalent(observed, change.after) then return "The game replaced the arranged layout properties.", "arrangement" end
    if not change.spec then return end
    local ran, current = pcall(self._read, self, change.record)
    if not ran or not current or current.controller ~= change.controller or not Util.equal(current.roster, change.spec.members) then
        return "The managed controls changed before the arrangement could be verified.", "environment"
    end
    local plan = Arrangement.managed(current.metrics, change.spec)
    change.actual = Geometry.bounds(current.metrics.members)
    change.requested = plan and plan.bounds
    if not plan or #plan.rects ~= #current.ordered then return "The arranged controls no longer fit the container.", "geometry" end
    local area = current.metrics.rect
    for _, rect in ipairs(current.metrics.members) do
        if rect.x < area.x - tolerance or rect.y < area.y - tolerance
            or rect.x + rect.w > area.x + area.w + tolerance or rect.y + rect.h > area.y + area.h + tolerance then
            return "The resulting layout extended beyond the container.", "geometry"
        end
    end
    if not Arrangement.matches(plan, current.metrics.members, tolerance) then return "The rendered layout did not match the arrangement preview.", "geometry" end
end

return TransformArrangement
