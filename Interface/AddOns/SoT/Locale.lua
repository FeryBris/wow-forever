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

-- The game loads a font file the first time a text uses it, and a text set
-- before that stays blank until it changes (the window's EP / GP / PR right
-- after login, 2026-12-22; /reload showed them). So it is loaded now, during
-- the loading screen, by a hidden text.
if UIParent then
	local preload = UIParent:CreateFontString(nil, "BACKGROUND")
	preload:SetFont(FILE, 12, "")
	preload:SetText("EP GP PR ěščřžýáíéůú")
	preload:Hide()
end

-- Every text in a frame set again: one drawn blank while its font was still
-- loading shows. Once, a moment after the window first opens.
function SoT.Redraw(frame)
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:IsObjectType("FontString") then
			local text = region:GetText()
			if text and text ~= "" then
				region:SetText("")
				region:SetText(text)
			end
		end
	end
	for _, child in ipairs({ frame:GetChildren() }) do
		SoT.Redraw(child)
	end
end

-- The same size, outline and colour, in our font. SetFont stays on a text for
-- good: a font object it gets later no longer changes its font or size. So only
-- for our own texts that keep their font object.
local function change(text)
	local path, size, flags = text:GetFont()
	if path and path ~= FILE and size and size > 0 then
		text:SetFont(FILE, size, flags or "")
	end
end

-- Our copy of a game's font object.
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

-- Another font object; the text's own colour and alignment stay.
local function setObject(text, object)
	local r, g, b, a = text:GetTextColor()
	local h, v = text:GetJustifyH(), text:GetJustifyV()
	text:SetFontObject(object)
	local r2, g2, b2, a2 = text:GetTextColor()
	if r ~= r2 or g ~= g2 or b ~= b2 or a ~= a2 then
		text:SetTextColor(r, g, b, a)
	end
	if text:GetJustifyH() ~= h then
		text:SetJustifyH(h)
	end
	if text:GetJustifyV() ~= v then
		text:SetJustifyV(v)
	end
end

-- For a text others use too: by a font object, which leaves nothing behind;
-- one with a font of its own (SetFont) gets that one back.
local function lend(text, undo)
	local path, size, flags = text:GetFont()
	if not path or path == FILE or not size or size <= 0 then
		return
	end
	local object = text:GetFontObject()
	local objectPath, objectSize
	if object then
		objectPath, objectSize = object:GetFont()
	end
	if objectPath == path and objectSize and math.abs(objectSize - size) < 0.1 then
		setObject(text, copyOf(object))
		undo[#undo + 1] = function()
			if ours[text:GetFontObject()] then -- else someone gave it another by now
				setObject(text, object)
			end
		end
	else
		text:SetFont(FILE, size, flags or "")
		undo[#undo + 1] = function()
			text:SetFont(path, size, flags or "")
		end
	end
end

local function apply(text, undo)
	if undo then
		lend(text, undo)
	else
		change(text)
	end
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
		apply(frame, undo)
	end
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:IsObjectType("FontString") then
			apply(region, undo)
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

-- Instead of SetFontObject, for a text of ours that gets another one later.
-- `name`: the game's font object.
function SoT.SetFont(text, name)
	text:SetFontObject(SoT.language == "cs" and _G[name] and copyOf(_G[name]) or name)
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
					setObject(text, copyOf(object))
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
				lend(text, undo)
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
