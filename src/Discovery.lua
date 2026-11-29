-- Heavenly Axis V3. Original project by Syshi; V2 inspired by Danechka.
-- Discovery stays inside the local PlayerGui.
local Appearance = require("Appearance")
local ControlScopes = require("ControlScopes")
local Coordinates = require("Coordinates")
local Identity = require("Identity")
local SmartLayers = require("SmartLayers")
local Util = require("Util")

local Discovery = {}
Discovery.__index = Discovery
local EMPTY = {}
local MODIFIER_KIND = {
    UIScale = "scale", UIAspectRatioConstraint = "constraint", UISizeConstraint = "constraint",
    UIFlexItem = "flex", UIStroke = "stroke",
    UIGridLayout = "layout", UIListLayout = "layout", UIPageLayout = "layout", UITableLayout = "layout",
}

local function isA(object, class)
    local ok, result = pcall(function() return object:IsA(class) end)
    return ok and result
end

local function children(object)
    local ok, result = pcall(function() return object:GetChildren() end)
    return ok and result or {}
end

local function disconnectAll(connections)
    for _, connection in ipairs(connections or {}) do
        pcall(function() connection:Disconnect() end)
    end
end

local function rotated(rotation)
    return math.abs((rotation + 180) % 360 - 180) > 0.001
end

local function enumIs(value, name)
    return tostring(value):match("[^%.]+$") == name
end

local function siblingName(object)
    return object.ClassName .. ":" .. object.Name
end

function Discovery.serialize(object)
    local ok, result = pcall(function()
        local position, size = object.Position, object.Size
        return {
            position = {xs = position.X.Scale, xo = position.X.Offset, ys = position.Y.Scale, yo = position.Y.Offset},
            size = {xs = size.X.Scale, xo = size.X.Offset, ys = size.Y.Scale, yo = size.Y.Offset},
            rotation = object.Rotation,
            transparency = object.BackgroundTransparency,
        }
    end)
    if ok then return result end
    return nil, "GUI properties are inaccessible"
end

function Discovery.new(playerGui, excludedGui, log, guiService)
    local self = setmetatable({
        root = playerGui, excluded = excludedGui, guiService = guiService,
        records = {}, ordered = {}, byObject = {}, metadata = {}, siblingOrder = {}, containerNames = {}, containerSiblings = {},
        connections = {}, objectConnections = {}, approved = {}, log = log or function() end,
        selectionPolicy = {smartSelection = true, skipTransparent = true, ignored = {}, locked = {}},
        destroyed = false, queued = false, revision = 0, classificationRevision = 0,
        stats = {scans = 0, indexed = 0, lastScanMs = 0},
    }, Discovery)
    self.appearance = Appearance.new(self)
    return self
end

function Discovery:_excluded(object)
    local current = object
    while current and current ~= self.root do
        if current == self.excluded or (isA(current, "ScreenGui") and current.Name:match("^HeavenlyAxis")) then
            return true
        end
        local ok, parent = pcall(function() return current.Parent end)
        current = ok and parent or nil
    end
    return false
end

function Discovery:_attached(record)
    local current = record.object
    for index = #record.descriptor.path, 1, -1 do
        local expected = record.descriptor.path[index]
        if not current or current.Name ~= expected.name or current.ClassName ~= expected.class then
            self:_schedule()
            return false
        end
        current = current.Parent
    end
    if current == self.root then return true end
    self:_schedule()
    return false
end

function Discovery:_visible(record, bounds)
    local object = record.object
    local current = object
    while current and current ~= self.root do
        if isA(current, "GuiObject") and not current.Visible then return false end
        if isA(current, "ScreenGui") and not current.Enabled then return false end
        if isA(current, "CanvasGroup") and current.GroupTransparency >= 1 then return false end
        current = current.Parent
    end
    if current ~= self.root then return false end
    if not bounds and record.baselineRect then
        local size = object.AbsoluteSize
        return size ~= nil and size.X > 0 and size.Y > 0
    end
    bounds = bounds or Coordinates.rect(object)
    if not bounds or bounds.w <= 0 or bounds.h <= 0 then return false end
    if not record.baselineRect then record.baselineRect = bounds end
    return true, bounds
end

