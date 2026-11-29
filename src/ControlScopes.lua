-- Use local layout and presentation evidence to distinguish a composed control
-- from its visible details. No editability or naming assumptions enter this test.
local Coordinates = require("Coordinates")
local SmartLayers = require("SmartLayers")

local ControlScopes = {}
local EMPTY = {}
local MAX_LEVELS, MAX_PARTS, MAX_PEERS = 6, 12, 12
local MAX_VISUAL_LAYERS = 48
local generic = {frame = true, imagebutton = true, textbutton = true, canvasgroup = true, slot = true,
    ability = true, skill = true, button = true, hotkey = true, action = true, control = true, item = true, tile = true}
local statusText = {ready = true, locked = true, selected = true, cooldown = true, disabled = true, loading = true}

local function parent(discovery, record)
    return record.parentKey and discovery.records[record.parentKey]
end

local function area(rect)
    return rect.w * rect.h
end

local function canEnclose(bounds, inner, point)
    if not bounds or bounds.w <= 0 or bounds.h <= 0 then return false end
    if point and not Coordinates.contains(bounds, point.x, point.y) then return false end
    if not inner then return true end
    local inset = 3
    return inner.x >= bounds.x - inset and inner.y >= bounds.y - inset
        and inner.x + inner.w <= bounds.x + bounds.w + inset and inner.y + inner.h <= bounds.y + bounds.h + inset
end

local function compact(record, bounds, repeated)
    local screen = Coordinates.rect(record.screen)
    if not screen or screen.w <= 0 or screen.h <= 0 then return false end
    if area(bounds) > area(screen) * 0.22 then return false end
    return not repeated or bounds.w < screen.w * 0.7 and bounds.h < screen.h * 0.7
end

