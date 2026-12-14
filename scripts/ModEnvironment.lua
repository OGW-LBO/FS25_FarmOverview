-- Finds the global tables of other mods.

ModEnvironment = {}

--- Returns the environment of an active mod, or nil.
function ModEnvironment.get(modName)
    local environment = getfenv ~= nil and getfenv(0)[modName] or nil
    return environment or _G[modName]
end
