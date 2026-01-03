-- Seconds to Full HP Addon
-- Calculates time to full health based on Spirit and item regeneration

local addonName, addon = ...

-- Create main frame
local STF = CreateFrame("Frame", "SecondsToFullFrame", UIParent, "BackdropTemplate")
STF:SetSize(200, 60)
STF:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
STF:SetMovable(true)
STF:EnableMouse(true)
STF:RegisterForDrag("LeftButton")
STF:SetScript("OnDragStart", STF.StartMoving)
STF:SetScript("OnDragStop", STF.StopMovingOrSizing)
STF:SetClampedToScreen(true)

-- Backdrop
STF:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 }
})
STF:SetBackdropColor(0, 0, 0, 0.8)

-- Title text
local titleText = STF:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
titleText:SetPoint("TOP", STF, "TOP", 0, -8)
titleText:SetText("Seconds to Full HP")
titleText:SetTextColor(1, 0.82, 0)

-- Main display text
local displayText = STF:CreateFontString(nil, "OVERLAY", "GameFontNormal")
displayText:SetPoint("CENTER", STF, "CENTER", 0, -5)
displayText:SetText("Loading...")

-- Details text (smaller)
local detailsText = STF:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
detailsText:SetPoint("BOTTOM", STF, "BOTTOM", 0, 8)
detailsText:SetText("")
detailsText:SetTextColor(0.7, 0.7, 0.7)

-- Spirit-based health regen formulas per class (Classic/TBC values)
-- Base HP5 from Spirit = (Spirit / X) where X varies by class
-- These are approximate values for Classic Era / TBC
local spiritRegenMultipliers = {
    ["WARRIOR"] = 0.80,
    ["PALADIN"] = 0.25,
    ["HUNTER"] = 0.25,
    ["ROGUE"] = 0.50,
    ["PRIEST"] = 0.15,
    ["SHAMAN"] = 0.20,
    ["MAGE"] = 0.10,
    ["WARLOCK"] = 0.11,
    ["DRUID"] = 0.20,
    ["DEATHKNIGHT"] = 0.50, -- Just in case
}

-- Get player's Spirit stat
local function GetPlayerSpirit()
    local _, spirit = UnitStat("player", 5) -- 5 = Spirit
    return spirit or 0
end

-- Get HP5 from Spirit based on class
local function GetSpiritHP5()
    local _, class = UnitClass("player")
    local spirit = GetPlayerSpirit()
    local multiplier = spiritRegenMultipliers[class] or 0.25
    
    -- Classic formula: Spirit contributes to HP5 when not in combat
    -- Base regen = Spirit * multiplier (varies by class)
    local hp5FromSpirit = spirit * multiplier
    
    return hp5FromSpirit
end

-- Scan equipment for +Health Regen stats
local function GetItemHP5()
    local totalHP5 = 0
    
    -- Scan all equipped slots (1-19)
    for slot = 1, 19 do
        local itemLink = GetInventoryItemLink("player", slot)
        if itemLink then
            -- Use the tooltip scanning method
            local tooltipData = C_TooltipInfo and C_TooltipInfo.GetInventoryItem("player", slot)
            if tooltipData and tooltipData.lines then
                for _, line in ipairs(tooltipData.lines) do
                    if line.leftText then
                        local text = line.leftText
                        -- Match patterns like "Restores 4 health per 5 sec"
                        local hp5 = string.match(text, "Restores (%d+) health per 5 sec")
                        if hp5 then
                            totalHP5 = totalHP5 + tonumber(hp5)
                        end
                        -- Also check for "health every 5 sec" variant
                        hp5 = string.match(text, "%+(%d+) health every 5 sec")
                        if hp5 then
                            totalHP5 = totalHP5 + tonumber(hp5)
                        end
                        -- Check for "HP5" notation
                        hp5 = string.match(text, "%+(%d+) HP5")
                        if hp5 then
                            totalHP5 = totalHP5 + tonumber(hp5)
                        end
                    end
                end
            end
        end
    end
    
    return totalHP5
end

-- Alternative method using tooltip scanning (for older API)
local scanTooltip = CreateFrame("GameTooltip", "STFScanTooltip", nil, "GameTooltipTemplate")
scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")