local function template(discovery, record)
    local output = {image = 0, text = 0, actions = 0, parts = 0}
    local current = {{record, 0}}
    local index, inspected = 1, 0
    while current[index] do
        local item, depth = current[index][1], current[index][2]
        index = index + 1
        output.parts = output.parts + 1
        if output.parts > MAX_PARTS or output.actions > 1 then return nil end
        local class = item.object.ClassName
        if item ~= record and SmartLayers.actionable(item) then
            output.actions = output.actions + 1
            output.action = item
        end
        if (class == "ImageLabel" or class == "ImageButton") and SmartLayers.hasImage(item.object) then output.image = output.image + 1 end
        if (class == "TextLabel" or class == "TextButton") and SmartLayers.hasText(item.object) then output.text = output.text + 1 end
        if depth < 3 then
            for _, key in ipairs(item.childKeys or EMPTY) do
                inspected = inspected + 1
                if inspected > MAX_PARTS * 2 then return nil end
                local child = discovery.records[key]
                if child and child.object.Visible ~= false then current[#current + 1] = {child, depth + 1} end
                if #current > MAX_PARTS then return nil end
            end
        elseif #(item.childKeys or EMPTY) > 0 then return nil end
    end
    if output.actions > 1 or output.text == 0
        or output.image == 0 and (output.actions == 0 or #(record.childKeys or EMPTY) < 2) then return nil end
    output.nodes = current
    return output
end

local function visualContainer(class)
    return class == "Frame" or class == "CanvasGroup" or class == "ImageLabel"
end

local function similar(a, b)
    return math.abs(a - b) <= math.max(4, math.max(a, b) * 0.25)
end

local function separateBand(a, b)
    local overlap = Coordinates.intersection(a, b)
    if overlap and area(overlap) > math.min(area(a), area(b)) * 0.08 then return false end
    local ax, ay = a.x + a.w / 2, a.y + a.h / 2
    local bx, by = b.x + b.w / 2, b.y + b.h / 2
    local dx, dy = math.abs(ax - bx), math.abs(ay - by)
    return dx <= math.max(8, a.w * 0.25) and dy <= math.max(a.h, b.h) * 6
        or dy <= math.max(8, a.h * 0.25) and dx <= math.max(a.w, b.w) * 6
end

local function repeatedControl(discovery, record, bounds)
    local class = record.object.ClassName
    if not visualContainer(class) then return false end
    if not compact(record, bounds, true) then return false end
    local owner = parent(discovery, record)
    if not owner or #(owner.childKeys or EMPTY) < 2 then return false end
    local layout = record.layoutController
    local needed = layout and 1 or 2
    local shape = template(discovery, record)
    if not shape then return false end
    for index, key in ipairs(owner.childKeys) do
        if index > MAX_PEERS then break end
        local peer = discovery.records[key]
        if peer and peer ~= record and peer.object.ClassName == class
            and peer.object.Parent == record.object.Parent and peer.object.Visible ~= false and peer.layoutController == layout then
            local other = Coordinates.rect(peer.object)
            if other and similar(bounds.w, other.w) and similar(bounds.h, other.h) and separateBand(bounds, other) then
                local comparison = template(discovery, peer)
                if comparison and shape.image == comparison.image and shape.text == comparison.text and shape.actions == comparison.actions then
                    needed = needed - 1
                    if needed == 0 then return shape end
                end
            end
        end
    end
    return false
end

local function inside(object, ancestor)
    while object do
        if object == ancestor then return true end
        object = object.Parent
    end
    return false
end

local function standaloneWrapper(discovery, record, bounds)
    if not visualContainer(record.object.ClassName) or #(record.childKeys or EMPTY) < 2 or not compact(record, bounds, true) then return false end
    local shape = template(discovery, record)
    local action = shape and shape.action
    if not action or not action.interactive then return false end
    local actionBounds = Coordinates.rect(action.object)
    if not actionBounds or not canEnclose(bounds, actionBounds) or area(actionBounds) < area(bounds) * 0.55 then return false end
    local separateArtwork = false
    for _, item in ipairs(shape.nodes) do
        local layer = item[1]
        if layer ~= record and discovery:_painted(layer) then
            local art = Coordinates.rect(layer.object)
            if art and not canEnclose(bounds, art) then return false end
            if not inside(layer.object, action.object) then separateArtwork = true end
        end
    end
    return separateArtwork and shape or false
end

local function inferName(discovery, whole)
    if whole.builtin or whole.controlNameRevision == discovery.revision then return end
    whole.controlNameRevision = discovery.revision
    whole.displayName = SmartLayers.name(whole)
    local raw = whole.object.Name:lower():gsub("[%s_%-]", "")
    local prefix, slot = raw:match("^(%a*)(%d+)$")
    if not (generic[raw] or prefix and (prefix == "" or generic[prefix])) then return end

    local title, queue, index, inspected = nil, {{whole, 0}}, 1, 0
    while queue[index] do
        local record, depth = queue[index][1], queue[index][2]
        index = index + 1
        local object = record.object
        local class = object.ClassName
        if (class == "TextLabel" or class == "TextButton") and SmartLayers.hasText(object)
            and type(object.TextTransparency) == "number" and object.TextTransparency < 0.99 then
            local caption = object.Text:match("^%s*(.-)%s*$")
            if #caption >= 3 and #caption <= 40 and caption:find("%a") and not caption:find("[<>\r\n]")
                and not statusText[caption:lower()] then
                if title and title ~= caption then return end
                title = caption
            end
        end
        if depth < 2 then
            for _, key in ipairs(record.childKeys or EMPTY) do
                inspected = inspected + 1
                if inspected > MAX_PARTS * 2 then return end
                local child = discovery.records[key]
                if child and child.object.Visible ~= false then queue[#queue + 1] = {child, depth + 1} end
                if #queue > MAX_PARTS then return end
            end
        end
    end
    if title then whole.displayName = slot and title .. " (" .. slot .. ")" or title end
end

local function relatedContainer(discovery, record)
    local layout = record.layoutController
    if layout and layout.Parent then
        local owner = discovery.byObject[layout.Parent]
        if owner and owner ~= record then return owner end
    end
    return parent(discovery, record)
end

function ControlScopes.resolve(discovery, layer, point, repeated)
    if not layer then return {current = "layer"} end
    local inner = Coordinates.rect(layer.object)
    local record, whole, action, actionBounds, wrapper = layer, nil, nil, nil, nil
    for depth = 1, MAX_LEVELS do
        if not record then break end
        local bounds = depth == 1 and inner or Coordinates.rect(record.object)
        if canEnclose(bounds, inner, point) then
            local actionable = compact(record, bounds, false) and SmartLayers.actionable(record)
            if record.builtin and (not action or action == record) then whole = record; break end
            if actionable and not action then action, actionBounds = record, bounds end
            local matching = repeated and repeated[record.key]
            if matching == nil then
                local regular = repeatedControl(discovery, record, bounds)
                matching = regular or standaloneWrapper(discovery, record, bounds)
                if regular then matching.repeats = true end
                if repeated then repeated[record.key] = matching end
            end
            if matching and (not action or action == record or matching.action == action and area(actionBounds) >= area(bounds) * 0.35) then
                if matching.repeats then whole = record; break end
                wrapper = wrapper or record
            end
        end
        record = parent(discovery, record)
    end
    whole = whole or wrapper or action
    if whole then
        inferName(discovery, whole)
        return {current = whole == layer and "whole" or "layer", whole = whole, layer = whole ~= layer and layer or nil,
            container = relatedContainer(discovery, whole)}
    end
    if discovery:_metadata(layer.object).layout then
        return {current = "container", container = layer}
    end
    return {current = "layer", layer = layer, container = relatedContainer(discovery, layer)}
end

function ControlScopes.layers(discovery, root)
    if not root then return {} end
    local result, queue = {}, {root}
    local index, inspected = 1, 0
    while queue[index] do
        local record = queue[index]
        index = index + 1
        for _, key in ipairs(record.childKeys or EMPTY) do
            local child = discovery:get(key)
            inspected = inspected + 1
            if child then
                if discovery:_painted(child) or child.originalOpacityPaint then result[#result + 1] = child end
                queue[#queue + 1] = child
            end
            if inspected >= 24 then return result end
        end
    end
    return result
end

local function ownsInput(record)
    local object = record.object
    return record.interactive or object.Active == true or object.ClassName == "ScrollingFrame"
end

local function clippingAncestor(discovery, record)
    local ancestor = record.object.Parent
    while ancestor and ancestor ~= record.screen do
        if discovery.byObject[ancestor] and (ancestor.ClipsDescendants or ancestor.ClassName == "CanvasGroup"
            or ancestor.ClassName == "ScrollingFrame") then return true end
        ancestor = ancestor.Parent
    end
    return false
end

local function positionRejected(record)
    local failure = record.lastFailure
    return failure and failure.kind == "geometry" and failure.fields and failure.fields.position
end

local function adjacentArt(discovery, record, bounds)
    local owner = parent(discovery, record)
    if not owner then return false end
    local boundsArea = area(bounds)
    for index, key in ipairs(owner.childKeys or EMPTY) do
        if index > MAX_PEERS then break end
        local peer = discovery.records[key]
        if peer and peer ~= record and SmartLayers.decorative(peer) and peer.object.Visible ~= false and discovery:_painted(peer) then
            local peerBounds = Coordinates.rect(peer.object)
            local overlap = Coordinates.intersection(bounds, peerBounds)
            if overlap and area(peerBounds) <= boundsArea * 2 and area(overlap) >= math.min(boundsArea, area(peerBounds)) * 0.5 then
                return true
            end
        end
    end
    return false
end

function ControlScopes.arrangementReason(discovery, record, scopes)
    if record.descriptor.ambiguous then return "Choose a uniquely identified control." end
    if record.locked then return "Unlock this control before arranging it." end
    if not scopes or scopes.whole ~= record then return "Select the whole control before arranging it." end
    if record.builtin == "DynamicThumbstickFrame" then return "The dynamic joystick is a touch zone and cannot join this arrangement." end
    local move = record.capabilities and record.capabilities.move
    if not move or not move.supported then
        return record.layoutController and "The parent layout sets this control's position."
            or (move and move.reason or "This control cannot move independently.")
    end
    if move.experimental or positionRejected(record) then return "This control's independent movement could not be confirmed." end
    if clippingAncestor(discovery, record) then return "A clipping container could hide this control after it is arranged." end
    local bounds = Coordinates.rect(record.object)
    if not bounds or not discovery:_visible(record, bounds) then return "This control is hidden or has no usable geometry." end
    if adjacentArt(discovery, record, bounds) then return "This control may have separate artwork. Select its complete container first." end

    local queue, index, inspected, actions = {record}, 1, 1, 0
    while queue[index] do
        local current = queue[index]
        index = index + 1
        if current.locked then return "A layer inside this control is locked." end
        if current.interactive then actions = actions + 1 end
        if actions > 1 or current.object.ClassName == "ScrollingFrame" then
            return "This selection contains separate interactive controls. Select them individually."
        end
        for _, key in ipairs(current.childKeys or EMPTY) do
            inspected = inspected + 1
            if inspected > MAX_VISUAL_LAYERS then return "This control has too many layers to verify as one arrangement item." end
            local child = discovery:get(key)
            if not child then return "The control hierarchy changed. Reopen Layers and select it again." end
            queue[#queue + 1] = child
        end
    end
    return nil
end

function ControlScopes.abilityMovement(discovery, whole)
    if not whole then return nil end
    local result = {whole = whole, touch = "unverified", controller = whole.layoutController}
    local capabilities = whole.capabilities or EMPTY
    if capabilities.move and capabilities.move.supported then return result end
    result.reason = capabilities.move and capabilities.move.reason or "This control cannot move independently."
    if not result.controller or not whole.managedProperties or not whole.managedProperties.position then return result end
    result.reason = "The bar sets this ability's position."
    if whole.descriptor.ambiguous then
        result.visualReason = "The ability does not have a unique layer identity."
        return result
    end
    if whole.locked then
        result.visualReason = "Unlock this ability to adjust its artwork."
        return result
    end

    local nodes, cursor, inspected = {{record = whole}}, 1, 1
    while nodes[cursor] do
        local node = nodes[cursor]
        node.paint = (node.record.originalOpacityPaint or discovery:_painted(node.record)) and 1 or 0
        node.input = ownsInput(node.record)
        node.locked = node.record.locked
        for _, key in ipairs(node.record.childKeys or EMPTY) do
            inspected = inspected + 1
            local record = discovery:get(key)
            if record then nodes[#nodes + 1] = {record = record, parent = node} end
            if inspected > MAX_VISUAL_LAYERS then
                result.visualReason = "The ability contains too many layers to verify as one visual group."
                return result
            end
        end
        cursor = cursor + 1
    end
    local root = nodes[1]
    if root.paint > 0 then
        result.visualReason = "The slot itself paints part of the ability. An internal layer cannot move it all."
        return result
    end
    for index = #nodes, 2, -1 do
        local node = nodes[index]
        node.parent.paint = node.parent.paint + node.paint
        node.parent.input = node.parent.input or node.input
        node.parent.locked = node.parent.locked or node.locked
    end
    if root.paint == 0 then
        result.visualReason = "No supported ability artwork was found."
        return result
    end

    for index = 2, #nodes do
        local node, record = nodes[index], nodes[index].record
        local class = record.object.ClassName
        local container = class == "Frame" or class == "ImageLabel" or class == "CanvasGroup"
        if container and #(record.childKeys or EMPTY) > 0 and node.paint == root.paint then
            discovery:_classify(record)
            local move = record.capabilities and record.capabilities.move
            local bounds = Coordinates.rect(record.object)
            if node.input then result.visualReason = "The artwork shares its container with an interactive control."
            elseif clippingAncestor(discovery, record) then result.visualReason = "The ability's parent would clip the moved artwork."
            elseif record.descriptor.ambiguous or node.locked or record.ignored then
                result.visualReason = "The artwork layer is ambiguous, locked, or ignored."
            elseif not move or not move.supported or move.experimental then
                result.visualReason = "The game controls the artwork layer's position."
            elseif positionRejected(record) then
                result.visualReason = "The artwork did not move as requested during the last verified adjustment."
            elseif bounds and bounds.w > 0 and bounds.h > 0 and discovery:_visible(record, bounds) then
                result.visual = record
                result.visualReason = nil
                result.visualNote = "Visual contents only. The game's touch target may remain in the original slot."
                return result
            end
        end
    end
    result.visualReason = result.visualReason or "The ability's artwork is split across separate layers."
    return result
end

return ControlScopes
