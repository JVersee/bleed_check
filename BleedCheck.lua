local ADDON_NAME = ...
local PREFIX = "BLEEDCHK"

-- Register slash commands immediately at top
SLASH_BLEEDCHECK1 = "/bc"
SLASH_BLEEDCHECK2 = "/bleedcheck"

-- Bleed spell IDs for WoW: Forever (Lacerate, Rip, Rake, Pounce)
local BLEED_SPELL_IDS = {
    -- Lacerate
    [414644]  = true, -- Lacerate
    [1235827] = true, -- Lacerate
    [1328616] = true, -- Lacerate
    [1235826] = true, -- Lacerate
    [414647]  = true, -- Lacerate

    -- Rip
    [1079] = true, -- Rip
    [9896] = true, -- Rip
    [9493] = true, -- Rip
    [9894] = true, -- Rip
    [9752] = true, -- Rip
    [9492] = true, -- Rip

    -- Rake
    [1822] = true, -- Rake
    [9904] = true, -- Rake
    [1823] = true, -- Rake
    [1824] = true, -- Rake

    -- Pounce (bleed DoT)
    [9005] = true, -- Pounce
    [9823] = true, -- Pounce
    [9827] = true, -- Pounce
}

local bleedSpellNames = {}
local function RefreshSpellNames()
    if not (C_Spell and C_Spell.GetSpellName) then return end
    for spellID in pairs(BLEED_SPELL_IDS) do
        local name = C_Spell.GetSpellName(spellID)
        if name and not (issecretvalue and issecretvalue(name)) then
            bleedSpellNames[name] = true
        end
    end
end

local function IsSafe(val)
    if val == nil then return false end
    if issecretvalue and issecretvalue(val) then return false end
    return true
end

local function GetSafeNPCID(unit)
    if not UnitExists(unit) or UnitIsPlayer(unit) then
        return nil
    end
    local guid = UnitGUID(unit)
    if not IsSafe(guid) then
        return nil
    end
    local unitType, _, _, _, _, npcID = strsplit("-", guid)
    if unitType == "Creature" or unitType == "Vehicle" then
        return tonumber(npcID)
    end
    return nil
end

-- Pure-texture banner
local banner = CreateFrame("Frame", "BleedCheckBanner", UIParent)
banner:SetSize(220, 34)
banner:SetPoint("CENTER", UIParent, "CENTER", 0, -140)
banner:SetMovable(true)
banner:SetClampedToScreen(true)
banner:RegisterForDrag("LeftButton")
banner:SetScript("OnDragStart", function(self)
    if BleedCheckDB and BleedCheckDB._settings and not BleedCheckDB._settings.locked then
        self:StartMoving()
    end
end)
banner:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
end)
banner:Hide()

local bg = banner:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0.08, 0.08, 0.08, 0.85)

local border = banner:CreateTexture(nil, "BORDER")
border:SetPoint("TOPLEFT", -2, 2)
border:SetPoint("BOTTOMRIGHT", 2, -2)
border:SetColorTexture(0.9, 0.15, 0.15, 0.9)

local innerBg = banner:CreateTexture(nil, "ARTWORK")
innerBg:SetAllPoints()
innerBg:SetColorTexture(0.08, 0.08, 0.08, 0.95)

local bannerText = banner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
bannerText:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
bannerText:SetPoint("CENTER")

local lockBtn = CreateFrame("Button", nil, banner)
lockBtn:SetSize(18, 18)
lockBtn:SetPoint("LEFT", banner, "RIGHT", 4, 0)

local lockTex = lockBtn:CreateTexture(nil, "ARTWORK")
lockTex:SetAllPoints()
lockTex:SetTexture("Interface\\Buttons\\LockButton-Unlocked-Up")

local function ApplyLockState()
    local locked = BleedCheckDB and BleedCheckDB._settings and BleedCheckDB._settings.locked
    if locked then
        banner:EnableMouse(false)
        lockBtn:Hide()
    else
        banner:EnableMouse(true)
        lockBtn:Show()
    end
end

