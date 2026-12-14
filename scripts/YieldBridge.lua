-- Shows the yield factors of the mod FS25_ErtragsFaktor below the fields if it is active.

YieldBridge = {}

YieldBridge.MOD_NAME = "FS25_ErtragsFaktor"

--- Value of the setting "modus" if the yields are based on the ones of the base game.
YieldBridge.MODE_BASE_GAME = 1

local GROUP_TITLES = {
    getreide = "fa_yf_getreide",
    mais = "fa_yf_mais",
    oel = "fa_yf_oel",
    hack = "fa_yf_hack",
    huelsen = "fa_yf_huelsen",
    gras = "fa_yf_gras",
    zwischen = "fa_yf_zwischen",
    obst = "fa_yf_obst",
    sonder = "fa_yf_sonder",
}

local OTHER_FACTORS = {
    { "fStroh", "fa_yf_stroh", "Straw" },
    { "fSaatgut", "fa_yf_saat", "Seed usage" },
}

local COLOR = OverviewFormat.COLOR
local getText = OverviewFormat.getText

--- Returns the main table of the other mod, or nil.
local function getYieldMod()
    local environment = ModEnvironment.get(YieldBridge.MOD_NAME)
    local mod = environment ~= nil and environment.ErtragsFaktor or nil
    if mod ~= nil and mod.CFG ~= nil and mod.KAT_ORDER ~= nil and mod.KAT_CFG ~= nil then
        return mod
    end
    return nil
end

local function addRow(rows, title, value, color)
    table.insert(rows, { cells = { { t = title, col = COLOR.grey }, { t = value, col = color } } })
end

--- Only factors that change something are listed.
local function addFactor(rows, title, value)
    local factor = tonumber(value)
    if factor ~= nil and math.abs(factor - 1) > 0.001 then
        addRow(rows, title, string.format("x%.2f", factor), COLOR.yellow)
    end
end

function YieldBridge.getRows()
    local mod = getYieldMod()
    if mod == nil then
        return {}
    end

    local rows = { { section = getText("fa_yf_sec", "Yield factors") } }
    local settings = mod.CFG
    if settings.aktiv == false then
        addRow(rows, getText("fa_yf_status", "Status"), getText("fa_yf_aus", "off - map values"), COLOR.grey)
        return rows
    end

    local isBaseGame = tonumber(settings.modus) == YieldBridge.MODE_BASE_GAME
    addRow(rows, getText("fa_yf_basis", "Basis"), isBaseGame and getText("fa_yf_basisRef", "base game reference")
        or getText("fa_yf_basisKarte", "map values"), COLOR.white)

    local numRows = #rows
    for _, group in ipairs(mod.KAT_ORDER) do
        addFactor(rows, getText(GROUP_TITLES[group] or group, group), settings[mod.KAT_CFG[group] or ""])
    end
    for _, factor in ipairs(OTHER_FACTORS) do
        addFactor(rows, getText(factor[2], factor[3]), settings[factor[1]])
    end
    if #rows == numRows and not isBaseGame then
        table.insert(rows, { cells = { { t = getText("fa_yf_neutral", "all factors 1.00"), col = COLOR.grey } } })
    end
    return rows
end
