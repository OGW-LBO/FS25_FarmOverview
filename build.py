"""Packs the mod."""
import os
import xml.etree.ElementTree as ET
import zipfile

name = "FS25_FarmOverview.zip"

files = [
    "modDesc.xml",
    "icon_FarmOverview.dds",
    "gui/FarmOverviewPage.xml",
    "images/menuIcon.dds",
    "scripts/ModEnvironment.lua",
    "scripts/EventGuard.lua",
    "scripts/TextChunks.lua",
    "scripts/OverviewFormat.lua",
    "scripts/CropRotationData.lua",
    "scripts/MapCrops.lua",
    "scripts/SowingCalendar.lua",
    "scripts/FieldAnalyzer.lua",
    "scripts/FruitMemory.lua",
    "scripts/FieldSampler.lua",
    "scripts/CropPlan.lua",
    "scripts/SoilSettings.lua",
    "scripts/SoilHealth.lua",
    "scripts/SoilStorage.lua",
    "scripts/FieldLedger.lua",
    "scripts/MachineHooks.lua",
    "scripts/StoredObjects.lua",
    "scripts/StorageAnalyzer.lua",
    "scripts/MarketAnalyzer.lua",
    "scripts/ProductionAnalyzer.lua",
    "scripts/AnimalBreeds.lua",
    "scripts/AnimalFeedValue.lua",
    "scripts/AnimalSalePlan.lua",
    "scripts/AnimalTexts.lua",
    "scripts/AnimalAnalyzer.lua",
    "scripts/FeedAnalyzer.lua",
    "scripts/RecommendationEngine.lua",
    "scripts/ForesightPlanner.lua",
    "scripts/TaskKeys.lua",
    "scripts/TaskState.lua",
    "scripts/TaskList.lua",
    "scripts/TaskAnalyzer.lua",
    "scripts/FieldTasks.lua",
    "scripts/AnimalTasks.lua",
    "scripts/SupplyTasks.lua",
    "scripts/CropAreaTasks.lua",
    "scripts/StorageTasks.lua",
    "scripts/VehicleTasks.lua",
    "scripts/FarmCalculation.lua",
    "scripts/FarmSync.lua",
    "scripts/SoilSettingsEvent.lua",
    "scripts/SoilSyncEvent.lua",
    "scripts/CropSelectionEvent.lua",
    "scripts/FruitMemoryEvent.lua",
    "scripts/TopCropEvent.lua",
    "scripts/PlanCropEvent.lua",
    "scripts/TaskStateEvent.lua",
    "scripts/YieldBridge.lua",
    "scripts/FinanceBridge.lua",
    "scripts/TaskRows.lua",
    "scripts/FieldRows.lua",
    "scripts/StorageRows.lua",
    "scripts/AnimalRows.lua",
    "scripts/ProductionRows.lua",
    "scripts/CropRows.lua",
    "scripts/OverviewSettings.lua",
    "scripts/OverviewConsole.lua",
    "scripts/FruchtfolgeAdvisor.lua",
    "scripts/OverviewSettingsPanel.lua",
    "scripts/FarmOverviewPage.lua",
    "scripts/OverviewMenu.lua",
]

sources = [node.get("filename") for node in ET.parse("modDesc.xml").iter("sourceFile")]
if sorted(sources) != sorted(f for f in files if f.startswith("scripts/")):
    raise SystemExit("The scripts differ from modDesc.xml: " + ", ".join(sorted(set(sources) ^ set(f for f in files if f.startswith("scripts/")))))

missing = [f for f in files if not os.path.exists(f)]
if missing:
    raise SystemExit("Missing: " + ", ".join(missing))

if os.path.exists(name):
    os.remove(name)

with zipfile.ZipFile(name, "w", zipfile.ZIP_DEFLATED) as z:
    for f in files:
        z.write(f, f)

print("ZIP:", name, round(os.path.getsize(name) / 1024, 1), "KB")
with zipfile.ZipFile(name) as z:
    for i in z.namelist():
        print("  ", i)