local function UpdateBanner(npcID)
    if not BleedCheckDB or not npcID then
        banner:Hide()
        return
    end

    local status = BleedCheckDB[npcID]
    if status == "IMMUNE" then
        border:SetColorTexture(0.9, 0.15, 0.15, 1)
        bannerText:SetText("|cffff3333BLEED IMMUNE|r")
        banner:Show()
    elseif status == "BLEEDS" then
        banner:Hide()
    else
        local cType = UnitCreatureType("target")
        if IsSafe(cType) and (cType == "Mechanical" or cType == "Elemental" or cType == "Undead") then
            border:SetColorTexture(0.95, 0.75, 0.1, 1)
            bannerText:SetText("|cffffcc00BLEED UNVERIFIED|r")
            banner:Show()
        else
            banner:Hide()
        end
    end
end

lockBtn:SetScript("OnClick", function()
    BleedCheckDB._settings.locked = true
    ApplyLockState()
    UpdateBanner(GetSafeNPCID("target"))
    print("|cff66ccff[BleedCheck]|r Banner locked. Type |cffffcc00/bc unlock|r to move it again.")
end)

local function BroadcastEntry(npcID, status)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local payload = tostring(npcID) .. ":" .. status
    if IsInRaid() then
        C_ChatInfo.SendAddonMessage(PREFIX, payload, IsInRaid(LE_PARTY_CATEGORY_INSTANCE) and "INSTANCE_CHAT" or "RAID")
    elseif IsInGroup() then
        C_ChatInfo.SendAddonMessage(PREFIX, payload, IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and "INSTANCE_CHAT" or "PARTY")
    end
    if IsInGuild() then
        C_ChatInfo.SendAddonMessage(PREFIX, payload, "GUILD")
    end
end

local function RecordNPC(npcID, status, fromSync)
    if type(npcID) ~= "number" or (status ~= "IMMUNE" and status ~= "BLEEDS") then return end
    if BleedCheckDB[npcID] == status then return end

    BleedCheckDB[npcID] = status

    if not fromSync then
        local name = UnitName("target")
        local label = IsSafe(name) and name or ("NPC #" .. npcID)
        if status == "IMMUNE" then
            print("|cffff4444[BleedCheck]|r Learned: " .. label .. " (" .. npcID .. ") is |cffff3333BLEED IMMUNE|r.")
        else
            print("|cff44ff44[BleedCheck]|r Learned: " .. label .. " (" .. npcID .. ") |cff33ff33CAN BLEED|r.")
        end
        BroadcastEntry(npcID, status)
    end

    if GetSafeNPCID("target") == npcID then
        UpdateBanner(npcID)
    end
end

local lastBleedCastTime = 0
local lastBleedTargetNPC = nil

local function CheckTargetForPlayerBleed()
    local npcID = GetSafeNPCID("target")
    if not npcID or BleedCheckDB[npcID] == "BLEEDS" then return end

    if C_UnitAuras and C_UnitAuras.GetDebuffDataByIndex then
        for i = 1, 40 do
            local aura = C_UnitAuras.GetDebuffDataByIndex("target", i, "PLAYER")
            if not aura then break end
            if IsSafe(aura.spellId) and BLEED_SPELL_IDS[aura.spellId] then
                RecordNPC(npcID, "BLEEDS", false)
                return
            end
            if IsSafe(aura.name) and bleedSpellNames[aura.name] then
                RecordNPC(npcID, "BLEEDS", false)
                return
            end
        end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
frame:RegisterEvent("UI_ERROR_MESSAGE")
frame:RegisterEvent("UNIT_COMBAT")
frame:RegisterEvent("UNIT_AURA")
frame:RegisterEvent("CHAT_MSG_ADDON")

