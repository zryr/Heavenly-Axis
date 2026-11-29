-- Owns connections, instances and callbacks for a component or a dynamic view.
local Scope = {}
Scope.__index = Scope

function Scope.new(onError)
    return setmetatable({keys = {}, onError = onError, dead = false}, Scope)
end

local function cleanup(resource)
    if type(resource) == "function" then resource() return end
    if typeof and typeof(resource) == "Instance" then resource:Destroy() return end
    if typeof and typeof(resource) == "RBXScriptConnection" then resource:Disconnect() return end
    if resource.Disconnect then resource:Disconnect()
    elseif resource.destroy then resource:destroy()
    elseif resource.Destroy then resource:Destroy()
    elseif resource.cancel then resource:cancel()
    else error("Axium scope received an unsupported resource") end
end

function Scope:_cleanup(resource)
    local ok, problem = pcall(cleanup, resource)
    if not ok and self.onError then self.onError(problem) end
end

function Scope:_unlink(entry)
    if entry.previous then entry.previous.next = entry.next else self.first = entry.next end
    if entry.next then entry.next.previous = entry.previous else self.last = entry.previous end
    if entry.key ~= nil then self.keys[entry.key] = nil end
end

function Scope:remove(key, keep)
    local entry = self.keys[key]
    if not entry then return nil end
    self:_unlink(entry)
    if not keep then self:_cleanup(entry.resource) end
    return entry.resource
end

function Scope:add(resource, key)
    if resource == nil then return nil end
    if self.dead then self:_cleanup(resource); return resource end
    if key ~= nil then self:remove(key) end
    local previous = self.last
    local entry = {resource = resource, key = key, previous = previous}
    if previous then previous.next = entry else self.first = entry end
    self.last = entry
    if key ~= nil then self.keys[key] = entry end
    return resource
end

function Scope:destroy()
    if self.dead then return end
    self.dead = true
    while self.last do
        local entry = self.last
        self:_unlink(entry)
        self:_cleanup(entry.resource)
    end
end

return Scope
