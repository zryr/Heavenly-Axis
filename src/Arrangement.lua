-- Pure arrangement plans. The caller establishes complete-control eligibility and owns writes.
local Geometry = require("Geometry")
local Util = require("Util")

local Arrangement = {}
local MAX_CONTROLS = 128
local DEFAULT_GAP = 8
local MATCH_TOLERANCE = 1.5

local function bounded(value, maximum)
    return Util.finite(value) and value >= 0 and value <= maximum
end

local function supportedRects(rects)
    if type(rects) ~= "table" or #rects < 2 or #rects > MAX_CONTROLS then return false end
    for index = 1, #rects do
        local rect = rects[index]
        if not Geometry.valid(rect) or rect.w > Geometry.MAX_SIZE or rect.h > Geometry.MAX_SIZE
            or math.abs(rect.x) > Geometry.MAX_SIZE or math.abs(rect.y) > Geometry.MAX_SIZE then return false end
    end
    return true
end

local function shape(spec, count)
    local mode = spec.mode or "grid"
    if mode == "row" then return mode, count, 1 end
    if mode == "column" then return mode, 1, count end
    if mode ~= "grid" then return nil, "Choose a row, column, or grid." end
    local columns = spec.columns or 2
    if not bounded(columns, count) or columns < 1 or columns % 1 ~= 0 then
        return nil, "Enter a whole column count from 1 to " .. count .. "."
    end
    local rows = math.ceil(count / columns)
    if spec.rows and spec.rows ~= rows then return nil, "The requested row count does not fit this selection." end
    return mode, columns, rows
end

