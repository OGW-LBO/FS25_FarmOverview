-- Texts for animals and the reasons of the sale plan.

AnimalTexts = {}

local SELL_TEXTS = {
    [AnimalSalePlan.SELL_SPACE] = { "fa_g_platz", "no space" },
    [AnimalSalePlan.SELL_MALE] = { "fa_g_maennchen", "surplus male animal", hasAnimalTexts = true },
    [AnimalSalePlan.SELL_OUTPUT] = { "fa_g_leistung", "output dropping" },
    [AnimalSalePlan.SELL_PAST_BEST_PRICE] = { "fa_g_drueber", "past best price" },
    [AnimalSalePlan.SELL_BEST_PRICE] = { "fa_g_fenster", "best price now" },
    [AnimalSalePlan.SELL_FEED] = { "fa_g_futter", "feed costs more than growth" },
}

local KEEP_TEXTS = {
    [AnimalSalePlan.KEEP_OUTPUT] = { "fa_b_leistung", "producing" },
    [AnimalSalePlan.KEEP_OFFSPRING] = { "fa_b_nachwuchs", "coming into production" },
    [AnimalSalePlan.KEEP_BREEDING] = { "fa_b_zucht", "breeding" },
    [AnimalSalePlan.KEEP_SPARE_BREEDER] = { "fa_b_ersatz", "spare breeder" },
    [AnimalSalePlan.KEEP_YOUNG_BREEDER] = { "fa_b_zuchtJung", "future breeder" },
    [AnimalSalePlan.KEEP_PREGNANT] = { "fa_b_tragend", "pregnant" },
    [AnimalSalePlan.KEEP_GROWING] = { "fa_b_jung", "growing" },
    [AnimalSalePlan.KEEP_UNTIL_REPLACED] = { "fa_b_ersatzFehlt", "kept until replaced" },
    [AnimalSalePlan.KEEP_HORSE] = { "fa_b_pferd", "horses" },
}

local PURCHASE_TEXTS = {
    [AnimalSalePlan.BUY_MALE] = { "fa_buy_maennchen", "no breeding male", hasAnimalTexts = true },
    [AnimalSalePlan.BUY_REPLACEMENT] = { "fa_buy_ersatz", "replacement for low output" },
    [AnimalSalePlan.BUY_FREE_PLACES] = { "fa_buy_frei", "free places, no offspring" },
}

--- Some texts exist for each animal type, for example for bulls and rams.
local function getReasonText(entry, animalType)
    local text = OverviewFormat.getText(entry[1], entry[2])
    if entry.hasAnimalTexts then
        return OverviewFormat.getText(entry[1] .. "_" .. animalType, text)
    end
    return text
end

function AnimalTexts.getSellReason(reason, animalType)
    return getReasonText(SELL_TEXTS[reason], animalType)
end

function AnimalTexts.getKeepReason(reason)
    return getReasonText(KEEP_TEXTS[reason])
end

function AnimalTexts.getPurchaseReason(reason, animalType)
    return getReasonText(PURCHASE_TEXTS[reason], animalType)
end

function AnimalTexts.getAnimalName(animalType)
    return OverviewFormat.getText("fa_animal_" .. animalType, animalType)
end
