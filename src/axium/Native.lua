local Native = {}

function Native.make(class, properties, parent)
    local instance = Instance.new(class)
    for name, value in pairs(properties or {}) do instance[name] = value end
    if parent and instance:IsA("GuiObject") and parent:IsA("GuiObject") and instance.ZIndex <= parent.ZIndex then
        instance.ZIndex = parent.ZIndex + 1
    end
    instance.Parent = parent
    return instance
end

function Native.with(defaults, overrides)
    for key, value in pairs(overrides or {}) do defaults[key] = value end
    return defaults
end

function Native.signal(object, name)
    local ok, signal = pcall(function() return object[name] end)
    if ok and signal then return signal end
    return nil
end

return Native
