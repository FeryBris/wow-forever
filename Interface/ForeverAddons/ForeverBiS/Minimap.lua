-- Forever BiS – ikona pri minimape (bez knižníc): ľavý klik = okno, pravý = tooltip info, ťahaním sa posúva
local ADDON, ns = ...

local ICON = "Interface\\Icons\\INV_Misc_Book_11"
local button

local function UpdatePosition()
    local a = math.rad(ForeverBiSDB.minimap.angle or 210)
    local r = (Minimap:GetWidth() / 2) + 10
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    ForeverBiSDB.minimap.angle = math.deg(math.atan2(cy - my, cx - mx)) % 360
    UpdatePosition()
end

function ns.UpdateMinimapButton()
    if not button then return end
    if ForeverBiSDB.minimap.hide then button:Hide() else button:Show(); UpdatePosition() end
end

function ns.CreateMinimapButton()
    if button or not Minimap then return end
    button = CreateFrame("Button", "ForeverBiSMinimapButton", Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then
            SlashCmdList.FOREVERBIS("tooltip")
        else
            ns.Toggle()
        end
    end)
    button:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", OnDragUpdate)
    end)
    button:SetScript("OnDragStop", function(self)
        self:UnlockHighlight()
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Forever BiS")
        GameTooltip:AddLine("|cffffffffĽavý klik:|r otvoriť BiS listy", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("|cffffffffPravý klik:|r BiS info v tooltipe zap/vyp", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("|cffffffffŤahanie:|r posunúť ikonu", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("/bis minimap = skryť ikonu", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ns.UpdateMinimapButton()
end

-- Addon compartment (rozbaľovacie menu addonov pri minimape, ak ho klient má)
function ForeverBiS_OnCompartmentClick()
    ns.Toggle()
end
