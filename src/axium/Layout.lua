-- Screen-space layout arithmetic shared by host-controlled gestures.
local Layout = {}

local function clamp(value, lower, upper)
    return math.max(lower, math.min(upper, value))
end

function Layout.fractionAt(position, start, length, grabOffset)
    if length <= 0 then return 0 end
    return clamp((position - start - (grabOffset or 0)) / length, 0, 1)
end

function Layout.clampRect(rect, area)
    local width, height = math.max(0, math.min(rect.w, area.w)), math.max(0, math.min(rect.h, area.h))
    return {x = clamp(rect.x, area.x, area.x + area.w - width),
        y = clamp(rect.y, area.y, area.y + area.h - height), w = width, h = height}
end

function Layout.dockRect(rect, area, edge)
    local fit = Layout.clampRect(rect, area)
    if edge == "left" then fit.x = area.x
    elseif edge == "right" then fit.x = area.x + area.w - fit.w
    elseif edge == "top" then fit.y = area.y
    elseif edge == "bottom" then fit.y = area.y + area.h - fit.h end
    return fit
end

return Layout