frame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        BleedCheckDB = BleedCheckDB or {}
        BleedCheckDB._settings = BleedCheckDB._settings or { locked = false }
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
        end
        RefreshSpellNames()
        ApplyLockState()

    elseif event == "PLAYER_LOGIN" then
        RefreshSpellNames()
        ApplyLockState()
        print("|cff66ccff[BleedCheck]|r Loaded! Type |cffffcc00/bc|r for commands.")

    elseif event == "PLAYER_TARGET_CHANGED" then
        local npcID = GetSafeNPCID("target")
        UpdateBanner(npcID)
        if npcID then
            CheckTargetForPlayerBleed()
        end

    elseif event == "UNIT_SPELLCAST_SUCCEEDED" and arg1 == "player" then
        local spellID = arg3
        if IsSafe(spellID) and BLEED_SPELL_IDS[spellID] then
            lastBleedCastTime = GetTime()
            lastBleedTargetNPC = GetSafeNPCID("target")
        end

    elseif event == "UI_ERROR_MESSAGE" then
        local msg = arg2
        if IsSafe(msg) and msg == SPELL_FAILED_IMMUNE then
            if (GetTime() - lastBleedCastTime) <= 0.6 and lastBleedTargetNPC then
                RecordNPC(lastBleedTargetNPC, "IMMUNE", false)
                lastBleedTargetNPC = nil
            end
        end

    elseif event == "UNIT_COMBAT" and arg1 == "target" then
        local action = arg2
        if IsSafe(action) and action == "IMMUNE" then
            if (GetTime() - lastBleedCastTime) <= 0.6 and lastBleedTargetNPC then
                RecordNPC(lastBleedTargetNPC, "IMMUNE", false)
                lastBleedTargetNPC = nil
            end
        end

    elseif event == "UNIT_AURA" and arg1 == "target" then
        CheckTargetForPlayerBleed()

    elseif event == "CHAT_MSG_ADDON" and arg1 == PREFIX then
        local payload = arg2
        if not IsSafe(payload) then return end
        local rawID, status = strsplit(":", payload)
        local npcID = tonumber(rawID)
        if npcID and (status == "IMMUNE" or status == "BLEEDS") then
            RecordNPC(npcID, status, true)
        end
    end
end)

SlashCmdList["BLEEDCHECK"] = function(msg)
    BleedCheckDB = BleedCheckDB or {}
    BleedCheckDB._settings = BleedCheckDB._settings or { locked = false }

    msg = strtrim(strlower(msg or ""))
    local npcID = GetSafeNPCID("target")

    if msg == "lock" then
        BleedCheckDB._settings.locked = true
        ApplyLockState()
        UpdateBanner(npcID)
        print("|cff66ccff[BleedCheck]|r Banner locked.")
    elseif msg == "unlock" then
        BleedCheckDB._settings.locked = false
        ApplyLockState()
        border:SetColorTexture(0.4, 0.8, 1, 1)
        bannerText:SetText("|cff66ccffBLEEDCHECK (DRAG ME)|r")
        banner:Show()
        print("|cff66ccff[BleedCheck]|r Banner unlocked. Drag to move, then click the lock icon.")
    elseif msg == "immune" then
        if npcID then
            RecordNPC(npcID, "IMMUNE", false)
        else
            print("|cffffcc00[BleedCheck]|r Target a valid non-secret NPC first.")
        end
    elseif msg == "bleed" or msg == "bleeds" then
        if npcID then
            RecordNPC(npcID, "BLEEDS", false)
        else
            print("|cffffcc00[BleedCheck]|r Target a valid non-secret NPC first.")
        end
    elseif msg == "clear" then
        if npcID and BleedCheckDB[npcID] then
            BleedCheckDB[npcID] = nil
            UpdateBanner(npcID)
            print("|cffffcc00[BleedCheck]|r Cleared saved status for NPC #" .. npcID .. ".")
        end
    elseif msg == "count" then
        local total, immune = 0, 0
        for k, v in pairs(BleedCheckDB) do
            if type(k) == "number" then
                total = total + 1
                if v == "IMMUNE" then immune = immune + 1 end
            end
        end
        print(string.format("|cff66ccff[BleedCheck]|r Database has %d NPCs (%d immune, %d bleedable).", total, immune, total - immune))
    else
        print("|cff66ccff[BleedCheck]|r Commands: |cffffcc00/bc unlock|r, |cffffcc00/bc lock|r, |cffffcc00/bc immune|r, |cffffcc00/bc bleed|r, |cffffcc00/bc clear|r, |cffffcc00/bc count|r.")
    end
end