local function orderOf(rects, selectionOrder)
    local indices, centers = {}, {}
    for index, rect in ipairs(rects) do
        indices[index] = index
        centers[index] = Geometry.center(rect)
    end
    if selectionOrder then return indices end
    local function byX(a, b)
        local left, right = centers[a].x, centers[b].x
        if left == right then return a < b end
        return left < right
    end
    table.sort(indices, function(a, b)
        local y1, y2 = centers[a].y, centers[b].y
        if y1 == y2 then return byX(a, b) end
        return y1 < y2
    end)
    local result, row, first = {}, {}, nil
    local function appendRow()
        table.sort(row, byX)
        for _, index in ipairs(row) do result[#result + 1] = index end
        row = {}
    end
    for _, index in ipairs(indices) do
        if not first or centers[index].y - centers[first].y > math.max(2, math.min(rects[index].h, rects[first].h) / 2) then
            appendRow()
            first = index
        end
        row[#row + 1] = index
    end
    appendRow()
    return result
end

local function alignment(value)
    local name = tostring(value):match("[^%.]+$")
    if name == "start" or name == "Left" or name == "Top" then return 0 end
    if name == "end" or name == "Right" or name == "Bottom" then return 1 end
    return .5
end

local function starts(sizes, gap)
    local origins, position = {}, 0
    for index, size in ipairs(sizes) do
        origins[index] = position
        position = position + size + gap
    end
    return origins, position - gap
end

local function mean(rects)
    local x, y = 0, 0
    for _, item in ipairs(rects) do
        x = x + item.x + item.w / 2
        y = y + item.y + item.h / 2
    end
    return x / #rects, y / #rects
end

local function looksWithin(area, rect)
    return rect.w <= area.w + .001 and rect.h <= area.h + .001
end

function Arrangement.plan(rects, spec, area)
    if not supportedRects(rects) then return nil, "Select at least two available complete controls." end
    if spec and type(spec) ~= "table" then return nil, "The arrangement options are unavailable." end
    spec = spec or {}
    if area and not Geometry.valid(area) then return nil, "The usable screen area is unavailable." end
    local count = #rects
    local mode, columns, rows = shape(spec, count)
    if not mode then return nil, columns end
    local gapX, gapY = spec.gapX or DEFAULT_GAP, spec.gapY or DEFAULT_GAP
    if not bounded(gapX, Geometry.MAX_SIZE) or not bounded(gapY, Geometry.MAX_SIZE) then
        return nil, "Spacing must be finite and non-negative."
    end

    local order = orderOf(rects, spec.order == "selection")
    local widthByColumn, heightByRow, maxWidth, maxHeight = {}, {}, 0, 0
    for slot, index in ipairs(order) do
        local column, row = (slot - 1) % columns + 1, math.floor((slot - 1) / columns) + 1
        local rect = rects[index]
        widthByColumn[column] = math.max(widthByColumn[column] or 0, rect.w)
        heightByRow[row] = math.max(heightByRow[row] or 0, rect.h)
        maxWidth, maxHeight = math.max(maxWidth, rect.w), math.max(maxHeight, rect.h)
    end
    local equalSize = spec.equalSize == true
    if equalSize then
        maxWidth, maxHeight = math.max(maxWidth, Geometry.MIN_SIZE), math.max(maxHeight, Geometry.MIN_SIZE)
        for column = 1, columns do widthByColumn[column] = maxWidth end
        for row = 1, rows do heightByRow[row] = maxHeight end
    end
    local offsetX, totalW = starts(widthByColumn, gapX)
    local offsetY, totalH = starts(heightByRow, gapY)
    if area and not looksWithin(area, {w = totalW, h = totalH}) then
        return nil, "This arrangement does not fit the usable screen. Reduce spacing or use a different shape."
    end
    local alignedX, alignedY, result = alignment(spec.alignX), alignment(spec.alignY), {}
    for slot, index in ipairs(order) do
        local column, row = (slot - 1) % columns + 1, math.floor((slot - 1) / columns) + 1
        local width = equalSize and maxWidth or rects[index].w
        local height = equalSize and maxHeight or rects[index].h
        result[index] = {x = offsetX[column] + (widthByColumn[column] - width) * alignedX,
            y = offsetY[row] + (heightByRow[row] - height) * alignedY, w = width, h = height}
    end
    local oldX, oldY = mean(rects)
    if spec.anchor then
        if type(spec.anchor) ~= "table" or not Util.finite(spec.anchor.x) or not Util.finite(spec.anchor.y) then
            return nil, "Arrangement position is unavailable."
        end
        oldX, oldY = spec.anchor.x, spec.anchor.y
    end
    local newX, newY = mean(result)
    local x, y = oldX - newX, oldY - newY
    local clamped = false
    if area then
        local boundedX = math.max(area.x, math.min(x, area.x + area.w - totalW))
        local boundedY = math.max(area.y, math.min(y, area.y + area.h - totalH))
        clamped = x ~= boundedX or y ~= boundedY
        x, y = boundedX, boundedY
    end
    for index, rect in ipairs(result) do result[index] = Geometry.translate(rect, x, y) end
    return {rects = result, count = count, columns = columns, rows = rows, bounds = Geometry.bounds(result),
        mode = mode, gapX = gapX, gapY = gapY, order = order, clamped = clamped, equalSize = equalSize}
end

Arrangement.independent = Arrangement.plan

local function cornerFlags(value)
    local name = tostring(value):match("[^%.]+$")
    return name == "TopRight" or name == "BottomRight", name == "BottomLeft" or name == "BottomRight"
end

local function axes(first, second, raw, rawFirst, rawSecond, scale)
    local firstOffset, secondOffset
    if first ~= nil then firstOffset = math.floor(first / scale + .5) end
    if second ~= nil then secondOffset = math.floor(second / scale + .5) end
    if firstOffset == nil and secondOffset == nil then return nil, rawFirst, rawSecond end
    local value = raw or {xs = 0, xo = math.floor(rawFirst / scale + .5), ys = 0, yo = math.floor(rawSecond / scale + .5)}
    return {xs = firstOffset and 0 or value.xs, xo = firstOffset or value.xo,
            ys = secondOffset and 0 or value.ys, yo = secondOffset or value.yo},
        firstOffset and firstOffset * scale or rawFirst, secondOffset and secondOffset * scale or rawSecond
end

local function fitsPrecision(requested, actual)
    return requested == nil or math.abs(requested - actual) <= MATCH_TOLERANCE
end

local function viewportOrigin(area, width, height, horizontal, vertical)
    return area.x + (area.w - width) * alignment(horizontal or "Left"),
        area.y + (area.h - height) * alignment(vertical or "Top")
end

local function uniformRects(count, columns, rows, width, height, gapX, gapY, x, y, reversedX, reversedY)
    local result = {}
    for index = 1, count do
        local slotX, slotY = (index - 1) % columns, math.floor((index - 1) / columns)
        if reversedX then slotX = columns - slotX - 1 end
        if reversedY then slotY = rows - slotY - 1 end
        result[index] = {x = x + slotX * (width + gapX), y = y + slotY * (height + gapY), w = width, h = height}
    end
    return result
end

local function nativeGrid(data, spec, mode, columns, rows, scale)
    local width = data.cellWidth or data.members[1].w
    local height = data.cellHeight or data.members[1].h
    local gapX, gapY = data.gapX or 0, data.gapY or 0
    if not bounded(width, Geometry.MAX_SIZE) or width <= 0 or not bounded(height, Geometry.MAX_SIZE) or height <= 0
        or not bounded(gapX, Geometry.MAX_SIZE) or not bounded(gapY, Geometry.MAX_SIZE)
        or (spec.cellWidth ~= nil and (not bounded(spec.cellWidth, Geometry.MAX_SIZE) or spec.cellWidth < Geometry.MIN_SIZE))
        or (spec.cellHeight ~= nil and (not bounded(spec.cellHeight, Geometry.MAX_SIZE) or spec.cellHeight < Geometry.MIN_SIZE)) then
        return nil, "Choose valid cell dimensions."
    end
    local cellSize, padding
    cellSize, width, height = axes(spec.cellWidth, spec.cellHeight, data.cellSize, width, height, scale)
    padding, gapX, gapY = axes(spec.gapX, spec.gapY, data.cellPadding, gapX, gapY, scale)
    if width <= 0 or height <= 0 or not fitsPrecision(spec.cellWidth, width) or not fitsPrecision(spec.cellHeight, height)
        or not fitsPrecision(spec.gapX, gapX) or not fitsPrecision(spec.gapY, gapY)
        or (cellSize and (math.abs(cellSize.xo) > Geometry.MAX_SIZE or math.abs(cellSize.yo) > Geometry.MAX_SIZE))
        or (padding and (math.abs(padding.xo) > Geometry.MAX_SIZE or math.abs(padding.yo) > Geometry.MAX_SIZE)) then
        return nil, "The layout scale cannot represent these dimensions accurately."
    end
    local totalW, totalH = columns * width + (columns - 1) * gapX, rows * height + (rows - 1) * gapY
    if not looksWithin(data.rect, {w = totalW, h = totalH}) then
        return nil, "The grid cannot fit these rows and columns. Try smaller cells or spacing."
    end
    local x, y = viewportOrigin(data.rect, totalW, totalH, data.horizontalAlignment, data.verticalAlignment)
    local reversedX, reversedY = cornerFlags(data.startCorner)
    local rects = uniformRects(#data.members, columns, rows, width, height, gapX, gapY, x, y, reversedX, reversedY)
    return {rects = rects, width = width, height = height, cellWidth = width, cellHeight = height, gapX = gapX, gapY = gapY,
        properties = {FillDirection = mode == "column" and "Vertical" or "Horizontal",
            FillDirectionMaxCells = mode == "column" and rows or columns, CellSize = cellSize, CellPadding = padding}}
end

local function enumName(value)
    return tostring(value):match("[^%.]+$")
end

local function nonDefault(value, default)
    return value ~= nil and enumName(value) ~= default
end

local function nativeList(data, spec, mode, columns, rows, scale)
    if data.flexItems or nonDefault(data.horizontalFlex, "None") or nonDefault(data.verticalFlex, "None")
        or nonDefault(data.itemLineAlignment, "Automatic") then
        return nil, "This list uses flex sizing. Use a compatible grid or move its container."
    end
    if spec.cellWidth or spec.cellHeight then return nil, "List items retain their own dimensions." end
    if mode == "grid" and spec.gapX ~= nil and spec.gapY ~= nil and spec.gapX ~= spec.gapY then
        return nil, "A wrapping list uses one shared spacing value."
    end
    local vertical = mode == "column"
    local rawGap = vertical and (spec.gapY or spec.gapX) or (spec.gapX or spec.gapY)
    local measured = vertical and data.gapY or data.gapX
    local gap, padding = measured or 0, nil
    if data.padding then
        local extent = vertical and data.rect.h or data.rect.w
        gap = extent * data.padding.scale + data.padding.offset * scale
    end
    if rawGap ~= nil then
        local offset = math.floor(rawGap / scale + .5)
        gap, padding = offset * scale, {scale = 0, offset = offset}
        if offset > Geometry.MAX_SIZE or not fitsPrecision(rawGap, gap) then
            return nil, "The layout scale cannot represent this spacing accurately."
        end
    end
    if not bounded(gap, Geometry.MAX_SIZE) then return nil, "This list has unsupported spacing." end

    local rects, totalW, totalH = {}, 0, 0
    local count = #data.members
    if mode == "grid" then
        if count % columns ~= 0 and alignment(data.horizontalAlignment or "Left") ~= 0 then
            return nil, "This alignment needs complete rows to wrap predictably."
        end
        local first = data.members[1]
        for _, member in ipairs(data.members) do
            if math.abs(member.w - first.w) > .5 or math.abs(member.h - first.h) > .5 then
                return nil, "Wrapping into a grid requires equal-sized list items."
            end
        end
        local capacity = math.min(count, math.floor((data.rect.w + gap + .001) / (first.w + gap)))
        if capacity ~= columns then return nil, "The list width and spacing do not produce this column count." end
        totalW, totalH = columns * first.w + (columns - 1) * gap, rows * first.h + (rows - 1) * gap
        local x, y = viewportOrigin(data.rect, totalW, totalH, data.horizontalAlignment, data.verticalAlignment)
        rects = uniformRects(count, columns, rows, first.w, first.h, gap, gap, x, y)
    else
        for _, member in ipairs(data.members) do
            totalW = vertical and math.max(totalW, member.w) or totalW + member.w
            totalH = vertical and totalH + member.h or math.max(totalH, member.h)
        end
        if vertical then totalH = totalH + (count - 1) * gap else totalW = totalW + (count - 1) * gap end
        local x, y = viewportOrigin(data.rect, totalW, totalH, data.horizontalAlignment, data.verticalAlignment)
        for index, member in ipairs(data.members) do
            rects[index] = {x = vertical and x + (totalW - member.w) * alignment(data.horizontalAlignment or "Left") or x,
                y = vertical and y or y + (totalH - member.h) * alignment(data.verticalAlignment or "Top"), w = member.w, h = member.h}
            if vertical then y = y + member.h + gap else x = x + member.w + gap end
        end
    end
    if not looksWithin(data.rect, {w = totalW, h = totalH}) then return nil, "This arrangement does not fit within the list container." end
    return {rects = rects, gapX = mode == "column" and 0 or gap, gapY = mode == "row" and 0 or gap,
        properties = {FillDirection = vertical and "Vertical" or "Horizontal", Wraps = mode == "grid", Padding = padding}}
end

function Arrangement.managed(data, spec)
    if type(data) ~= "table" or not Geometry.valid(data.rect) or not supportedRects(data.members) then
        return nil, "The full layout scope is unavailable."
    end
    if data.reason then return nil, data.reason end
    if spec and type(spec) ~= "table" then return nil, "The arrangement options are unavailable." end
    spec = spec or {}
    local mode, columns, rows = shape(spec, #data.members)
    if not mode then return nil, columns end
    if (spec.gapX ~= nil and not bounded(spec.gapX, Geometry.MAX_SIZE)) or (spec.gapY ~= nil and not bounded(spec.gapY, Geometry.MAX_SIZE)) then
        return nil, "Spacing must be finite and non-negative."
    end
    local scale = data.offsetScale or 1
    if not Util.finite(scale) or scale <= 0 then return nil, "The layout's effective scale is unavailable." end
    local plan, reason
    if data.class == "UIGridLayout" then plan, reason = nativeGrid(data, spec, mode, columns, rows, scale)
    elseif data.class == "UIListLayout" then plan, reason = nativeList(data, spec, mode, columns, rows, scale)
    else return nil, "This layout controller has no supported arrangement preset." end
    if not plan then return nil, reason end
    plan.mode, plan.columns, plan.rows, plan.count = mode, columns, rows, #data.members
    plan.bounds = Geometry.bounds(plan.rects)
    return plan
end

function Arrangement.matches(plan, actual, tolerance)
    local expected = plan and plan.rects
    if not expected or not supportedRects(actual) or #actual ~= #expected then return false end
    tolerance = tolerance or MATCH_TOLERANCE
    if not bounded(tolerance, Geometry.MAX_SIZE) then return false end
    local dx, dy = actual[1].x - expected[1].x, actual[1].y - expected[1].y
    for index, rect in ipairs(actual) do
        local target = expected[index]
        if math.abs(rect.x - target.x - dx) > tolerance or math.abs(rect.y - target.y - dy) > tolerance
            or math.abs(rect.w - target.w) > tolerance or math.abs(rect.h - target.h) > tolerance then return false end
    end
    return true
end

return Arrangement