function Discovery:_metadata(object, childCache)
    local result = self.metadata[object]
    if result then return result end
    result = {scales = {}}
    local list = childCache and childCache[object] or children(object)
    if childCache then childCache[object] = list end
    for _, child in ipairs(list) do
        if isA(child, "GuiObject") then
            result.hasGuiChild = true
        else
            local kind = MODIFIER_KIND[child.ClassName]
            if kind then
                result.modifiers = result.modifiers or {}
                result.modifiers[child] = kind
                if kind == "scale" then result.scales[#result.scales + 1] = child
                elseif kind == "stroke" then
                    result.strokes = result.strokes or {}
                    result.strokes[#result.strokes + 1] = child
                elseif kind == "layout" then
                    result.multipleLayouts = result.layout ~= nil
                    result.layout = child
                else result[kind] = true end
            end
        end
    end
    if result.layout and result.layout.ClassName == "UIListLayout" then
        for _, child in ipairs(list) do
            if isA(child, "GuiObject") and self:_metadata(child, childCache).flex then result.flexChild = true; break end
        end
    end
    self.metadata[object] = result
    return result
end

function Discovery:_geometryLimits(record, childCache)
    local object = record.object
    if record.descriptor.ambiguous then return "Ambiguous HUD identity. Choose a uniquely named layer.", true end
    local current, localRotated = object, false
    while current and current ~= self.root do
        if isA(current, "GuiObject") then
            local ok, rotation = pcall(function() return current.Rotation end)
            if not ok or not Util.finite(rotation) then
                return "GUI geometry is unavailable.", current == object, localRotated
            end
            if rotated(rotation) then
                if current == object then localRotated = true
                else return "A rotated parent prevents direct movement or resizing.", false, localRotated end
            end
            local scales = self:_metadata(current, childCache).scales
            if #scales > 1 then return "Multiple UIScale objects prevent direct movement or resizing.", false, localRotated end
            if scales[1] then
                local value = scales[1].Scale
                if not Util.finite(value) or value <= 0 then
                    return "Invalid UIScale prevents direct movement or resizing.", false, localRotated
                end
            end
        end
        current = current.Parent
    end
    if current ~= self.root then return "Layer is no longer in PlayerGui.", true end
    return nil, false, localRotated
end

local function flexValue(value)
    return value ~= nil and not enumIs(value, "None")
end

local function propertyCapability(record, property, reason)
    if reason then return {supported = false, reason = reason} end
    local overwritten = record.overwrittenProperties
    if overwritten and overwritten[property] or not overwritten and record.managedByScript and (property == "position" or property == "size") then
        local suspended = record.suspendedOperations and record.suspendedOperations[property]
            or not record.suspendedOperations and record.experimentalSuspended
        return {
            supported = record.experimentalApproved and not suspended, experimental = true,
            reason = suspended and "The game repeatedly replaced this change. Approval was suspended for this property."
                or not record.experimentalApproved and "The game replaced this change. Approve a reversible experiment to retry."
                or nil,
        }
    end
    return {supported = true}
end

function Discovery:_classify(record, childCache)
    local object = record.object
    local geometryReason, inaccessible, localRotated = self:_geometryLimits(record, childCache)
    record.localRotated = localRotated == true
    local own = self:_metadata(object, childCache)
    local parent = object.Parent and self:_metadata(object.Parent, childCache) or EMPTY
    local layout = parent.layout
    local grandparent = object.Parent and object.Parent.Parent
    local outerLayout = grandparent and self:_metadata(grandparent, childCache).layout
    if outerLayout and outerLayout.ClassName == "UITableLayout" then layout = outerLayout end
    local managed = {}
    record.classificationRevision = self.classificationRevision
    record.experimentalApproved = self.approved[record.key] == true
    if layout then
        managed.position = "The parent " .. layout.ClassName .. " positions this layer. Select the parent to move the bar."
        if layout.ClassName ~= "UIListLayout" or parent.multipleLayouts then
            managed.size = "The parent layout controls this layer's size."
        else
            managed.rotation = "The parent list layout controls this layer's rotation."
            if flexValue(layout.HorizontalFlex) or flexValue(layout.VerticalFlex) or layout.Wraps == true or parent.flexChild
                or layout.ItemLineAlignment ~= nil and not enumIs(layout.ItemLineAlignment, "Automatic") then
                managed.size = "The parent flex layout manages this layer's size."
            end
        end
    end
    if layout and layout == record.observedGeometryController and record.observedGeometryBlocks then
        for property, reason in pairs(record.observedGeometryBlocks) do managed[property] = managed[property] or reason end
    end
    if not managed.size and own.constraint then managed.size = "A size or aspect ratio constraint controls this layer's size." end
    if not managed.size and flexValue(object.AutomaticSize) then managed.size = "Automatic Size controls this layer's size." end
    record.layoutController, record.managedProperties = layout, managed

    local position = propertyCapability(record, "position", inaccessible and geometryReason or managed.position)
    local size = propertyCapability(record, "size", inaccessible and geometryReason or managed.size)
    local move = geometryReason and {supported = false, reason = geometryReason} or position
    local resizeReason = geometryReason or localRotated and "Reset rotation before resizing this layer."
    local resize = resizeReason and {supported = false, reason = resizeReason} or size
    local rotation = propertyCapability(record, "rotation", inaccessible and geometryReason or managed.rotation)
    local rotationHandle = geometryReason and {supported = false, reason = geometryReason} or rotation
    local transparency = propertyCapability(record, "transparency", inaccessible and geometryReason or nil)
    local ownOpacity, groupOpacity, originallyHiddenGroup = self.appearance:available(record, own.strokes)
    record.originalOpacityPaint = ownOpacity
    local opacity = propertyCapability(record, "opacity", inaccessible and geometryReason
        or not ownOpacity and "This layer has no visible appearance of its own." or nil)
    local opacityContents = propertyCapability(record, "opacity", inaccessible and geometryReason
        or (originallyHiddenGroup or not (ownOpacity or groupOpacity or #(record.childKeys or EMPTY) > 0))
            and "This layer has no editable visible contents." or nil)
    record.capabilities = {
        move = move, resize = resize, position = position, size = size, rotation = rotation, transparency = transparency,
        groupMove = move, groupResize = move.supported and resize or move,
        rotationHandle = rotationHandle, groupRotate = move.supported and rotationHandle or move,
        opacity = opacity, opacityElement = opacity, opacityContents = opacityContents,
        visual = {supported = rotation.supported or opacity.supported or opacityContents.supported,
            reason = not rotation.supported and opacity.reason or nil},
        container = {supported = record.parentKey ~= nil, reason = not record.parentKey and "No accessible containing layer." or nil},
    }
    record.editable = move.supported or resize.supported or record.capabilities.visual.supported or transparency.supported
    record.experimental = position.experimental == true or size.experimental == true or rotation.experimental == true
        or transparency.experimental == true or opacity.experimental == true or opacityContents.experimental == true
    record.reason = move.reason or resize.reason or rotation.reason or transparency.reason
end

function Discovery:_layerPolicy(record)
    local eligible = not record.descriptor.ambiguous
    record.ignored = eligible and self.selectionPolicy.ignored[record.key] == true
    record.locked = eligible and self.selectionPolicy.locked[record.key] == true
end

function Discovery:setSelectionPolicy(policy)
    policy = policy or EMPTY
    self.selectionPolicy = {
        smartSelection = policy.smartSelection ~= false,
        skipTransparent = policy.skipTransparent ~= false,
        ignored = policy.ignored or EMPTY,
        locked = policy.locked or EMPTY,
    }
    for _, record in ipairs(self.ordered) do self:_layerPolicy(record) end
    self:_notify("presentation")
end

function Discovery:_notify(reason)
    if self.destroyed then return end
    self.revision = self.revision + 1
    if self.onChanged then
        local ok, err = pcall(self.onChanged, reason)
        if not ok then self.log("Discovery callback failed: " .. tostring(err):sub(1, 180)) end
    end
end

function Discovery:_schedule()
    if self.destroyed or self.queued then return end
    self.queued = true
    local function run()
        if self.destroyed then return end
        self.queued = false
        self:refresh()
    end
    if task and task.delay then task.delay(0.08, run) else run() end
end

function Discovery:_presentation(reclassify, layoutChanged)
    if self.destroyed or self.queued then return end
    self.classificationPending = self.classificationPending or reclassify
    self.layoutPresentationPending = self.layoutPresentationPending or layoutChanged
    if self.presentationQueued then return end
    self.presentationQueued = true
    local function run()
        self.presentationQueued = false
        local reclassifyPending, layoutPending = self.classificationPending, self.layoutPresentationPending
        self.classificationPending, self.layoutPresentationPending = nil, nil
        if not self.destroyed and not self.queued then
            if reclassifyPending then self.classificationRevision = self.classificationRevision + 1 end
            self:_notify(layoutPending and "layout" or "presentation")
        end
    end
    if task and task.delay then task.delay(0.04, run) else run() end
end

function Discovery:_invalidateModifier(owner, modifier)
    if not owner then return end
    self.metadata[owner] = nil
    if modifier == "flex" and owner.Parent then self.metadata[owner.Parent] = nil end
end

function Discovery:_watch(object, childCache, modifier)
    local connections = self.objectConnections[object]
    local new = not connections
    if new then
        connections = {}
        self.objectConnections[object] = connections
    end
    local function watch(name, callback)
        local ok, signal = pcall(function() return object:GetPropertyChangedSignal(name) end)
        if ok and signal then connections[#connections + 1] = signal:Connect(callback) end
    end
    if modifier then
        if not new then return end
        connections.modifierParent = object.Parent
        watch("Parent", function()
            -- Reparenting inside PlayerGui can change the modifier without a root descendant event.
            local previous, parent = connections.modifierParent, object.Parent
            self:_invalidateModifier(previous, modifier)
            self:_invalidateModifier(parent, modifier)
            connections.modifierParent = parent
            self:_presentation(true, modifier == "layout")
        end)
        if modifier == "scale" then
            local valid = Util.finite(object.Scale) and object.Scale > 0
            watch("Scale", function()
                local changed = Util.finite(object.Scale) and object.Scale > 0
                if changed ~= valid then self:_presentation(true) end
                valid = changed
            end)
        elseif modifier == "layout" and object.ClassName == "UIListLayout" then
            for _, name in ipairs({"HorizontalFlex", "VerticalFlex", "Wraps", "ItemLineAlignment"}) do
                watch(name, function() self:_presentation(true) end)
            end
        elseif modifier == "stroke" then
            watch("Enabled", function() self:_presentation(true) end)
            local paints = object.Thickness > 0
            watch("Thickness", function()
                local nextPaints = object.Thickness > 0
                if nextPaints ~= paints then self:_presentation(true) end
                paints = nextPaints
            end)
        end
        return
    end
    local gui = isA(object, "GuiObject")
    if new then
        watch("Name", function() self:_schedule() end)
        if isA(object, "ScreenGui") then
            watch("Enabled", function() self:_presentation() end)
        elseif gui then
            watch("Visible", function() self:_presentation() end)
            watch("AutomaticSize", function() self:_presentation(true) end)
            if isA(object, "CanvasGroup") then
                local hidden = object.GroupTransparency >= 1
                watch("GroupTransparency", function()
                    local nextHidden = object.GroupTransparency >= 1
                    if hidden ~= nextHidden then self:_presentation() end
                    hidden = nextHidden
                end)
            end
        end
    end
    if gui and not connections.rotates and self:_metadata(object, childCache).hasGuiChild then
        connections.rotates = true
        local wasRotated = rotated(object.Rotation)
        watch("Rotation", function()
            local isRotated = rotated(object.Rotation)
            if isRotated ~= wasRotated then self:_presentation(true) end
            wasRotated = isRotated
        end)
    end
    return gui or object.ClassName == "ScreenGui"
end

local function enclosingScreen(object, root)
    local current = object.Parent
    while current and current ~= root do
        if isA(current, "ScreenGui") then return current end
        if isA(current, "LayerCollector") then return nil end
        current = current.Parent
    end
    return nil
end

function Discovery:refresh()
    if self.destroyed then return end
    local startedAt = os.clock()
    local ok, descendants = pcall(function() return self.root:GetDescendants() end)
    if not ok then self.log("PlayerGui discovery unavailable") return end
    local old, indexed, byObject, ordered, watched = self.byObject, {}, {}, {}, {}
    local childCache, siblingCache, containerNames, containerSiblings = {}, {}, {}, {}
    self.metadata = {}
    self.classificationRevision = self.classificationRevision + 1
    for _, object in ipairs(descendants) do
        if isA(object, "GuiObject") and not self:_excluded(object) then
            local screen = enclosingScreen(object, self.root)
            local success, descriptor
            if screen then success, descriptor = pcall(Identity.descriptor, object, self.root, childCache, siblingCache) end
            if success and descriptor then
                local key = Identity.key(descriptor)
                local record = old[object]
                if not record then
                    local baseline = Discovery.serialize(object)
                    if baseline then record = {object = object, baseline = baseline, failures = 0} end
                end
                if record then
                    record.key, record.descriptor, record.builtin, record.screen = key, descriptor, descriptor.builtin, screen
                    record.interactive = isA(object, "GuiButton") or isA(object, "TextBox")
                    record.displayName, record.typeIcon = SmartLayers.name(record)
                    record.parentKey, record.childKeys, record.depth = nil, {}, 0
                    record.functionalStatus = record.builtin and "Visual geometry only. Functional touch region unverified." or nil
                    record.visible = self:_visible(record)
                    record.visibility = record.visible and "visible" or "hidden"
                    self:_layerPolicy(record)
                    if not indexed[key] then
                        indexed[key] = record
                        ordered[#ordered + 1] = record
                    else
                        record.editable, record.reason = false, "Ambiguous GUI identity"
                        indexed[key].editable, indexed[key].reason = false, "Ambiguous GUI identity"
                    end
                    byObject[object] = record
                    local current = object
                    while current and current ~= self.root and not watched[current] do
                        watched[current] = true
                        if not self:_watch(current, childCache) then
                            local names = containerNames[current.Parent] or {}
                            names[siblingName(current)] = true
                            containerNames[current.Parent] = names
                        end
                        for modifier, kind in pairs(self:_metadata(current, childCache).modifiers or EMPTY) do
                            watched[modifier] = true
                            self:_watch(modifier, nil, kind)
                        end
                        current = current.Parent
                    end
                end
            end
        end
    end
    for _, record in ipairs(ordered) do
        local ancestor = record.object.Parent
        while ancestor and ancestor ~= record.screen do
            local parent = byObject[ancestor]
            if parent then
                if not record.parentKey then
                    record.parentKey = parent.key
                    parent.childKeys[#parent.childKeys + 1] = record.key
                end
                record.depth = record.depth + 1
            end
            ancestor = ancestor.Parent
        end
        self:_classify(record, childCache)
    end
    for object, connections in pairs(self.objectConnections) do
        if not watched[object] then
            disconnectAll(connections)
            self.objectConnections[object] = nil
        end
    end
    for parent, names in pairs(containerNames) do
        for sibling in pairs(siblingCache[parent] or EMPTY) do
            if names[siblingName(sibling)] then containerSiblings[sibling] = true end
        end
    end
    table.sort(ordered, function(a, b) return a.key < b.key end)
    for _, record in ipairs(ordered) do table.sort(record.childKeys) end
    self.records, self.byObject, self.ordered, self.siblingOrder = indexed, byObject, ordered, siblingCache
    self.containerNames, self.containerSiblings = containerNames, containerSiblings
    self.stats.scans = self.stats.scans + 1
    self.stats.indexed, self.stats.lastScanMs = #ordered, (os.clock() - startedAt) * 1000
    self:_notify("structure")
end

function Discovery:start(onChanged)
    if self.started or self.destroyed then return end
    self.started, self.onChanged = true, onChanged
    self.connections[#self.connections + 1] = self.root.DescendantAdded:Connect(function(object)
        local modifier = MODIFIER_KIND[object.ClassName]
        local parent = object.Parent
        local container = self.containerNames[parent]
        local identityMayChange = object.ClassName == "ScreenGui" or container and container[siblingName(object)]
        if not identityMayChange and (not modifier and not isA(object, "GuiObject") or not enclosingScreen(object, self.root)) then return end
        if self:_excluded(object) then return end
        self:_invalidateModifier(parent, modifier)
        if modifier then
            self:_watch(object, nil, modifier)
            self:_presentation(true, modifier == "layout")
        else self:_schedule() end
    end)
    self.connections[#self.connections + 1] = self.root.DescendantRemoving:Connect(function(object)
        local modifier = MODIFIER_KIND[object.ClassName]
        local connections = self.objectConnections[object]
        local record = self.byObject[object]
        if not connections and not record and not self.containerSiblings[object] and object.ClassName ~= "ScreenGui" then return end
        if not connections and self:_excluded(object) then return end
        local parent = object.Parent
        self:_invalidateModifier(parent, modifier)
        if modifier and connections then self:_invalidateModifier(connections.modifierParent, modifier) end
        if record then
            if self.records[record.key] == record then self.records[record.key] = nil end
            self.byObject[object] = nil
        end
        disconnectAll(connections)
        self.objectConnections[object] = nil
        if modifier then self:_presentation(true, modifier == "layout") else self:_schedule() end
    end)
    self.log("Discovery limited to accessible on-screen PlayerGui objects")
    self:refresh()
end

function Discovery:get(key)
    local record = self.records[key]
    if not record or not self:_attached(record) then return nil end
    if not record.baselineRect then record.visible = self:_visible(record) end
    local angle = record.object.Rotation
    if record.classificationRevision ~= self.classificationRevision or Util.finite(angle) and rotated(angle) ~= record.localRotated
        or self.appearance:hasNewContent(record) then
        self:_classify(record)
    end
    self:_layerPolicy(record)
    return record
end

function Discovery:match(descriptor)
    if type(descriptor) ~= "table" or descriptor.ambiguous or type(descriptor.path) ~= "table" then return nil end
    local ok, key = pcall(Identity.key, descriptor)
    local record = ok and self:get(key) or nil
    if record and Identity.same(descriptor, record.descriptor) then return record end
    return nil
end

local function rotation(object)
    return object.AbsoluteRotation or object.Rotation or 0
end

local function visualBounds(bounds, angle)
    if not rotated(angle) then return bounds end
    local radians = math.rad(angle)
    local sin, cos = math.abs(math.sin(radians)), math.abs(math.cos(radians))
    local w, h = bounds.w * cos + bounds.h * sin, bounds.w * sin + bounds.h * cos
    return {x = bounds.x + (bounds.w - w) / 2, y = bounds.y + (bounds.h - h) / 2, w = w, h = h}
end

local function containsRotated(bounds, angle, x, y)
    if not rotated(angle) then return Coordinates.contains(bounds, x, y) end
    local radians = math.rad(-angle)
    local sin, cos = math.sin(radians), math.cos(radians)
    local dx, dy = x - bounds.x - bounds.w / 2, y - bounds.y - bounds.h / 2
    return math.abs(dx * cos - dy * sin) <= bounds.w / 2 and math.abs(dx * sin + dy * cos) <= bounds.h / 2
end

local function scrollWindow(ancestor, bounds)
    local window = ancestor.AbsoluteWindowSize
    if not window then return bounds end
    local left = enumIs(ancestor.VerticalScrollBarPosition, "Left")
    return {
        x = bounds.x + (left and math.max(0, bounds.w - window.X) or 0), y = bounds.y,
        w = math.min(bounds.w, window.X), h = math.min(bounds.h, window.Y),
    }
end

local function clippingAncestor(ancestor)
    if isA(ancestor, "GuiObject") and ancestor.ClipsDescendants and not rotated(rotation(ancestor)) then
        local bounds = Coordinates.rect(ancestor)
        if bounds and isA(ancestor, "ScrollingFrame") then return scrollWindow(ancestor, bounds) end
        return bounds
    end
    return nil
end

function Discovery:_clip(record, bounds, deviceArea)
    if record.screen.ClipToDeviceSafeArea and not enumIs(record.screen.ScreenInsets, "None") then
        if not deviceArea and enumIs(record.screen.ScreenInsets, "DeviceSafeInsets") then
            deviceArea = Coordinates.rect(record.screen)
        end
        if deviceArea then bounds = Coordinates.intersection(bounds, deviceArea) end
    end
    local ancestor = record.object.Parent
    while bounds and ancestor and ancestor ~= record.screen do
        local clip = clippingAncestor(ancestor)
        if clip then bounds = Coordinates.intersection(bounds, clip) end
        ancestor = ancestor.Parent
    end
    return bounds
end

function Discovery:_deviceArea()
    return Coordinates.insetRect(self.guiService, Enum and Enum.ScreenInsets and Enum.ScreenInsets.DeviceSafeInsets)
end

function Discovery:visibleRect(record)
    if not record or not record.screen or not self:_attached(record) then return nil end
    local bounds = Coordinates.rect(record.object)
    if not bounds or not self:_visible(record, bounds) then return nil end
    return self:_clip(record, visualBounds(bounds, rotation(record.object)), self:_deviceArea())
end

function Discovery:_painted(record)
    return SmartLayers.painted(record.object, self:_metadata(record.object).strokes)
end

function Discovery:_hasVisibleContent(record, deviceArea, original)
    local pending = {record}
    local nextRecord, inspected = 1, 0
    while pending[nextRecord] do
        local current = pending[nextRecord]
        nextRecord = nextRecord + 1
        for _, key in ipairs(current.childKeys) do
            local child = self.records[key]
            if child and self:_visible(child) then
                if original and child.originalOpacityPaint or not original and self:_painted(child) then
                    local bounds = Coordinates.rect(child.object)
                    if bounds and self:_clip(child, visualBounds(bounds, rotation(child.object)), deviceArea) then return true end
                end
                pending[#pending + 1] = child
            end
            inspected = inspected + 1
            if inspected >= 32 then return false end
        end
    end
    return false
end

function Discovery:_inspectPresentation(record, shown, clipped, deviceArea)
    record.visible = shown and clipped ~= nil
    local painted, borderWidth
    if record.visible then painted, borderWidth = self:_painted(record) end
    if not shown then record.visibility = "hidden"
    elseif not clipped then record.visibility = "clipped"
    elseif painted then record.visibility = "visible"
    elseif #record.childKeys > 0 and self:_hasVisibleContent(record, deviceArea) then record.visibility = "container"
    else record.visibility = "transparent" end
    return record.visibility, borderWidth
end

function Discovery:list(mode)
    local result = {}
    local deviceArea = mode and self:_deviceArea()
    for _, record in ipairs(self.ordered) do
        if self.byObject[record.object] and self:_attached(record) then
            local bounds = mode and Coordinates.rect(record.object)
            local shown = self:_visible(record, bounds)
            if mode then
                local clipped = shown and bounds and self:_clip(record, visualBounds(bounds, rotation(record.object)), deviceArea) or nil
                self:_inspectPresentation(record, shown, clipped, deviceArea)
            else record.visible = shown end
            self:_layerPolicy(record)
            if record.classificationRevision ~= self.classificationRevision then self:_classify(record) end
            if mode == "all" or mode == "ignored" and record.ignored or mode == "locked" and record.locked
                or mode == "editable" and record.editable and not record.locked
                or (mode == nil or mode == "visible") and record.visible then
                result[#result + 1] = record
            end
        end
    end
    return result
end

local function structural(record, bounds, screenBounds, metadata)
    if record.object.Name == "TouchControlFrame" and record.screen.Name == "TouchGui" then return true end
    local container = isA(record.object, "Frame") or isA(record.object, "ScrollingFrame") or isA(record.object, "CanvasGroup")
    if not container then return false end
    local broad = screenBounds and bounds.w * bounds.h >= screenBounds.w * screenBounds.h * 0.4
    local transparent = record.object.BackgroundTransparency >= 0.95
    return (broad and (metadata.hasGuiChild or transparent)) or (metadata.hasGuiChild and transparent)
end

function Discovery:_drawPath(record)
    local path, current = {}, record.object
    while current and current ~= self.root do
        local parent = current.Parent
        local order = self.siblingOrder[parent]
        local sibling = order and order[current]
        local z = isA(current, "GuiObject") and current.ZIndex or 0
        table.insert(path, 1, {z = z, order = sibling and sibling.index or 0})
        current = parent
    end
    return path
end

local function frontmost(a, b)
    local ad, bd = a.record.screen.DisplayOrder, b.record.screen.DisplayOrder
    if ad ~= bd then return ad > bd end
    if a.record.screen == b.record.screen and enumIs(a.record.screen.ZIndexBehavior, "Global") then
        if a.record.object.ZIndex ~= b.record.object.ZIndex then return a.record.object.ZIndex > b.record.object.ZIndex end
    end
    for index = 1, math.min(#a.drawPath, #b.drawPath) do
        local left, right = a.drawPath[index], b.drawPath[index]
        if left.z ~= right.z then return left.z > right.z end
        if left.order ~= right.order then return left.order > right.order end
    end
    if #a.drawPath ~= #b.drawPath then return #a.drawPath > #b.drawPath end
    return a.record.key < b.record.key
end

function Discovery:_hits(x, y, through)
    if not Util.finite(x) or not Util.finite(y) then return {}, false, {} end
    local hitX, hitY = Coordinates.hitPoint(x, y)
    local ok, objects = pcall(function() return self.root:GetGuiObjectsAtPosition(hitX, hitY) end)
    local native = ok and type(objects) == "table"
    local candidates, seen, screenBounds, byKey = {}, {}, {}, {}
    local deviceArea = self:_deviceArea()
    local function consider(record, index)
        if not record or seen[record] or not self.byObject[record.object] then return end
        seen[record] = true
        local bounds = Coordinates.rect(record.object)
        if not bounds or bounds.w <= 0 or bounds.h <= 0 then return end
        local angle = rotation(record.object)
        if not index and not containsRotated(bounds, angle, x, y) then return end
        if not self:_attached(record) then return end
        local shown = self:_visible(record, bounds)
        if not shown and not through then return end
        local clipped = self:_clip(record, visualBounds(bounds, angle), deviceArea)
        if not Coordinates.contains(clipped, index and hitX or x, index and hitY or y) then return end
        self:_classify(record)
        self:_layerPolicy(record)
        if screenBounds[record.screen] == nil then screenBounds[record.screen] = Coordinates.rect(record.screen) or false end
        local metadata = self:_metadata(record.object)
        local area = screenBounds[record.screen]
        local broad = structural(record, clipped, area, metadata)
        local compact = not area or clipped.w * clipped.h < area.w * area.h * 0.22
        local visibility, borderWidth = self:_inspectPresentation(record, shown, clipped, deviceArea)
        local paintedAtPoint = visibility == "visible"
        if paintedAtPoint and borderWidth and not rotated(angle) then
            local edgeDistance = math.min(x - bounds.x, bounds.x + bounds.w - x, y - bounds.y, bounds.y + bounds.h - y)
            paintedAtPoint = edgeDistance <= borderWidth + 1
        end
        local actionable = SmartLayers.actionable(record)
        local faded = visibility == "transparent" and (record.originalOpacityPaint
            or #record.childKeys > 0 and self:_hasVisibleContent(record, deviceArea, true))
        local candidate = {record = record, nativeIndex = index, actionable = actionable, broad = broad,
            shown = shown, painted = paintedAtPoint, container = visibility == "container", compact = compact, faded = faded,
            drawPath = not index and self:_drawPath(record) or nil}
        candidates[#candidates + 1] = candidate
        byKey[record.key] = candidate
    end
    if native then
        for index, object in ipairs(objects) do consider(self.byObject[object], index) end
    end
    if through or not native then
        for _, record in ipairs(self.ordered) do consider(record) end
    end
    local policy = self.selectionPolicy
    local point, repeated = {x = x, y = y}, {}
    if policy.smartSelection then
        local originalCount = #candidates
        for i = 1, originalCount do
            local candidate = candidates[i]
            local record = candidate.record
            local composed = #record.childKeys > 1 and candidate.compact
            local actionPart = candidate.actionable and candidate.compact and record.parentKey and not record.builtin
            if not record.ignored and (candidate.painted and (SmartLayers.decorative(record) or composed)
                or actionPart and not candidate.faded) then
                local scopes = ControlScopes.resolve(self, candidate.record, point, repeated)
                local whole = scopes.whole
                if whole and whole == candidate.record then candidate.inferred = composed end
                if whole and whole ~= candidate.record then
                    if not seen[whole] then consider(whole, candidate.nativeIndex and candidate.nativeIndex + 0.01 or nil) end
                    local owner = byKey[whole.key]
                    if owner and owner.shown and not owner.faded then
                        candidate.controlOwner = owner
                        owner.inferred = true
                        if candidate.painted then
                            local current = owner.controlLayer
                            local first = not current or candidate.nativeIndex and current.nativeIndex
                                and candidate.nativeIndex < current.nativeIndex
                                or not candidate.nativeIndex and current and not current.nativeIndex and frontmost(candidate, current)
                            if first then owner.controlLayer = candidate end
                        end
                        if candidate.nativeIndex and owner.nativeIndex then
                            owner.nativeIndex = math.min(owner.nativeIndex, candidate.nativeIndex + 0.01)
                        end
                    end
                end
            end
        end
    end
    for _, candidate in ipairs(candidates) do
        local record = candidate.record
        local actionParent = candidate.controlOwner
        local dynamic = record.builtin == "DynamicThumbstickFrame"
        local transparent = not candidate.inferred and not candidate.painted and not (candidate.actionable and candidate.compact)
            and not (record.builtin and not dynamic)
        candidate.skip = not candidate.shown or record.ignored or policy.skipTransparent and (dynamic or transparent or candidate.faded)
            or policy.smartSelection and actionParent and actionParent.record.ignored
        local priority = 7
        if not candidate.shown then priority = 9
        elseif dynamic then priority = 6
        elseif (record.builtin or not actionParent and candidate.actionable and candidate.compact) and (candidate.painted or candidate.container)
            or candidate.inferred then priority = 2
        elseif candidate.painted and not actionParent and not candidate.broad then priority = 3
        elseif candidate.actionable and candidate.compact then priority = 4
        elseif candidate.painted then priority = 5 end
        candidate.priority = priority
    end
    table.sort(candidates, function(a, b)
        if policy.smartSelection and a.priority ~= b.priority then return a.priority < b.priority end
        if a.nativeIndex and b.nativeIndex then return a.nativeIndex < b.nativeIndex end
        if a.nativeIndex or b.nativeIndex then return a.nativeIndex ~= nil end
        return frontmost(a, b)
    end)
    local result, primary, dragEligible, primaryCandidate = {}, false, {}, nil
    for index, candidate in ipairs(candidates) do
        result[index] = candidate.record
        if not primary and not candidate.skip then primary, primaryCandidate = candidate.record, candidate end
        if candidate.shown and not candidate.record.ignored and not (policy.skipTransparent and candidate.faded) then
            dragEligible[candidate.record.key] = true
        end
    end
    local chosen = primaryCandidate or candidates[1]
    if chosen then
        local layer = chosen.controlLayer and chosen.controlLayer.record or chosen.record
        local scopes = ControlScopes.resolve(self, layer, point, repeated)
        if primary and scopes.whole == primary then scopes.current = "whole" end
        result.controlScopes = scopes
    end
    -- Transparent gameplay containers remain available through explicit overlap selection.
    return result, primary, dragEligible
end

function Discovery:controlScopes(key)
    local record = self:get(key)
    if not record then return nil end
    if record.controlScopeRevision ~= self.revision then
        record.controlScope = ControlScopes.resolve(self, record)
        record.controlScopeRevision = self.revision
    end
    return record.controlScope
end

function Discovery:controlLayers(key)
    return ControlScopes.layers(self, self:get(key))
end

function Discovery:arrangementRoots(keys)
    if type(keys) ~= "table" or #keys == 0 then return nil, "Select complete controls to arrange." end
    local records, chosen = {}, {}
    for _, key in ipairs(keys) do
        local record = self:get(key)
        if not record then return nil, "A selected control is no longer available." end
        if chosen[record.object] then return nil, "Select each control only once." end
        records[#records + 1], chosen[record.object] = record, true
    end
    local repeated = {}
    for _, record in ipairs(records) do
        local ancestor = record.object.Parent
        while ancestor and ancestor ~= self.root do
            if chosen[ancestor] then return nil, "Select either a control or its parent, not both." end
            ancestor = ancestor.Parent
        end
        self:_classify(record)
        local scopes = ControlScopes.resolve(self, record, nil, repeated)
        local reason = ControlScopes.arrangementReason(self, record, scopes)
        if reason then return nil, reason end
    end
    return records
end

function Discovery:meaningfulLayers(selectedKeys, records)
    if self.meaningfulRevision ~= self.revision or records and self.meaningfulSource ~= records then
        records = records or self:list("all")
        local meaningful, repeated = {}, {}
        for _, record in ipairs(records) do
            local object = record.object
            local visible = record.visibility == "visible" or record.visibility == "container"
            local faded = record.visibility == "transparent" and record.originalOpacityPaint
            local fadedGroup = object.ClassName == "CanvasGroup" and object.Visible and (object.GroupTransparency or 0) >= 1
                and record.capabilities and record.capabilities.opacityContents.supported
            if record.locked then meaningful[record.key] = true end
            if not record.ignored and (visible or faded or fadedGroup) then
                local decor = SmartLayers.decorative(record)
                local control = record.builtin or record.interactive or SmartLayers.actionable(record)
                if control or decor or #(record.childKeys or EMPTY) > 1 then
                    local scope = ControlScopes.resolve(self, record, nil, repeated)
                    local whole = scope.whole
                    if whole and not whole.ignored then meaningful[whole.key] = true
                    elseif (visible and decor and (SmartLayers.hasImage(object) or SmartLayers.hasText(object))) or fadedGroup
                        or (scope.current == "container" and visible) then
                        meaningful[record.key] = true
                    end
                end
            end
        end
        self.meaningfulRevision, self.meaningfulSource, self.meaningfulKeys = self.revision, records, meaningful
    end
    local base, result = self.meaningfulKeys or EMPTY, nil
    for _, key in ipairs(selectedKeys or EMPTY) do
        if not base[key] and self.records[key] then
            if not result then
                result = {}
                for member in pairs(base) do result[member] = true end
            end
            result[key] = true
        end
    end
    return result or base
end

local layoutFields = {
    UIGridLayout = {"FillDirectionMaxCells", "CellSize", "CellPadding"},
    UIListLayout = {"Wraps", "HorizontalFlex", "VerticalFlex", "ItemLineAlignment", "Padding"},
    UITableLayout = {"FillEmptySpaceColumns", "FillEmptySpaceRows", "Padding"},
}

local function layoutDetails(discovery, record, scopes)
    local layout = record.layoutController
    local target = "layer"
    if not layout then layout, target = discovery:_metadata(record.object).layout, "contents" end
    if not layout and scopes.whole then layout, target = scopes.whole.layoutController, "whole" end
    if not layout then return nil end
    local properties = {}
    local function read(names)
        for _, name in ipairs(names) do
            local ok, value = pcall(function() return layout[name] end)
            if ok and value ~= nil then
                local kind = type(value)
                if kind == "userdata" then properties[name] = tostring(value)
                elseif kind == "string" or kind == "number" or kind == "boolean" then properties[name] = value end
            end
        end
    end
    read({"FillDirection", "SortOrder", "HorizontalAlignment", "VerticalAlignment"})
    read(layoutFields[layout.ClassName] or EMPTY)
    return {name = layout.Name, class = layout.ClassName, properties = properties, target = target}
end

function Discovery:controlDiagnostic(key)
    local record = self:get(key)
    if not record then return nil end
    self:_classify(record)
    local scopes = ControlScopes.resolve(self, record)
    local movement = self:abilityMovement(key, true)
    local rect, path, modifiers = Coordinates.rect(record.object), {}, {}
    if rect then
        local device = self:_deviceArea()
        local shown = self:_visible(record, rect)
        local clipped = shown and self:_clip(record, visualBounds(rect, rotation(record.object)), device) or nil
        self:_inspectPresentation(record, shown, clipped, device)
    end
    for _, segment in ipairs(record.descriptor.path) do path[#path + 1] = segment.name end
    local object = record.object
    for _ = 1, 6 do
        if not object or object == self.root or object == record.screen then break end
        if self.byObject[object] then
            for modifier, kind in pairs(self:_metadata(object).modifiers or EMPTY) do
                if kind == "scale" or kind == "flex" or kind == "constraint" then
                    modifiers[#modifiers + 1] = modifier.ClassName .. " on " .. object.Name
                end
            end
            if flexValue(object.AutomaticSize) then modifiers[#modifiers + 1] = "Automatic Size on " .. object.Name end
        end
        object = object.Parent
    end
    table.sort(modifiers)
    local operations = {}
    for operation, capability in pairs(record.capabilities) do operations[operation] = capability end
    local reason = ControlScopes.arrangementReason(self, record, scopes)
    operations.arrange = {supported = reason == nil, reason = reason}
    return {name = record.displayName, rawName = record.object.Name, class = record.object.ClassName, path = path,
        rect = rect, scope = scopes.current, layout = layoutDetails(self, record, scopes), modifiers = modifiers,
        operations = operations, visibility = record.visibility, lastFailure = record.lastFailure,
        appearance = "unverified", touch = "unverified", artwork = movement and movement.visual and movement.visual.displayName,
        artworkReason = movement and movement.visualReason}
end

function Discovery:abilityMovement(key, refresh)
    local scopes = self:controlScopes(key)
    local whole = scopes and scopes.whole
    if not whole then return nil end
    local previous = whole.abilityMovement and whole.abilityMovement.visual
    if refresh or whole.abilityMovementRevision ~= self.revision or previous and previous.lastFailure ~= whole.abilityMovementFailure then
        if refresh then self:_classify(whole) end
        whole.abilityMovement = ControlScopes.abilityMovement(self, whole)
        whole.abilityMovementRevision = self.revision
        local visual = whole.abilityMovement.visual
        whole.abilityMovementFailure = visual and visual.lastFailure
    end
    return whole.abilityMovement
end

function Discovery:hit(x, y)
    return self:_hits(x, y)
end

function Discovery:hitThrough(x, y)
    return self:_hits(x, y, true)
end

function Discovery:alignmentRects(keys, focusBounds, limit)
    local omitted, candidates, screenBounds = {}, {}, {}
    for _, key in ipairs(keys or {}) do omitted[key] = true end
    local deviceArea = self:_deviceArea()
    for _, record in ipairs(self.ordered) do
        if not omitted[record.key] and self.byObject[record.object] then
            local bounds = Coordinates.rect(record.object)
            if screenBounds[record.screen] == nil then screenBounds[record.screen] = Coordinates.rect(record.screen) or false end
            if bounds and self:_attached(record) and self:_visible(record, bounds)
                and not structural(record, bounds, screenBounds[record.screen], self:_metadata(record.object)) then
                local ancestor, relative = record.object, false
                while ancestor and ancestor ~= record.screen do
                    local indexed = self.byObject[ancestor]
                    if indexed and omitted[indexed.key] then relative = true break end
                    ancestor = ancestor.Parent
                end
                bounds = not relative and self:_clip(record, visualBounds(bounds, rotation(record.object)), deviceArea) or nil
                if bounds then
                    local dx, dy = 0, 0
                    if focusBounds then
                        dx = bounds.x + bounds.w / 2 - focusBounds.x - focusBounds.w / 2
                        dy = bounds.y + bounds.h / 2 - focusBounds.y - focusBounds.h / 2
                    end
                    candidates[#candidates + 1] = {bounds = bounds, distance = dx * dx + dy * dy, key = record.key}
                end
            end
        end
    end
    table.sort(candidates, function(a, b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        return a.key < b.key
    end)
    local result = {}
    for index = 1, math.min(limit or 64, #candidates) do result[index] = candidates[index].bounds end
    return result
end

function Discovery:approve(key, enabled)
    local record = self:get(key)
    if not record then return false, "Element is missing" end
    if enabled and not record.experimental then return false, record.reason or "No experimental operation is available for this layer." end
    self.approved[key] = enabled == true or nil
    record.experimentalSuspended, record.failures = false, 0
    record.suspendedOperations, record.operationFailures = nil, nil
    self:_classify(record)
    self:_notify("presentation")
    return true, enabled and "Experimental override approved for this element" or "Experimental override disabled"
end

function Discovery:destroy()
    if self.destroyed then return end
    self.destroyed = true
    disconnectAll(self.connections)
    for _, connections in pairs(self.objectConnections) do disconnectAll(connections) end
    self.connections, self.objectConnections, self.records, self.byObject = {}, {}, {}, {}
    self.ordered, self.metadata, self.siblingOrder, self.containerNames, self.containerSiblings = {}, {}, {}, {}, {}
    self.meaningfulSource, self.meaningfulKeys = nil, nil
    self.onChanged = nil
end

return Discovery
