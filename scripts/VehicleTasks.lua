-- Tasks for vehicles that need a repair, fuel or DEF.

VehicleTasks = {}

VehicleTasks.DAMAGE_SOON = 0.6
VehicleTasks.DAMAGE_URGENT = 0.8
VehicleTasks.FUEL_SOON = 0.2
VehicleTasks.FUEL_URGENT = 0.08

VehicleTasks.FUEL_NAMES = { "DIESEL", "ELECTRICCHARGE", "METHANE" }

local formatText = OverviewFormat.formatText

local function addRepair(list, vehicle, objectKey, name)
    local damage = vehicle.spec_wearable ~= nil and vehicle:getDamageAmount() or 0
    if damage >= VehicleTasks.DAMAGE_SOON then
        local isUrgent = damage >= VehicleTasks.DAMAGE_URGENT
        list:add("repair", objectKey, isUrgent and TaskAnalyzer.PRIO_URGENT or TaskAnalyzer.PRIO_SOON, "vehicle",
            formatText("fa_t_repair", "Repair: %s", name), string.format("%.0f%%", damage * 100),
            OverviewFormat.getText("fa_d_damage", "damage"))
    end
end

--- Returns how full the tank for a fill type is, or nil if the vehicle does not need it.
local function getTankLevel(vehicle, fillTypeName)
    local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(fillTypeName)
    local fillUnitIndex = fillTypeIndex ~= nil and vehicle:getConsumerFillUnitIndex(fillTypeIndex) or nil
    return fillUnitIndex ~= nil and vehicle:getFillUnitFillLevelPercentage(fillUnitIndex) or nil
end

local function addFuel(list, vehicle, objectKey, name)
    for _, fuelName in ipairs(VehicleTasks.FUEL_NAMES) do
        local level = getTankLevel(vehicle, fuelName)
        if level ~= nil then
            if level < VehicleTasks.FUEL_SOON then
                local isUrgent = level < VehicleTasks.FUEL_URGENT
                list:add("fuel", objectKey, isUrgent and TaskAnalyzer.PRIO_URGENT or TaskAnalyzer.PRIO_SOON,
                    "vehicle", formatText("fa_t_refuel", "Refuel: %s", name), string.format("%.0f%%", level * 100))
            end
            break
        end
    end

    local defLevel = getTankLevel(vehicle, "DEF")
    if defLevel ~= nil and defLevel < VehicleTasks.FUEL_URGENT then
        list:add("def", objectKey, TaskAnalyzer.PRIO_SOON, "vehicle",
            formatText("fa_t_def", "Refill DEF: %s", name), string.format("%.0f%%", defLevel * 100))
    end
end

function VehicleTasks.add(list, farmId)
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if vehicle.isPallet ~= true and vehicle:getOwnerFarmId() == farmId then
            local objectKey = TaskKeys.getObjectKey(vehicle)
            local name = OverviewFormat.truncate(vehicle:getName(), 26)
            addRepair(list, vehicle, objectKey, name)
            if vehicle.spec_motorized ~= nil then
                addFuel(list, vehicle, objectKey, name)
            end
        end
    end
end
