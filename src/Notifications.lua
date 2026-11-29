local Coordinates = require("Coordinates")
local Toast = require("axium/Toast")

local Notifications = {}

function Notifications.new(parent, services, options)
    options = options or {}
    return Toast.new(parent, services, {motion = options.motion, zIndex = options.zIndex, toLocal = Coordinates.screenToLocal})
end

return Notifications
