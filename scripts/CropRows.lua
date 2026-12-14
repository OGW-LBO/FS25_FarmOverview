-- Rows of the crop section: every crop of the map and whether it may be recommended.

CropRows = {}

local COLOR = OverviewFormat.COLOR
local getText = OverviewFormat.getText

--- Returns the crops of the map sorted by the names the player sees.
function CropRows.getSortedCrops()
    local crops = {}
    for _, name in ipairs(MapCrops.names) do
        table.insert(crops, name)
    end
    table.sort(crops, function(a, b)
        local nameA, nameB = CropRotationData.getCropName(a), CropRotationData.getCropName(b)
        if nameA ~= nameB then
            return nameA < nameB
        end
        return a < b
    end)
    return crops
end

function CropRows.getFamilyText(info)
    if info.source == MapCrops.SOURCE_UNKNOWN then
        return getText("fa_fam_unknown")
    end
    return CropRotationData.getFamilyName(info.family) or getText("fa_fam_unknown")
end

local function createRow(crop)
    local info = MapCrops.infos[crop]
    local isEnabled = MapCrops.getIsEnabled(crop)
    local familyText = CropRows.getFamilyText(info)
    if info.source == MapCrops.SOURCE_DERIVED then
        familyText = familyText .. " " .. getText("fa_fam_derived")
    end
    if info.isPerennial then
        familyText = familyText .. " " .. getText("fa_fam_perennial")
    end

    return { cropName = crop, cells = {
        { t = (isEnabled and "[x] " or "[  ] ") .. CropRotationData.getCropName(crop),
            col = isEnabled and COLOR.white or COLOR.grey },
        { t = info.yield ~= nil and string.format("%d l/ha", info.yield) or "-", col = COLOR.grey },
        { t = "" },
        { t = familyText, col = info.isCoverCrop and COLOR.green or COLOR.blue },
        { t = getText(isEnabled and "fa_crop_on" or "fa_crop_off"), col = isEnabled and COLOR.green or COLOR.grey },
        { t = "" },
    } }
end

function CropRows.getRows()
    local rows = { { head = {
        getText("fa_h_crop"), getText("fa_h_yieldha"), "", getText("fa_h_family"), getText("fa_h_use"), "",
    } } }
    if #MapCrops.names == 0 then
        table.insert(rows, { section = getText("fa_crops_none") })
    end
    for _, crop in ipairs(CropRows.getSortedCrops()) do
        table.insert(rows, createRow(crop))
    end
    return rows
end
