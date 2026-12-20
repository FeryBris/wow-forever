-- The addons' language: English, or Czech when picked in Settings
-- (SoTDB.language). SoT.L("English text") gives it in that language; the Czech
-- is in Czech.lua here and in SoT_EPGP, by the English text. What isn't there
-- stays English. tools/sim/locale_check.py finds what is missing.
--
-- SoT.language is set when SoTDB is loaded (Core.lua), so in SoT's own files L
-- works only inside functions; SoT_EPGP loads after that. A change needs a
-- /reload: most texts are set once.
--
-- Not translated: what others read or the website gets - announcements in the
-- guild's chat, EPGP reasons - and class, spec and item names.
--
-- Fonts: the game's own (Friz Quadrata) has no c, d, e, n, r, t, u with a caron
-- or ring (read from the client's files, 2026-12-19); the chat's (Arial Narrow)
-- has them all. So in Czech the windows get Media\Nunito.ttf, the website's.

local _, SoT = ...

SoT.language = "en"
SoT.Czech = {}

function SoT.L(text)
	return SoT.language == "cs" and SoT.Czech[text] or text
end

local DAYS = { "Ne", "Po", "Út", "St", "Čt", "Pá", "So" }

-- date(), with the day's short name (%a) in the language.
function SoT.Date(format, t)
	if SoT.language == "cs" then
		format = format:gsub("%%a", DAYS[tonumber(date("%w", t)) + 1])
	end
	return date(format, t)
end

-- Fonts ------------------------------------------------------------------------

local FILE = "Interface\\AddOns\\SoT\\Media\\Nunito.ttf"

-- The same size, outline and colour, in our font; back(): as it was.
local function change(text, undo)
	local path, size, flags = text:GetFont()
	if path and path ~= FILE and size and size > 0 then
		text:SetFont(FILE, size, flags or "")
		if undo then
			undo[#undo + 1] = function()
				text:SetFont(path, size, flags or "")
			end
		end
	end
end

-- Our copy of a game's font object, for what sets its own by the state (buttons).
local copies, ours = {}, {}
local function copyOf(object)
	local name = object:GetName() or tostring(object)
	if not copies[name] then
		local copy = CreateFont("SoTCzech" .. name)
		copy:CopyFontObject(object)
		change(copy)
		copies[name], ours[copy] = copy, true
	end
	return copies[name]
end

-- Every text in a frame, after it was filled (new ones come with the rows).
-- `undo`: a table to collect what SoT.FontsBack takes back, for frames that
-- other addons or the game use too.
function SoT.Fonts(frame, undo)
	if SoT.language ~= "cs" or not frame then
		return
	end
	if frame:IsObjectType("Button") then
		for _, state in ipairs({ "Normal", "Highlight", "Disabled" }) do
			local object = frame["Get" .. state .. "FontObject"](frame)
			if object and not ours[object] then
				frame["Set" .. state .. "FontObject"](frame, copyOf(object))
				if undo then
					undo[#undo + 1] = function()
						frame["Set" .. state .. "FontObject"](frame, object)
					end
				end
			end
		end
	elseif frame:IsObjectType("EditBox") then
		change(frame, undo)
	end
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:IsObjectType("FontString") then
			change(region, undo)
		end
	end
	for _, child in ipairs({ frame:GetChildren() }) do
		SoT.Fonts(child, undo)
	end
end

function SoT.FontsBack(undo)
	for i = #undo, 1, -1 do
		undo[i]()
		undo[i] = nil
	end
end

-- Right after SetFontObject, where the text is measured.
function SoT.Font(text)
	if SoT.language == "cs" then
		change(text)
	end
end

-- A menu's entries (its own and those that open from it). By a font object:
-- the game's menus raise an error on SetFont, and give the font back themselves.
function SoT.MenuFonts(root)
	if SoT.language ~= "cs" or not root.EnumerateElementDescriptions then
		return
	end
	for _, entry in root:EnumerateElementDescriptions() do
		if entry.AddInitializer then
			entry:AddInitializer(function(button)
				local text = button.fontString
				local object = text and text:GetFontObject()
				if object and not ours[object] then
					local r, g, b, a = text:GetTextColor()
					text:SetFontObject(copyOf(object))
					text:SetTextColor(r, g, b, a)
				end
			end)
		end
		SoT.MenuFonts(entry)
	end
end

-- The lines a tooltip got from us: those after `before` (NumLines() then; nil:
-- all of them). The tooltip is everyone's: taken back when it's cleared.
local tooltips = {}
function SoT.TipFonts(tooltip, before)
	local name = SoT.language == "cs" and tooltip.GetName and tooltip:GetName()
	if not name then
		return
	end
	local undo = tooltips[tooltip]
	if not undo then
		undo = {}
		tooltips[tooltip] = undo
		local function back()
			SoT.FontsBack(undo)
		end
		pcall(tooltip.HookScript, tooltip, "OnTooltipCleared", back)
		pcall(tooltip.HookScript, tooltip, "OnHide", back)
	end
	for i = (before or 0) + 1, tooltip:NumLines() do
		for _, side in ipairs({ "TextLeft", "TextRight" }) do
			local text = _G[name .. side .. i]
			if text then
				change(text, undo)
			end
		end
	end
end

-- A StaticPopup (shared by all addons): the dialog's OnShow and OnHide.
local popups = {}
function SoT.PopupFonts(dialog)
	popups[dialog] = popups[dialog] or {}
	SoT.Fonts(dialog, popups[dialog])
end

function SoT.PopupFontsBack(dialog)
	SoT.FontsBack(popups[dialog] or {})
end