local function GetItemHP5Legacy()
    local totalHP5 = 0
    
    for slot = 1, 19 do
        local itemLink = GetInventoryItemLink("player", slot)
        if itemLink then
            scanTooltip:ClearLines()
            scanTooltip:SetInventoryItem("player", slot)
            
            for i = 1, scanTooltip:NumLines() do
                local textLeft = _G["STFScanTooltipTextLeft" .. i]
                if textLeft then
                    local text = textLeft:GetText()
                    if text then
                        -- Match patterns like "Restores 4 health per 5 sec"
                        local hp5 = string.match(text, "Restores (%d+) health per 5 sec")
                        if hp5 then
                            totalHP5 = totalHP5 + tonumber(hp5)
                        end
                        -- Also check for "health every 5 sec" variant
                        hp5 = string.match(text, "%+(%d+) health every 5 sec")
                        if hp5 then
                            totalHP5 = totalHP5 + tonumber(hp5)
                        end
                        -- Equip bonus pattern
                        hp5 = string.match(text, "Equip: Restores (%d+) health per 5 sec")
                        if hp5 then
                            totalHP5 = totalHP5 + tonumber(hp5)
                        end
                    end
                end
            end
        end
    end
    
    return totalHP5
end

-- Get total HP5 from all sources
local function GetTotalHP5()
    local spiritHP5 = GetSpiritHP5()
    local itemHP5 = 0
    
    -- Try new API first, fall back to legacy
    if C_TooltipInfo then
        itemHP5 = GetItemHP5()
    else
        itemHP5 = GetItemHP5Legacy()
    end
    
    -- Base regen (everyone gets some base regen out of combat)
    -- In Classic, base regen is roughly level-based
    local level = UnitLevel("player")
    local baseHP5 = level * 0.5
    
    return spiritHP5 + itemHP5 + baseHP5, spiritHP5, itemHP5, baseHP5
end

-- Calculate seconds to full HP
local function CalculateSecondsToFull()
    local currentHP = UnitHealth("player")
    local maxHP = UnitHealthMax("player")
    local missingHP = maxHP - currentHP
    
    if missingHP <= 0 then
        return 0, 0, 0, 0, 0
    end
    
    local totalHP5, spiritHP5, itemHP5, baseHP5 = GetTotalHP5()
    
    if totalHP5 <= 0 then
        return -1, 0, spiritHP5, itemHP5, baseHP5 -- Infinite time
    end
    
    -- HP5 = health per 5 seconds, so HP per second = HP5 / 5
    local hpPerSecond = totalHP5 / 5
    local secondsToFull = missingHP / hpPerSecond
    
    return secondsToFull, totalHP5, spiritHP5, itemHP5, baseHP5
end

-- Format time nicely
local function FormatTime(seconds)
    if seconds < 0 then
        return "∞"
    elseif seconds == 0 then
        return "Full!"
    elseif seconds < 60 then
        return string.format("%.0f sec", seconds)
    elseif seconds < 3600 then
        local mins = math.floor(seconds / 60)
        local secs = seconds % 60
        return string.format("%dm %ds", mins, secs)
    else
        local hours = math.floor(seconds / 3600)
        local mins = math.floor((seconds % 3600) / 60)
        return string.format("%dh %dm", hours, mins)
    end
end

-- Update display
local function UpdateDisplay()
    local inCombat = UnitAffectingCombat("player")
    
    if inCombat then
        displayText:SetText("|cffff4444In Combat|r")
        detailsText:SetText("Regen paused")
        return
    end
    
    local currentHP = UnitHealth("player")
    local maxHP = UnitHealthMax("player")
    
    if currentHP >= maxHP then
        displayText:SetText("|cff44ff44Full Health!|r")
        detailsText:SetText(string.format("%d/%d HP", currentHP, maxHP))
        return
    end
    
    local seconds, totalHP5, spiritHP5, itemHP5, baseHP5 = CalculateSecondsToFull()
    local timeStr = FormatTime(seconds)
    
    -- Color based on time
    local color = "|cffffffff"
    if seconds > 300 then
        color = "|cffff4444" -- Red for > 5 min
    elseif seconds > 120 then
        color = "|cffffaa00" -- Orange for > 2 min
    elseif seconds > 60 then
        color = "|cffffff00" -- Yellow for > 1 min
    else
        color = "|cff44ff44" -- Green for < 1 min
    end
    
    displayText:SetText(color .. timeStr .. "|r")
    detailsText:SetText(string.format("HP5: %.1f (Spi:%.1f + Item:%.0f)", totalHP5, spiritHP5, itemHP5))
