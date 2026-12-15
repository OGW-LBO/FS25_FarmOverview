-- Texts, numbers and colors shared by all sections of the overview.

OverviewFormat = {}

OverviewFormat.COLOR = {
    white  = { 1.00, 1.00, 1.00 },
    grey   = { 0.62, 0.62, 0.62 },
    green  = { 0.60, 0.95, 0.35 },
    yellow = { 1.00, 0.90, 0.30 },
    red    = { 1.00, 0.35, 0.30 },
    blue   = { 0.78, 0.87, 1.00 },
}

--- Stocks below this range in months are shown as low or critical.
OverviewFormat.LOW_MONTHS = 3
OverviewFormat.CRITICAL_MONTHS = 1.5

function OverviewFormat.getText(key, fallback)
    if g_i18n:hasText(key) then
        local text = g_i18n:getText(key)
        if text ~= "" then
            return text
        end
    end
    return fallback or key
end

function OverviewFormat.formatText(key, fallback, ...)
    return string.format(OverviewFormat.getText(key, fallback), ...)
end

--- Formats an amount with dots between the thousands.
function OverviewFormat.formatLiters(liters)
    local text = string.format("%d", math.floor((tonumber(liters) or 0) + 0.5))
    local numReplaced
    repeat
        text, numReplaced = string.gsub(text, "^(-?%d+)(%d%d%d)", "%1.%2")
    until numReplaced == 0
    return text
end

function OverviewFormat.formatMoney(value)
    if type(value) ~= "number" or value ~= value then
        return ""
    end

    local sign = value < 0 and "-" or ""
    local amount = math.abs(value)
    if amount >= 1000000 then
        return string.format("%s%.1f M", sign, amount / 1000000)
    elseif amount >= 1000 then
        return string.format("%s%.1f k", sign, amount / 1000)
    end
    return string.format("%s%d", sign, math.floor(amount + 0.5))
end

--- Formats how long a stock lasts, from days up to years.
function OverviewFormat.formatRange(months)
    local getText = OverviewFormat.getText
    if type(months) ~= "number" or months ~= months or months < 0 then
        return "-"
    end

    if months < 1 then
        local days = math.max(1, math.floor(months * 30 + 0.5))
        if days == 1 then
            return "1 " .. getText("fa_unit_day", "day")
        end
        return string.format("%d %s", days, getText("fa_unit_days", "days"))
    elseif months < 1.05 then
        return "1 " .. getText("fa_unit_month", "month")
    elseif months < 12 then
        return g_i18n:formatNumber(months, 1) .. " " .. getText("fa_unit_months", "months")
    elseif months < 24 then
        return string.format("%d %s", math.floor(months + 0.5), getText("fa_unit_months", "months"))
    end

    local years = math.floor(months / 12)
    if years >= 10 then
        return getText("fa_reach_max", "> 10 years")
    end
    return string.format("%d %s", years, getText("fa_unit_years", "years"))
end

function OverviewFormat.getRangeColor(months)
    if months == nil then
        return OverviewFormat.COLOR.white
    elseif months >= OverviewFormat.LOW_MONTHS then
        return OverviewFormat.COLOR.green
    elseif months >= OverviewFormat.CRITICAL_MONTHS then
        return OverviewFormat.COLOR.yellow
    end
    return OverviewFormat.COLOR.red
end

local function getTitle(name)
    local fillType = g_fillTypeManager:getFillTypeByName(name)
    if fillType ~= nil and fillType.title ~= nil and fillType.title ~= "" then
        return fillType.title
    end
    return nil
end

--- Returns the translated name of a product, also for keys without the suffix of the windrow.
function OverviewFormat.getFillTypeTitle(name)
    local key = string.upper(tostring(name))
    return getTitle(key) or getTitle(key .. "_WINDROW") or CropRotationData.DISPLAY_NAMES[key] or tostring(name)
end

--- Some mods name their objects with the key of a text instead of the text.
function OverviewFormat.localize(text)
    if type(text) == "string" and string.sub(text, 1, 6) == "$l10n_" then
        local key = string.sub(text, 7)
        return OverviewFormat.getText(key, key)
    end
    return tostring(text)
end

--- Formats an exact amount of money with the currency of the game.
function OverviewFormat.formatCurrency(value)
    if type(value) ~= "number" or value ~= value then
        return ""
    end
    return g_i18n:formatMoney(value, 0, true, true)
end

--- Shortens a text to the given number of bytes without cutting through a character.
function OverviewFormat.truncate(text, maxLength)
    text = tostring(text or "")
    if #text <= maxLength then
        return text
    end

    local length = maxLength - 2
    while length > 0 do
        local nextByte = string.byte(text, length + 1)
        if nextByte < 0x80 or nextByte >= 0xC0 then
            break
        end
        length = length - 1
    end
    return string.sub(text, 1, length) .. ".."
end

--- Creates a row that only has a text in the first column.
function OverviewFormat.createTextRow(text, color)
    return { cells = { { t = text, col = color }, { t = "" }, { t = "" }, { t = "" }, { t = "" }, { t = "" } } }
end
