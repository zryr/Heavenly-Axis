local Arrangement = require("Arrangement")
local Geometry = require("Geometry")
local Util = require("Util")

local checks = 0
local function check(value, message)
    checks = checks + 1
    assert(value, message or "arrangement check failed")
end
local function near(a, b, message)
    check(math.abs(a - b) < .001, message or tostring(a) .. " differs from " .. tostring(b))
end
local function rect(x, y, w, h) return {x = x, y = y, w = w, h = h} end
local function centroid(rects)
    local component = {x = 0, y = 0}
    for _, item in ipairs(rects) do
        local center = Geometry.center(item)
        component.x, component.y = component.x + center.x, component.y + center.y
    end
    return component.x / #rects, component.y / #rects
end

-- Simulated complete abilities selected out of visual order on a horizontal bar.
local controls = {rect(153, 88, 44, 52), rect(47, 93, 40, 42), rect(210, 90, 46, 48), rect(97, 91, 52, 48)}
local original = Util.copy(controls)
local square = assert(Arrangement.plan(controls, {mode = "grid", columns = 2, gapX = 7, gapY = 9}))
check(square.count == 4 and square.columns == 2 and square.rows == 2, "four abilities have an explicit 2x2 plan")
check(Util.equal(square.order, {2, 4, 1, 3}), "vertical overlap groups mixed-height row members before stable left-to-right ordering")
check(Util.equal(controls, original), "the source geometry is unchanged by preview")
for index, target in ipairs(square.rects) do
    check(target.w == controls[index].w and target.h == controls[index].h, "slot assignments are returned in input identity order and preserve geometry")
end
local beforeX, beforeY = centroid(controls)
local afterX, afterY = centroid(square.rects)
near(beforeX, afterX, "free arrange preserves average horizontal center")
near(beforeY, afterY, "free arrange preserves average vertical center")
local topLeft, topRight, bottomLeft, bottomRight = table.unpack({square.rects[2], square.rects[4], square.rects[1], square.rects[3]})
check(topRight.x - (topLeft.x + topLeft.w) >= 7 and bottomRight.x - (bottomLeft.x + bottomLeft.w) >= 7,
    "each row retains the requested minimum horizontal gap")
check(math.min(bottomLeft.y, bottomRight.y) - math.max(topLeft.y + topLeft.h, topRight.y + topRight.h) >= 9,
    "each row is separated by at least the vertical gap")
near(Geometry.center(topLeft).x, Geometry.center(bottomLeft).x, "column centers align despite differing root widths")
near(Geometry.center(topRight).y, Geometry.center(topLeft).y, "row centers align despite differing root heights")
local selected = assert(Arrangement.plan(controls, {order = "selection"}))
check(Util.equal(selected.order, {1, 2, 3, 4}), "explicit selection order remains available")
local row = assert(Arrangement.plan(controls, {mode = "row", equalSize = true}))
check(row.columns == 4 and row.rows == 1 and row.rects[2].w == 52 and row.rects[2].h == 52, "row mode supports explicit consistent sizes")
local column = assert(Arrangement.plan(controls, {mode = "column", alignX = "start", gapY = 0}))
check(column.columns == 1 and column.rows == 4 and column.rects[2].x == column.rects[4].x,
    "column mode can align unequal sizes on their leading edge")
local area = rect(0, 0, 145, 130)
local constrained = assert(Arrangement.plan(controls, {anchor = {x = -150, y = 300}}, area))
check(constrained.clamped and constrained.bounds.x >= area.x and constrained.bounds.y + constrained.bounds.h <= area.y + area.h + .001,
    "safe-area adjustment translates the full square without dropping a control")
check(not Arrangement.plan(controls, {mode = "row"}, rect(0, 0, 140, 100)), "an oversized plan is rejected rather than clipped")
check(not Arrangement.plan(controls, {columns = 1.5}), "fractional columns are rejected")
check(not Arrangement.plan(controls, {columns = 2, rows = 1}), "inconsistent manual row count is rejected")
check(not Arrangement.plan(controls, {gapX = 0 / 0}), "non-finite spacing is rejected")
check(not Arrangement.plan({controls[1], rect(2, 3, 0, 9)}, {}), "invalid member geometry prevents a partial result")

local uniform = {rect(0, 0, 42, 38), rect(50, 0, 42, 38), rect(100, 0, 42, 38), rect(150, 0, 42, 38)}
local grid = {class = "UIGridLayout", name = "OwnedGrid", rect = rect(110, 60, 180, 120), members = uniform,
    cellWidth = 42, cellHeight = 38, gapX = 8, gapY = 6, horizontalAlignment = "Center", verticalAlignment = "Bottom",
    startCorner = "TopLeft", cellSize = {xs = 0, xo = 42, ys = .1, yo = 26}, cellPadding = {xs = .02, xo = 4, ys = 0, yo = 6}}
local gridBefore = Util.copy(grid)
local existing = assert(Arrangement.managed(grid, {columns = 2}))
check(existing.properties.FillDirection == "Horizontal" and existing.properties.FillDirectionMaxCells == 2
    and existing.properties.CellSize == nil and existing.properties.CellPadding == nil,
    "managed grid limits documented fill cells and leaves omitted size or padding properties alone")
