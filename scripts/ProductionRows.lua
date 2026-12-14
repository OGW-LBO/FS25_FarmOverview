-- Rows of the production section: the recipes of every production with their inputs and outputs.

ProductionRows = {}

local COLOR = OverviewFormat.COLOR
local getText = OverviewFormat.getText

local function createLevelRow(label, item, nameColor, levelColor, note)
    return { cells = {
        { t = "    " .. label, col = COLOR.grey },
        { t = "" }, { t = "" },
        { t = OverviewFormat.getFillTypeTitle(item.name), col = nameColor },
        { t = OverviewFormat.formatLiters(item.level) .. " L", col = levelColor },
        { t = note, col = COLOR.red },
    } }
end

local function addRecipe(rows, recipe)
    table.insert(rows, { cells = {
        { t = recipe.name or getText("fa_recipe"), col = COLOR.white },
        { t = getText(recipe.isActive and "fa_active" or "fa_off"), col = recipe.isActive and COLOR.green or COLOR.grey },
        { t = "" }, { t = "" }, { t = "" }, { t = "" },
    } })

    for _, input in ipairs(recipe.inputs) do
        if recipe.isActive and input.level <= 0 then
            table.insert(rows, createLevelRow(getText("fa_input"), input, COLOR.red, COLOR.red, getText("fa_empty")))
        else
            table.insert(rows, createLevelRow(getText("fa_input"), input, COLOR.blue, COLOR.white, ""))
        end
    end
    for _, output in ipairs(recipe.outputs) do
        table.insert(rows, createLevelRow(getText("fa_output"), output, COLOR.green, COLOR.white, ""))
    end
end

function ProductionRows.getRows(result)
    local rows = {}
    for _, production in ipairs(result.productions) do
        table.insert(rows, { section = production.name or getText("fa_production") })
        for _, recipe in ipairs(production.recipes) do
            addRecipe(rows, recipe)
        end
    end
    return rows
end
