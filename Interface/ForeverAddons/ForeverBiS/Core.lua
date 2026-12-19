-- Forever BiS – zobrazuje Phase 1 BiS info v tooltipe a okno s BiS listami (/bis)
local ADDON, ns = ...
local DATA = ns.DATA
ns.VERSION = "1.2.1"
local TOKENS = ns.TOKENS or {}

local CLASS_ORDER = { "Warrior", "Hunter", "Mage", "Rogue", "Shaman", "Paladin", "Warlock", "Druid", "Priest" }
local CLASS_RANK = {}
for i, c in ipairs(CLASS_ORDER) do CLASS_RANK[c] = i end

-- farby class (rovnaké ako v hre)
local CLASS_HEX = {
    Warrior = "C69B6D", Hunter = "AAD372", Mage = "3FC7EB", Rogue = "FFF468", Shaman = "0070DD",
    Paladin = "F48CBA", Warlock = "8788EE", Druid = "FF7C0A", Priest = "FFFFFF",
}

local playerClass -- napr. "Warrior"

---------------------------------------------------------------------------
-- Index: itemID -> zoznam specov
---------------------------------------------------------------------------
local INDEX = {}
for si, spec in ipairs(DATA) do
    for _, it in ipairs(spec.items) do
        INDEX[it.id] = INDEX[it.id] or {}
        local list = INDEX[it.id]
        if list[#list] ~= si then table.insert(list, si) end
    end
end

-- T1 token -> specy, ktoré majú kus z neho v BiS
local TOKEN_INDEX = {}
for si, spec in ipairs(DATA) do
    for _, it in ipairs(spec.items) do
        if it.tok then
            TOKEN_INDEX[it.tok] = TOKEN_INDEX[it.tok] or {}
            table.insert(TOKEN_INDEX[it.tok], { si = si, piece = it.name })
        end
    end
end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------
local function IsSecret(v)
    return issecretvalue and issecretvalue(v)
end

local function ClassSort(a, b)
    if a == playerClass then return true end
    if b == playerClass then return false end
    return CLASS_RANK[a] < CLASS_RANK[b]
end

local function ColorClass(c)
    return "|cff" .. (CLASS_HEX[c] or "FFFFFF") .. c .. "|r"
end

local function AddTokenLines(tooltip, tok, itemID)
    local entries = TOKEN_INDEX[itemID] or {}
    local cls = {}
    for _, c in ipairs(tok.classes) do table.insert(cls, c) end
    table.sort(cls, ClassSort)
    local colored = {}
    for _, c in ipairs(cls) do table.insert(colored, ColorClass(c)) end

    tooltip:AddLine(" ")
    tooltip:AddLine("|cffffd100T1 token – " .. tok.group .. "|r")
    tooltip:AddLine("|cff999999Pre:|r " .. table.concat(colored, ", "), 1, 1, 1, true)
    tooltip:AddLine("|cff999999Zdroj: " .. tok.src .. "|r", 1, 1, 1, true)
    tooltip:AddLine(string.format("|cffffd100Phase 1 BiS|r |cff999999(%d %s)|r", #entries, #entries == 1 and "spec" or "specov"))

    for _, c in ipairs(cls) do
        -- zoskup specy danej class podľa T1 kusu (napr. Fury/Arms vs Protection)
        local byPiece, pieceOrder = {}, {}
        for _, e in ipairs(entries) do
            local s = DATA[e.si]
            if s.class == c then
                if not byPiece[e.piece] then
                    byPiece[e.piece] = {}
                    table.insert(pieceOrder, e.piece)
                end
                table.insert(byPiece[e.piece], s.spec)
            end
        end
        if #pieceOrder == 0 then
            tooltip:AddLine(ColorClass(c) .. "|cff999999: nikto nemá v BiS|r", 1, 1, 1, true)
        else
            for _, piece in ipairs(pieceOrder) do
                tooltip:AddLine(ColorClass(c) .. ": " .. table.concat(byPiece[piece], ", ")
                    .. " |cff999999→ " .. piece .. "|r", 1, 1, 1, true)
            end
        end
    end
end

local function AddBiSLines(tooltip, itemID)
    if not itemID or IsSecret(itemID) then return end
    if ForeverBiSDB and ForeverBiSDB.tooltip == false then return end
    local tok = TOKENS[itemID]
    if tok then return AddTokenLines(tooltip, tok, itemID) end
    local list = INDEX[itemID]
    if not list then return end

    local byClass, order = {}, {}
    for _, si in ipairs(list) do
        local s = DATA[si]
        if not byClass[s.class] then
            byClass[s.class] = {}
            table.insert(order, s.class)
        end
        table.insert(byClass[s.class], s.spec)
    end
    table.sort(order, ClassSort)

    tooltip:AddLine(" ")
    tooltip:AddLine(string.format("|cffffd100Phase 1 BiS|r |cff999999(%d %s)|r", #list, #list == 1 and "spec" or "specov"))
    for _, c in ipairs(order) do
        tooltip:AddLine("|cff" .. CLASS_HEX[c] .. c .. ":|r " .. table.concat(byClass[c], ", "), 1, 1, 1, true)
    end
    -- T1 kus: odkiaľ je token
    for _, si in ipairs(list) do
        for _, it in ipairs(DATA[si].items) do
            if it.id == itemID and it.tok and TOKENS[it.tok] then
                tooltip:AddLine("|cff999999Z tokenu: " .. TOKENS[it.tok].name .. "|r", 1, 1, 1, true)
                return
            end
        end
    end
end

-- Každý tooltip dostane naše riadky najviac raz (viac háčikov = istota, že sa chytí
-- aj tooltip z iných addonov, napr. AtlasLoot), po vyčistení tooltipu sa značka zmaže.
local function Handle(tooltip, id, needShow)
    if not tooltip or not id or IsSecret(id) then return end
    id = tonumber(id)
    if not id or tooltip.__fbisID == id then return end
    if not (INDEX[id] or TOKENS[id]) then return end
    tooltip.__fbisID = id
    local ok, err = pcall(AddBiSLines, tooltip, id)
    if not ok and ForeverBiSDB and ForeverBiSDB.debug then print("|cffff4040ForeverBiS chyba:|r", err) end
    if needShow and tooltip:IsShown() then tooltip:Show() end
end
ns.Handle = Handle

local function IDFromLink(link)
    if type(link) ~= "string" or IsSecret(link) then return end
    return tonumber(link:match("item:(%d+)"))
end

local hooked = {}
local function HookTooltip(tt)
    if not tt or hooked[tt] then return end
    hooked[tt] = true
    pcall(tt.HookScript, tt, "OnTooltipCleared", function(self) self.__fbisID = nil end)
    pcall(tt.HookScript, tt, "OnHide", function(self) self.__fbisID = nil end)
    if tt.SetItemByID then
        hooksecurefunc(tt, "SetItemByID", function(self, id) Handle(self, id, true) end)
    end
    if tt.SetHyperlink then
        hooksecurefunc(tt, "SetHyperlink", function(self, link) Handle(self, IDFromLink(link), true) end)
    end
    -- starý systém (ak ho klient ešte má)
    pcall(tt.HookScript, tt, "OnTooltipSetItem", function(self)
        local link = select(2, self:GetItem())
        Handle(self, IDFromLink(link), false)
    end)
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if not data then return end
        local ok, id = pcall(function() return data.id end)
        if ok and id then return Handle(tooltip, id, false) end
        -- záloha: ID z hyperlinku
        local ok2, link = pcall(function() return data.hyperlink end)
        if ok2 then Handle(tooltip, IDFromLink(link), false) end
    end)
end
HookTooltip(GameTooltip)
HookTooltip(ItemRefTooltip)
ns.HookTooltip = HookTooltip

---------------------------------------------------------------------------
-- Okno /bis
---------------------------------------------------------------------------
local ROWS, ROW_H = 18, 24
local frame, rows, classButtons, specButtons = nil, {}, {}, {}
local currentSpec

local function SpecsOfClass(cls)
    local t = {}
    for si, s in ipairs(DATA) do
        if s.class == cls then table.insert(t, si) end
    end
    return t
end

local function ShowSpec(si)
    currentSpec = si
    ForeverBiSDB.lastSpec = si
    local spec = DATA[si]
    frame.header:SetText("|cff" .. CLASS_HEX[spec.class] .. spec.class .. " – " .. spec.spec .. "|r")

    -- zvýraznenie tlačidiel
    for cls, b in pairs(classButtons) do
        b:SetAlpha(cls == spec.class and 1 or 0.55)
    end
    local specs = SpecsOfClass(spec.class)
    for i, b in ipairs(specButtons) do
        local s = specs[i]
        if s then
            b:SetText(DATA[s].spec)
            b.specIndex = s
            b:SetAlpha(s == si and 1 or 0.6)
            b:Show()
        else
            b:Hide()
        end
    end

    for i = 1, ROWS do
        local row, it = rows[i], spec.items[i]
        if it then
            row.itemID = it.id
            row.slot:SetText(it.slot)
            row.name:SetText("|cffa335ee" .. it.name .. "|r")
            row.src:SetText(it.src)
            row.icon:SetTexture(C_Item.GetItemIconByID(it.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
            row:Show()
        else
            row.itemID = nil
            row:Hide()
        end
    end
end

local function CreateMainFrame()
    frame = CreateFrame("Frame", "ForeverBiSFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(640, 590)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    tinsert(UISpecialFrames, "ForeverBiSFrame") -- zatvorenie cez Esc

    local title = frame.TitleText or (frame.TitleContainer and frame.TitleContainer.TitleText)
    if not title then
        title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        title:SetPoint("TOP", 0, -5)
    end
    title:SetText("Forever BiS – Phase 1")

    -- class tlačidlá
    local bw = 66
    for i, cls in ipairs(CLASS_ORDER) do
        local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        b:SetSize(bw, 22)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * (bw + 2), -30)
        b:SetText("|cff" .. CLASS_HEX[cls] .. cls .. "|r")
        b:SetScript("OnClick", function() ShowSpec(SpecsOfClass(cls)[1]) end)
        classButtons[cls] = b
    end

    -- spec tlačidlá (max 4 na classu)
    for i = 1, 4 do
        local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        b:SetSize(110, 22)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 114, -56)
        b:SetScript("OnClick", function(self) ShowSpec(self.specIndex) end)
        specButtons[i] = b
    end

    frame.header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.header:SetPoint("TOPLEFT", 14, -86)

    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, frame)
        row:SetSize(612, ROW_H)
        row:SetPoint("TOPLEFT", 14, -108 - (i - 1) * ROW_H)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

        row.slot = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.slot:SetPoint("LEFT", 0, 0)
        row.slot:SetWidth(62)
        row.slot:SetJustifyH("LEFT")

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(20, 20)
        row.icon:SetPoint("LEFT", 64, 0)

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.name:SetWidth(250)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)

        row.src = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.src:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
        row.src:SetWidth(266)
        row.src:SetJustifyH("LEFT")
        row.src:SetWordWrap(false)

        row:SetScript("OnEnter", function(self)
            if not self.itemID then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.itemID)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:SetScript("OnClick", function(self)
            if self.itemID and IsModifiedClick("CHATLINK") then
                local _, link = C_Item.GetItemInfo(self.itemID)
                if link then ChatEdit_InsertLink(link) end
            end
        end)
        rows[i] = row
    end

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 14, 12)
    hint:SetText("Shift+klik = link do chatu · /bis tooltip · /bis minimap")
end

local function DefaultSpec()
    if ForeverBiSDB.lastSpec and DATA[ForeverBiSDB.lastSpec] then return ForeverBiSDB.lastSpec end
    return SpecsOfClass(playerClass or "Warrior")[1] or 1
end

local function Toggle()
    if not frame then CreateMainFrame() end
    if frame:IsShown() then
        frame:Hide()
    else
        ShowSpec(currentSpec or DefaultSpec())
        frame:Show()
    end
end

ns.Toggle = Toggle

SLASH_FOREVERBIS1 = "/bis"
SlashCmdList.FOREVERBIS = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "tooltip" then
        ForeverBiSDB.tooltip = not (ForeverBiSDB.tooltip ~= false)
        print("|cffffd100Forever BiS:|r info v tooltipe " .. (ForeverBiSDB.tooltip ~= false and "zapnuté" or "vypnuté"))
        return
    end
    if msg == "minimap" then
        ForeverBiSDB.minimap.hide = not ForeverBiSDB.minimap.hide
        ns.UpdateMinimapButton()
        print("|cffffd100Forever BiS:|r ikona pri minimape " .. (ForeverBiSDB.minimap.hide and "skrytá" or "zobrazená"))
        return
    end
    if msg == "debug" then
        ForeverBiSDB.debug = not ForeverBiSDB.debug
        local nt = 0
        for _ in pairs(TOKENS) do nt = nt + 1 end
        print(string.format("|cffffd100Forever BiS %s:|r debug %s · specov: %d · tokenov: %d",
            ns.VERSION, ForeverBiSDB.debug and "zapnutý" or "vypnutý", #DATA, nt))
        return
    end
    local tid = msg:match("^test%s+(%d+)$")
    if tid then
        -- vypíše tooltip riadky do chatu (na kontrolu bez tooltipu)
        local fake = { AddLine = function(_, t) print(t) end }
        local ok, err = pcall(AddBiSLines, fake, tonumber(tid))
        if not ok then print("|cffff4040chyba:|r", err) end
        return
    end
    if msg ~= "" then
        for _, cls in ipairs(CLASS_ORDER) do
            if cls:lower():find(msg, 1, true) == 1 then
                if not frame then CreateMainFrame() end
                ShowSpec(SpecsOfClass(cls)[1])
                frame:Show()
                return
            end
        end
    end
    Toggle()
end

---------------------------------------------------------------------------
-- Init
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == ADDON then
        ForeverBiSDB = ForeverBiSDB or {}
        ForeverBiSDB.minimap = ForeverBiSDB.minimap or { angle = 210, hide = false }
    elseif event == "PLAYER_LOGIN" then
        local _, token = UnitClass("player")
        if token then playerClass = token:sub(1, 1) .. token:sub(2):lower() end
        ns.CreateMinimapButton()
        -- AtlasLoot a iné addony si môžu robiť vlastné tooltipy
        for _, n in ipairs({ "AtlasLootTooltip", "AtlasLootItemTooltip", "ShoppingTooltip1", "ShoppingTooltip2" }) do
            if _G[n] then ns.HookTooltip(_G[n]) end
        end
    end
end)