near(existing.bounds.y + existing.bounds.h, grid.rect.y + grid.rect.h, "bottom alignment is reflected in the preview")
near(existing.bounds.x + existing.bounds.w / 2, grid.rect.x + grid.rect.w / 2, "center alignment is reflected in the preview")
check(Util.equal(grid, gridBefore), "managed preview never mutates controller observations")
local adjusted = assert(Arrangement.managed(grid, {columns = 2, cellWidth = 48, gapY = 11}))
check(adjusted.properties.CellSize.xo == 48 and adjusted.properties.CellSize.ys == .1 and adjusted.properties.CellSize.yo == 26,
    "explicit cell width preserves the original UDim Y scale and offset")
check(adjusted.properties.CellPadding.xs == .02 and adjusted.properties.CellPadding.xo == 4 and adjusted.properties.CellPadding.yo == 11,
    "explicit vertical gap preserves an untouched horizontal UDim axis")
check(adjusted.cellWidth == 48 and adjusted.cellHeight == 38 and adjusted.gapX == 8 and adjusted.gapY == 11,
    "the grid plan exposes modeled screen dimensions separately from native properties")
local scaled = Util.copy(grid)
scaled.offsetScale = 1.5
local scaledPlan = assert(Arrangement.managed(scaled, {columns = 2, cellWidth = 51, gapY = 7}))
check(scaledPlan.properties.CellSize.xo == 34 and scaledPlan.properties.CellPadding.yo == 5 and scaledPlan.gapY == 7.5,
    "scaled grid writes quantized authored offsets and previews their effective screen size")
local narrow = Util.copy(grid)
narrow.rect.w = 89
check(not Arrangement.managed(narrow, {columns = 2}), "maximum cells alone cannot force a two-column grid that does not fit")
local mirrored = Util.copy(grid)
mirrored.startCorner = "BottomRight"
local reversed = assert(Arrangement.managed(mirrored, {mode = "grid"}))
check(reversed.rects[1].x > reversed.rects[2].x and reversed.rects[1].y > reversed.rects[3].y,
    "existing non-default start corner applies to the preview without rewriting the control order")
local vertical = Util.copy(grid)
vertical.rect.h = 200
local managedColumn = assert(Arrangement.managed(vertical, {mode = "column"}))
check(managedColumn.properties.FillDirection == "Vertical" and managedColumn.properties.FillDirectionMaxCells == 4,
    "one column uses the native vertical fill direction")

local list = {class = "UIListLayout", name = "OwnedList", rect = rect(140, 90, 100, 98), members = uniform,
    horizontalFlex = "None", verticalFlex = "None", itemLineAlignment = "Automatic", padding = {scale = 0, offset = 8}}
local wrap = assert(Arrangement.managed(list, {mode = "grid", columns = 2}))
check(wrap.properties.Wraps == true and wrap.properties.FillDirection == "Horizontal" and wrap.properties.Padding == nil,
    "plain list wraps into two rows with existing compatible extent and padding")
near(wrap.rects[3].x, wrap.rects[1].x, "wrapped rows share the same first column")
near(wrap.rects[3].y - wrap.rects[1].y, 46, "wrap keeps the measured height and shared spacing")
check(not Arrangement.managed(list, {columns = 3}), "list wrapping cannot promise an arbitrary max-cell count")
check(not Arrangement.managed(list, {columns = 2, gapX = 7, gapY = 3}), "wrapping lists expose a single spacing property")
local flex = Util.copy(list)
flex.horizontalFlex = "Enum.UIFlexAlignment.Fill"
check(not Arrangement.managed(flex, {columns = 2}), "flex redistribution is excluded from this known-compatible wrapping path")
local differing = Util.copy(list)
differing.members[2].w = 50
check(not Arrangement.managed(differing, {columns = 2}), "uneven list children are not presented as a reliable square")
local long = Util.copy(list)
long.rect.w = 220
local managedRow = assert(Arrangement.managed(long, {mode = "row", gapX = 6}))
check(managedRow.properties.Wraps == false and managedRow.properties.Padding.offset == 6 and managedRow.columns == 4,
    "plain list supports a horizontal row without writing any child Position")
check(managedRow.properties.CellSize == nil and managedRow.properties.CellPadding == nil, "list plan owns only list layout fields")

local observed = {}
for index, expected in ipairs(existing.rects) do observed[index] = Geometry.translate(expected, 11, -9) end
check(Arrangement.matches(existing, observed), "verification accepts the same relative arrangement at a different container origin")
observed[3].y = observed[3].y + 7
check(not Arrangement.matches(existing, observed), "verification rejects real row drift")
observed[3].y = observed[3].y - 7
observed[3].w = observed[3].w + 3
check(not Arrangement.matches(existing, observed), "verification rejects cell size drift")
table.remove(observed)
check(not Arrangement.matches(existing, observed), "verification rejects a changed live membership count")
return checks