end

-- Update timer
local updateInterval = 0.5
local timeSinceLastUpdate = 0

STF:SetScript("OnUpdate", function(self, elapsed)
    timeSinceLastUpdate = timeSinceLastUpdate + elapsed
    if timeSinceLastUpdate >= updateInterval then
        UpdateDisplay()
        timeSinceLastUpdate = 0
    end
end)

-- Event handling
STF:RegisterEvent("PLAYER_LOGIN")
STF:RegisterEvent("PLAYER_ENTERING_WORLD")
STF:RegisterEvent("UNIT_HEALTH")
STF:RegisterEvent("UNIT_MAXHEALTH")
STF:RegisterEvent("PLAYER_REGEN_ENABLED")
STF:RegisterEvent("PLAYER_REGEN_DISABLED")
STF:RegisterEvent("UNIT_STATS")
STF:RegisterEvent("UNIT_AURA")
STF:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")

STF:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        -- Load saved position
        if SecondsToFullDB and SecondsToFullDB.position then
            STF:ClearAllPoints()
            STF:SetPoint(SecondsToFullDB.position.point, UIParent, SecondsToFullDB.position.relativePoint, 
                        SecondsToFullDB.position.x, SecondsToFullDB.position.y)
        end
        UpdateDisplay()
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        local unit = ...
        if unit == "player" then
            UpdateDisplay()
        end
    else
        UpdateDisplay()
    end
end)

-- Save position on drag stop
STF:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint()
    SecondsToFullDB = SecondsToFullDB or {}
    SecondsToFullDB.position = {
        point = point,
        relativePoint = relativePoint,
        x = x,
        y = y
    }
end)

-- Slash commands
SLASH_SECONDSTOFULL1 = "/stf"
SLASH_SECONDSTOFULL2 = "/secondstofull"
SlashCmdList["SECONDSTOFULL"] = function(msg)
    msg = string.lower(msg or "")
    
    if msg == "hide" then
        STF:Hide()
        print("|cff00ff00Seconds to Full:|r Hidden. Use /stf show to display.")
    elseif msg == "show" then
        STF:Show()
        print("|cff00ff00Seconds to Full:|r Shown.")
    elseif msg == "reset" then
        STF:ClearAllPoints()
        STF:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
        SecondsToFullDB = {}
        print("|cff00ff00Seconds to Full:|r Position reset.")
    elseif msg == "stats" then
        local seconds, totalHP5, spiritHP5, itemHP5, baseHP5 = CalculateSecondsToFull()
        local currentHP = UnitHealth("player")
        local maxHP = UnitHealthMax("player")
        local spirit = GetPlayerSpirit()
        
        print("|cff00ff00=== Seconds to Full Stats ===|r")
        print(string.format("  Current HP: %d / %d (%.1f%%)", currentHP, maxHP, (currentHP/maxHP)*100))
        print(string.format("  Spirit: %d", spirit))
        print(string.format("  HP5 from Spirit: %.1f", spiritHP5))
        print(string.format("  HP5 from Items: %.0f", itemHP5))
        print(string.format("  Base HP5: %.1f", baseHP5))
        print(string.format("  |cff00ffffTotal HP5: %.1f|r", totalHP5))
        print(string.format("  Time to full: %s", FormatTime(seconds)))
    else
        print("|cff00ff00Seconds to Full Commands:|r")
        print("  /stf show - Show the display")
        print("  /stf hide - Hide the display")
        print("  /stf reset - Reset position")
        print("  /stf stats - Show detailed regen stats")
    end
end

-- Initial message
print("|cff00ff00Seconds to Full HP|r loaded! Type /stf for commands.")
