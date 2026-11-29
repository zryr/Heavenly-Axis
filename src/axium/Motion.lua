-- Motion channels replace earlier transitions on the same target.
local Motion = {}
Motion.__index = Motion

function Motion.new(services, options)
    options = options or {}
    return setmetatable({services = services or {}, reduced = options.reduced,
        onError = options.onError, active = {}, dead = false}, Motion)
end

function Motion:isReduced()
    local requested = self.reduced
    if type(requested) == "function" then
        local ok, setting = pcall(requested)
        requested = ok and setting
    end
    if requested == true then return true end
    local ok, setting = pcall(function()
        return self.services.GuiService and self.services.GuiService.ReducedMotionEnabled
    end)
    return ok and setting == true
end

local function apply(object, properties)
    for name, value in pairs(properties) do
        if object[name] ~= value then object[name] = value end
    end
end

function Motion:_complete(callback)
    if not callback then return end
    local ok, problem = pcall(callback)
    if not ok and self.onError then self.onError(problem) end
end

function Motion:_remove(object, channel)
    local channels = self.active[object]
    local job = channels and channels[channel]
    if not job then return nil end
    channels[channel] = nil
    if not next(channels) then self.active[object] = nil end
    if job.connection then job.connection:Disconnect() end
    return job
end

local function dispose(tween, cancel)
    if cancel then pcall(function() tween:Cancel() end) end
    pcall(function() tween:Destroy() end)
end

function Motion:cancel(object, channel)
    if channel ~= nil then
        local job = self:_remove(object, channel)
        if job then dispose(job.tween, true) end
        return
    end
    local channels = self.active[object]
    while channels and next(channels) do self:cancel(object, next(channels)) end
end

function Motion:snap(object, channel, properties, callback)
    if self.dead then return nil end
    self:cancel(object, channel)
    local ok, problem = pcall(apply, object, properties)
    if ok then self:_complete(callback)
    elseif self.onError then self.onError(problem) end
    return nil
end

function Motion:play(object, channel, properties, options, callback)
    if self.dead then return nil end
    options = options or {}
    channel = channel or "default"
    local duration = options.duration or .16
    local service = self.services.TweenService
    if self:isReduced() or not service or not TweenInfo or duration <= 0 then
        return self:snap(object, channel, properties, callback)
    end
    self:cancel(object, channel)
    local ok, tween = pcall(function()
        return service:Create(object, TweenInfo.new(duration,
            options.easingStyle or Enum.EasingStyle.Sine,
            options.easingDirection or Enum.EasingDirection.Out), properties)
    end)
    if not ok or not tween then return self:snap(object, channel, properties, callback) end
    local channels = self.active[object] or {}
    self.active[object] = channels
    local job = {tween = tween, goals = properties, callback = callback}
    channels[channel] = job
    job.connection = tween.Completed:Connect(function(state)
        if not self.active[object] or self.active[object][channel] ~= job then return end
        self:_remove(object, channel)
        dispose(tween, false)
        if state == Enum.PlaybackState.Completed then self:_complete(callback) end
    end)
    local played = pcall(function() tween:Play() end)
    if not played then return self:snap(object, channel, properties, callback) end
    return tween
end

function Motion:setReduced(setting)
    if self.dead then return end
    self.reduced = setting
    if not self:isReduced() then return end
    local pending = {}
    for object, channels in pairs(self.active) do
        for channel, job in pairs(channels) do
            pending[#pending + 1] = {object = object, channel = channel, job = job}
        end
    end
    for _, item in ipairs(pending) do
        local channels = self.active[item.object]
        if channels and channels[item.channel] == item.job then
            self:snap(item.object, item.channel, item.job.goals, item.job.callback)
        end
    end
end

function Motion:destroy()
    if self.dead then return end
    self.dead = true
    while next(self.active) do
        local object = next(self.active)
        self:cancel(object)
    end
end

return Motion
