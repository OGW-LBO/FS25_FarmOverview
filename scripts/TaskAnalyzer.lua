-- Creates the task list of a farm from its calculated data. The names of the fields and functions
-- in this file are used by other mods.

TaskAnalyzer = {}

TaskAnalyzer.PRIO_URGENT = 1
TaskAnalyzer.PRIO_SOON = 2
TaskAnalyzer.PRIO_INFO = 3

--- Tasks of the farm of the local player.
TaskAnalyzer.tasks = {}

TaskAnalyzer.COL = {
    urgent = { 1.00, 0.30, 0.24 },
    soon = { 1.00, 0.68, 0.10 },
    info = { 0.48, 0.72, 1.00 },
    white = { 1.00, 1.00, 1.00 },
    grey = { 0.62, 0.62, 0.62 },
    green = { 0.60, 0.95, 0.35 },
    taken = { 0.30, 0.78, 1.00 },
}

TaskAnalyzer.KATEGORIEN = {
    field = { rang = 1, key = "fa_task_cat_field", fb = "Field", col = { 0.45, 0.85, 0.30 } },
    animal = { rang = 2, key = "fa_task_cat_animal", fb = "Animals", col = { 1.00, 0.60, 0.20 } },
    production = { rang = 3, key = "fa_task_cat_production", fb = "Production", col = { 0.30, 0.68, 1.00 } },
    storage = { rang = 4, key = "fa_task_cat_storage", fb = "Storage", col = { 0.70, 0.52, 1.00 } },
    vehicle = { rang = 5, key = "fa_task_cat_vehicle", fb = "Machines", col = { 0.72, 0.74, 0.78 } },
    plan = { rang = 6, key = "fa_task_cat_plan", fb = "Planning", col = { 0.20, 0.82, 0.68 } },
    market = { rang = 7, key = "fa_task_cat_market", fb = "Market", col = { 0.95, 0.78, 0.15 } },
}

--- Age of the list in milliseconds from which it is calculated again when it is requested.
TaskAnalyzer.MAX_AGE_MS = 5000

local function finishList(list, result)
    list:sort()
    result.tasks = list.tasks
    if g_server ~= nil then
        TaskState.resolveSavedItems()
        TaskState.cleanup(list.currentKeys, result.farmId)
    end
end

--- Returns the steps that create the tasks of a result. Must be called after its data is complete.
function TaskAnalyzer.createSteps(result)
    local previous = FarmCalculation.results[result.farmId]
    local list = TaskList.new(result.farmId, previous ~= nil and previous.tasks or nil)
    local placeables = StorageAnalyzer.getOwnPlaceables(result.farmId)
    local steps = {}

    for _, entry in ipairs(result.fields) do
        table.insert(steps, function() FieldTasks.add(list, entry) end)
    end
    for _, husbandry in ipairs(result.needs.husbandries) do
        table.insert(steps, function() AnimalTasks.addAdvice(list, husbandry) end)
    end
    for _, placeable in ipairs(placeables) do
        if placeable.getConditionInfos ~= nil then
            table.insert(steps, function() AnimalTasks.addLevels(list, placeable) end)
        end
    end
    table.insert(steps, function() SupplyTasks.addShortages(list, result) end)
    table.insert(steps, function() SupplyTasks.addStoppedProductions(list, result) end)
    table.insert(steps, function() SupplyTasks.addPriceTips(list, result) end)
    table.insert(steps, function() CropAreaTasks.add(list, result) end)
    table.insert(steps, function() StorageTasks.addSilos(list, placeables) end)
    table.insert(steps, function() StorageTasks.addProductionOutputs(list, result.farmId) end)
    table.insert(steps, function() StorageTasks.addHoney(list, result.farmId, placeables) end)
    table.insert(steps, function() VehicleTasks.add(list, result.farmId) end)
    table.insert(steps, function() finishList(list, result) end)
    return steps
end

--- Returns the tasks of the local player's farm. The first list is calculated at once,
--- afterwards an outdated list is renewed during the next frames.
function TaskAnalyzer.build()
    local result = FarmCalculation.getLocalResult()
    if result == nil then
        TaskAnalyzer.tasks = {}
    else
        if g_time - result.time > TaskAnalyzer.MAX_AGE_MS then
            FarmCalculation.request(result.farmId)
        end
        TaskAnalyzer.tasks = result.tasks
    end
    return TaskAnalyzer.tasks
end

--- Returns "open" or "taken" and the name of the player.
function TaskAnalyzer.statusOf(task)
    return TaskState.getEffective(task.key)
end
