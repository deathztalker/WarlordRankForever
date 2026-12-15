-- WarlordRank / UI.lua
-- Author: Deathztalker (John Matias Ortiz Peñailillo) | Character: Augustø Pynøchet
-- UX/UI moderno v4.1: gradientes WoW Forever 16001, animaciones Lerp/Pulse, dashboard en 3 pestañas y minimapa
local NS = _G.WarlordRank
if not NS then return end

local WIN_W = 376
local COLLAPSED_H = 50
local EXPANDED_H = 404

local ui = {}
local hookedPvPFrames = {}
local dockMonitor = CreateFrame("Frame")
local dockTick = 0
local watchTicks = 0
local lastDocked = nil
local lastShown = nil
local lastTarget = nil
local lastOffX = nil
local lastOffY = nil
local lastHostShown = nil
local lastAnyPvPShown = false
local lastStatusState = nil
local lastFrameBorderMode = nil
local lastStatusTextVal = nil
local lastSessionKey = nil
local lastActiveTab = nil
local lastShownRank = nil
local lastCrestRank = nil
local lastMinimapRank = nil
local lastMinimapAngle = nil
local lastMinimapPulseSpeed = nil
local pvpToggleBtn = nil
local minimapBtn = nil
local historyScroll = 0
local mapScroll = 0
local historyMapFilter = nil
local historyOutcomeFilter = "all"
local filteredMatchIndices = {}
local RefreshHistoryTab

-- Animator Lerp para StatusBars (solo corre mientras alguna barra esta interpolando)
local lerpBars = {}
local barLerpFrame = CreateFrame("Frame")
barLerpFrame:Hide()

local PVP_WATCH_NAMES = {
	"PVPRankFrame",
	"PVPFrame",
	"HonorFrame",
	"PVPParentFrame",
	"AtlasLootPVPSidePanel",
	"CharacterFrame",
}

-- Helpers visuales compartidos con EmbedPvP.lua
local UI = {}
NS.UI = UI

if _G.StaticPopupDialogs and not _G.StaticPopupDialogs["WARLORDRANK_CONFIRM_CLEAR_HISTORY"] then
	_G.StaticPopupDialogs["WARLORDRANK_CONFIRM_CLEAR_HISTORY"] = {
		text = "%s",
		button1 = _G.YES or "Yes",
		button2 = _G.NO or "No",
		OnAccept = function()
			if NS.ClearHistory then NS:ClearHistory() end
			if NS.L and NS.L.RESET_OK then NS.Print(NS.L.RESET_OK) end
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
end

local function SafeShown(f)
	if not f or (f.IsForbidden and f:IsForbidden()) or not f.IsShown then return false end
	local ok, shown = pcall(f.IsShown, f)
	return ok and NS.IsPlain(shown) and shown == true
end
UI.SafeShown = SafeShown

local function SetSolidColor(tex, r, g, b, a)
	if not tex then return end
	if tex.SetColorTexture then
		tex:SetColorTexture(r, g, b, a or 1)
	else
		tex:SetTexture(r, g, b, a or 1)
	end
end
UI.SetSolidColor = SetSolidColor

local function ApplyGradient(tex, orient, r1, g1, b1, a1, r2, g2, b2, a2)
	if not tex then return end
	if tex.SetGradient and type(_G.CreateColor) == "function" then
		SetSolidColor(tex, 1, 1, 1, 1)
		local c1 = _G.CreateColor(r1, g1, b1, a1 or 1)
		local c2 = _G.CreateColor(r2, g2, b2, a2 or 1)
		tex:SetGradient(orient or "VERTICAL", c1, c2)
	else
		SetSolidColor(tex, (r1 + r2) * 0.5, (g1 + g2) * 0.5, (b1 + b2) * 0.5, ((a1 or 1) + (a2 or 1)) * 0.5)
	end
end
UI.ApplyGradient = ApplyGradient

local function ApplyCardBackdrop(frame, bgTop, bgBot, bdColor, bdAlpha)
	if not frame then return end
	local rT, gT, bT, aT = bgTop[1], bgTop[2], bgTop[3], bgTop[4] or 0.95
	local rB, gB, bB, aB = bgBot[1], bgBot[2], bgBot[3], bgBot[4] or 0.97
	local bdR, bdG, bdB = bdColor[1] or 0.45, bdColor[2] or 0.45, bdColor[3] or 0.55
	local bdA = bdAlpha or 0.85

	local bg = frame._wrBg or frame:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", -1, 1)
	ApplyGradient(bg, "VERTICAL", rB, gB, bB, aB, rT, gT, bT, aT)
	frame._wrBg = bg

	local sheen = frame._wrSheen or frame:CreateTexture(nil, "ARTWORK", nil, 1)
	sheen:SetPoint("TOPLEFT", 1, -1)
	sheen:SetPoint("TOPRIGHT", -1, -1)
	sheen:SetHeight(1)
	SetSolidColor(sheen, 1, 1, 1, 0.08)
	frame._wrSheen = sheen

	local edges = frame._wrEdges
	if not edges then
		edges = {}
		for i = 1, 4 do edges[i] = frame:CreateTexture(nil, "BORDER", nil, 3) end
		edges[1]:SetPoint("TOPLEFT");     edges[1]:SetPoint("TOPRIGHT");    edges[1]:SetHeight(1)
		edges[2]:SetPoint("BOTTOMLEFT");  edges[2]:SetPoint("BOTTOMRIGHT"); edges[2]:SetHeight(1)
		edges[3]:SetPoint("TOPLEFT");     edges[3]:SetPoint("BOTTOMLEFT");  edges[3]:SetWidth(1)
		edges[4]:SetPoint("TOPRIGHT");    edges[4]:SetPoint("BOTTOMRIGHT"); edges[4]:SetWidth(1)
		frame._wrEdges = edges
	end
	for i = 1, 4 do SetSolidColor(edges[i], bdR, bdG, bdB, bdA) end
end
UI.ApplyCardBackdrop = ApplyCardBackdrop

local function SetBackdropBorder(frame, r, g, b, a)
	if not frame then return end
	if frame._wrEdges then
		for i = 1, 4 do SetSolidColor(frame._wrEdges[i], r, g, b, a or 1) end
	elseif frame.SetBackdropBorderColor then
		frame:SetBackdropBorderColor(r, g, b, a or 1)
	end
end
UI.SetBackdropBorder = SetBackdropBorder

local function MakeText(parent, fontObj, justifyH)
	local fs = parent:CreateFontString(nil, "OVERLAY", fontObj or "GameFontHighlightSmall")
	if fs.SetWordWrap then fs:SetWordWrap(false) end
	fs:SetJustifyH(justifyH or "LEFT")
	return fs
end
UI.MakeText = MakeText

local function AddCornerAccents(frame, r, g, b, a, size)
	if not frame then return end
	local sz = size or 6
	local cr, cg, cb, ca = r or 0.86, g or 0.68, b or 0.28, a or 0.85
	local corners = frame._wrCorners
	if not corners then
		corners = {}
		for i = 1, 8 do
			corners[i] = frame:CreateTexture(nil, "OVERLAY", nil, 4)
		end
		corners[1]:SetPoint("TOPLEFT", 0, 0);     corners[1]:SetSize(sz, 1)
		corners[2]:SetPoint("TOPLEFT", 0, 0);     corners[2]:SetSize(1, sz)
		corners[3]:SetPoint("TOPRIGHT", 0, 0);    corners[3]:SetSize(sz, 1)
		corners[4]:SetPoint("TOPRIGHT", 0, 0);    corners[4]:SetSize(1, sz)
		corners[5]:SetPoint("BOTTOMLEFT", 0, 0);  corners[5]:SetSize(sz, 1)
		corners[6]:SetPoint("BOTTOMLEFT", 0, 0);  corners[6]:SetSize(1, sz)
		corners[7]:SetPoint("BOTTOMRIGHT", 0, 0); corners[7]:SetSize(sz, 1)
		corners[8]:SetPoint("BOTTOMRIGHT", 0, 0); corners[8]:SetSize(1, sz)
		frame._wrCorners = corners
	end
	for i = 1, 8 do SetSolidColor(corners[i], cr, cg, cb, ca) end
end
UI.AddCornerAccents = AddCornerAccents

local function AttachHoverHighlight(frame, r, g, b, alpha)
	if not frame or frame._wrHoverAttached then return end
	frame._wrHoverAttached = true
	local isBtn = frame.IsObjectType and frame:IsObjectType("Button")
	local tex = frame:CreateTexture(nil, isBtn and "HIGHLIGHT" or "ARTWORK", nil, 3)
	tex:SetPoint("TOPLEFT", 1, -1)
	tex:SetPoint("BOTTOMRIGHT", -1, 1)
	if tex.SetBlendMode then tex:SetBlendMode("ADD") end
	SetSolidColor(tex, r or 1.0, g or 0.90, b or 0.55, alpha or 0.08)
	frame._wrHoverOverlay = tex
	if not isBtn and frame.HookScript then
		tex:Hide()
		frame:HookScript("OnEnter", function() if frame._wrHoverOverlay then frame._wrHoverOverlay:Show() end end)
		frame:HookScript("OnLeave", function() if frame._wrHoverOverlay then frame._wrHoverOverlay:Hide() end end)
	end
end
UI.AttachHoverHighlight = AttachHoverHighlight

local function MakeFlashAnim(tex, peakAlpha, dur)
	if not (tex and tex.CreateAnimationGroup) then return nil end
	local ag = tex:CreateAnimationGroup()
	local anim = ag:CreateAnimation("Alpha")
	anim:SetFromAlpha(peakAlpha or 0.55)
	anim:SetToAlpha(0.0)
	anim:SetDuration(dur or 0.50)
	anim:SetSmoothing("OUT")
	ag:SetScript("OnFinished", function() if tex.Hide then tex:Hide() end end)
	return ag
end
UI.MakeFlashAnim = MakeFlashAnim

local function TriggerFlash(tex, ag)
	if not tex then return end
	tex:Show()
	if ag then
		if ag.IsPlaying and ag:IsPlaying() then ag:Stop() end
		ag:Play()
	else
		tex:Hide()
	end
end
UI.TriggerFlash = TriggerFlash

local function MakeFlatButton(parent, w, h, label, theme, goldStyle)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	local bd = goldStyle and { 0.72, 0.56, 0.24 } or (theme and theme.border or { 0.45, 0.45, 0.55 })
	local ac = goldStyle and { 0.96, 0.78, 0.28 } or (theme and theme.accent or { 0.85, 0.35, 0.35 })
	ApplyCardBackdrop(b,
		goldStyle and { 0.14, 0.11, 0.07, 0.96 } or { 0.11, 0.12, 0.16, 0.96 },
		goldStyle and { 0.06, 0.05, 0.04, 0.98 } or { 0.06, 0.06, 0.09, 0.98 },
		bd, 0.88)

	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetPoint("TOPLEFT", 1, -1)
	hl:SetPoint("BOTTOMRIGHT", -1, 1)
	if hl.SetBlendMode then hl:SetBlendMode("ADD") end
	SetSolidColor(hl, ac[1], ac[2], ac[3], 0.22)
	b._hl = hl

	local topHl = b:CreateTexture(nil, "HIGHLIGHT")
	topHl:SetPoint("TOPLEFT", 1, -1)
	topHl:SetPoint("TOPRIGHT", -1, -1)
	topHl:SetHeight(1)
	SetSolidColor(topHl, goldStyle and 1.0 or ac[1], goldStyle and 0.90 or ac[2], goldStyle and 0.50 or ac[3], 0.65)

	local fs = MakeText(b, "GameFontHighlightSmall", "CENTER")
	fs:SetPoint("LEFT", 3, 0)
	fs:SetPoint("RIGHT", -3, 0)
	fs:SetText(label or "")
	b.text = fs

	if b.HookScript then
		local function resetLbl()
			fs:ClearAllPoints()
			fs:SetPoint("LEFT", 3, 0)
			fs:SetPoint("RIGHT", -3, 0)
		end
		b:HookScript("OnMouseDown", function()
			fs:ClearAllPoints()
			fs:SetPoint("LEFT", 3, -1)
			fs:SetPoint("RIGHT", -3, -1)
		end)
		b:HookScript("OnMouseUp", resetLbl)
		b:HookScript("OnHide", resetLbl)
	end
	return b
end
UI.MakeFlatButton = MakeFlatButton

local function MakePulseAnim(target, minA, maxA, dur)
	if not (target and target.CreateAnimationGroup) then return nil end
	local ag = target:CreateAnimationGroup()
	ag:SetLooping("BOUNCE")
	local anim = ag:CreateAnimation("Alpha")
	anim:SetFromAlpha(maxA or 1.0)
	anim:SetToAlpha(minA or 0.35)
	anim:SetDuration(dur or 0.65)
	anim:SetSmoothing("IN_OUT")
	ag._anim = anim
	return ag
end
UI.MakePulseAnim = MakePulseAnim

local function SetPulseSpeed(ag, dur)
	if ag and ag._anim and dur then
		ag._anim:SetDuration(dur)
	end
end
UI.SetPulseSpeed = SetPulseSpeed

local function UpdateBarSpark(widget)
	if not widget or not widget.spark or not widget.bar then return end
	local maxV = math.max(1, widget.targetMax or 1)
	local val = widget.dispVal or 0
	local frac = NS.Clamp(val / maxV, 0, 1)
	local rawW = widget.bar:GetWidth()
	local bw = (rawW and rawW > 10) and rawW or (widget.fixedWidth or 350)
	if frac > 0.015 and frac < 0.99 and bw > 10 then
		local targetX = math.floor(bw * frac + 0.5)
		if widget._sparkX ~= targetX then
			widget._sparkX = targetX
			widget.spark:ClearAllPoints()
			widget.spark:SetPoint("CENTER", widget.bar, "LEFT", targetX, 0)
		end
		widget.spark:Show()
	else
		widget._sparkX = nil
		widget.spark:Hide()
	end
end

local function UpdateBarQuestPreview(widget)
	if not widget or not widget.questPreview or not widget.bar then return end
	local safeMax = math.max(1, tonumber(widget.targetMax) or 1)
	local c = NS.Clamp(tonumber(widget.dispVal) or 0, 0, safeMax)
	local b = math.max(0, tonumber(widget.questBonus) or 0)
	if b <= 0 or c >= safeMax then
		if widget.questPreviewPulse and widget.questPreviewPulse.IsPlaying and widget.questPreviewPulse:IsPlaying() then
			widget.questPreviewPulse:Stop()
		end
		widget._qpX1 = nil
		widget._qpW = nil
		widget.questPreview:Hide()
		if widget.questPreviewCap then widget.questPreviewCap:Hide() end
		return
	end
	local startFrac = c / safeMax
	local endFrac = NS.Clamp((c + b) / safeMax, startFrac, 1)
	local rawW = widget.bar:GetWidth()
	local bw = (rawW and rawW > 10) and rawW or (widget.fixedWidth or 350)
	local x1 = math.floor(bw * startFrac + 0.5)
	local segW = math.max(2, math.floor(bw * (endFrac - startFrac) + 0.5))
	if x1 + segW > bw then segW = math.max(1, bw - x1) end
	if widget._qpX1 ~= x1 or widget._qpW ~= segW then
		widget._qpX1 = x1
		widget._qpW = segW
		widget.questPreview:ClearAllPoints()
		widget.questPreview:SetPoint("TOPLEFT", widget.bar, "TOPLEFT", x1, -1)
		widget.questPreview:SetPoint("BOTTOMLEFT", widget.bar, "BOTTOMLEFT", x1, 1)
		widget.questPreview:SetWidth(segW)
	end
	widget.questPreview:Show()
	if widget.questPreviewCap then widget.questPreviewCap:Show() end
	if widget.questPreviewPulse and (not widget.IsVisible or widget:IsVisible())
		and not (widget.questPreviewPulse.IsPlaying and widget.questPreviewPulse:IsPlaying()) then
		widget.questPreviewPulse:Play()
	end
end

barLerpFrame:SetScript("OnUpdate", function(_, elapsed)
	local anyActive = false
	local step = math.min(1, elapsed * 10)
	for i = 1, #lerpBars do
		local w = lerpBars[i]
		if w and w.animating then
			local diff = (w.targetVal or 0) - (w.dispVal or 0)
			if math.abs(diff) <= 0.35 or step >= 1 then
				w.dispVal = w.targetVal or 0
				w.animating = false
			else
				w.dispVal = (w.dispVal or 0) + diff * step
				anyActive = true
			end
			w.bar:SetValue(NS.Clamp(w.dispVal, 0, math.max(1, w.targetMax or 1)))
			UpdateBarSpark(w)
			UpdateBarQuestPreview(w)
		end
	end
	if not anyActive then
		barLerpFrame:Hide()
	end
end)

local function SetBarTarget(widget, cur, maxV, instant)
	if not widget or not widget.bar then return end
	local safeMax = math.max(1, maxV or 1)
	local safeCur = NS.Clamp(cur or 0, 0, safeMax)
	widget.targetMax = safeMax
	widget.targetVal = safeCur
	widget.bar:SetMinMaxValues(0, safeMax)

	if not widget.registeredLerp then
		widget.registeredLerp = true
		lerpBars[#lerpBars + 1] = widget
	end

	if instant or widget.dispVal == nil or math.abs(safeCur - widget.dispVal) < 0.5 then
		widget.dispVal = safeCur
		widget.animating = false
		widget.bar:SetValue(safeCur)
		UpdateBarSpark(widget)
		UpdateBarQuestPreview(widget)
	else
		if safeCur > (widget.dispVal or 0) + 0.5 and widget.flashTex then
			TriggerFlash(widget.flashTex, widget.flashAnim)
		end
		widget.animating = true
		barLerpFrame:Show()
	end
end
UI.SetBarTarget = SetBarTarget

local function SetBarFillGradient(widget, r, g, b)
	if not widget or not widget.bar then return end
	if widget._fillR == r and widget._fillG == g and widget._fillB == b then return end
	widget._fillR, widget._fillG, widget._fillB = r, g, b
	widget.bar:SetStatusBarColor(r, g, b, 1)
	local tex = widget.bar:GetStatusBarTexture()
	if tex and tex.SetGradient and type(_G.CreateColor) == "function" then
		local cL = _G.CreateColor(math.max(0.08, r * 0.62), math.max(0.08, g * 0.62), math.max(0.08, b * 0.62), 1)
		local cR = _G.CreateColor(math.min(1, r * 1.18 + 0.06), math.min(1, g * 1.18 + 0.06), math.min(1, b * 1.18 + 0.06), 1)
		tex:SetGradient("HORIZONTAL", cL, cR)
	end
	if widget.spark then
		widget.spark:SetVertexColor(math.min(1, r * 0.45 + 0.58), math.min(1, g * 0.45 + 0.58), math.min(1, b * 0.45 + 0.58), 0.94)
	end
end
UI.SetBarFillGradient = SetBarFillGradient

local function SetBarBorderColor(widget, r, g, b, a)
	if not widget or not widget.barEdges then return end
	local alpha = a or 0.80
	if widget._bdR == r and widget._bdG == g and widget._bdB == b and widget._bdA == alpha then return end
	widget._bdR, widget._bdG, widget._bdB, widget._bdA = r, g, b, alpha
	for i = 1, 4 do
		SetSolidColor(widget.barEdges[i], r, g, b, alpha)
	end
end
UI.SetBarBorderColor = SetBarBorderColor

local function SetBarQuestPreview(widget, cur, bonus, maxV)
	if not widget or not widget.questPreview or not widget.bar then return end
	widget.questBonus = math.max(0, tonumber(bonus) or 0)
	if maxV ~= nil then widget.targetMax = math.max(1, tonumber(maxV) or 1) end
	if widget.dispVal == nil and cur ~= nil then widget.dispVal = tonumber(cur) or 0 end
	UpdateBarQuestPreview(widget)
end
UI.SetBarQuestPreview = SetBarQuestPreview

local function MakeProgressBar(parent, yOff, titleText, fillR, fillG, fillB, theme, showTicks, compact)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetPoint("TOPLEFT", compact and 8 or 12, yOff)
	holder:SetPoint("TOPRIGHT", compact and -8 or -12, yOff)
	holder:SetHeight(compact and 21 or 27)

	local lbl = MakeText(holder, "GameFontNormalSmall", "LEFT")
	lbl:SetPoint("TOPLEFT", 0, 0)
	lbl:SetWidth(compact and 98 or 150)
	lbl:SetText(titleText)
	lbl:SetTextColor(0.95, 0.84, 0.54)

	local val = MakeText(holder, "GameFontHighlightSmall", "RIGHT")
	val:SetPoint("TOPRIGHT", 0, 0)
	val:SetPoint("LEFT", lbl, "RIGHT", 4, 0)
	val:SetText("0 / 0 (0%)")

	local barH = compact and 8 or 11
	local bar = CreateFrame("StatusBar", nil, holder)
	bar:SetPoint("TOPLEFT", 0, compact and -12 or -14)
	bar:SetPoint("TOPRIGHT", 0, compact and -12 or -14)
	bar:SetHeight(barH)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)

	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	ApplyGradient(bg, "VERTICAL", 0.02, 0.02, 0.035, 0.96, 0.06, 0.06, 0.09, 0.96)

	local gloss = bar:CreateTexture(nil, "ARTWORK", nil, 2)
	gloss:SetPoint("TOPLEFT", 1, -1)
	gloss:SetPoint("TOPRIGHT", -1, -1)
	gloss:SetHeight(compact and 3 or 4)
	SetSolidColor(gloss, 1, 1, 1, 0.14)

	local questPreview = bar:CreateTexture(nil, "ARTWORK", nil, 3)
	SetSolidColor(questPreview, 1.0, 0.84, 0.22, 0.44)
	questPreview:Hide()
	local questPreviewPulse = MakePulseAnim(questPreview, 0.26, 0.56, 1.35)

	local questPreviewCap = bar:CreateTexture(nil, "ARTWORK", nil, 4)
	questPreviewCap:SetPoint("TOPRIGHT", questPreview, "TOPRIGHT", 0, 0)
	questPreviewCap:SetPoint("BOTTOMRIGHT", questPreview, "BOTTOMRIGHT", 0, 0)
	questPreviewCap:SetWidth(1)
	SetSolidColor(questPreviewCap, 1.0, 0.94, 0.52, 0.92)
	questPreviewCap:Hide()

	local spark = bar:CreateTexture(nil, "OVERLAY")
	spark:SetSize(compact and 12 or 16, math.floor(barH * 2.2))
	spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
	if spark.SetBlendMode then spark:SetBlendMode("ADD") end
	spark:SetVertexColor(1.0, 0.96, 0.80, 0.92)
	spark:Hide()

	local flashTex = bar:CreateTexture(nil, "OVERLAY", nil, 2)
	flashTex:SetPoint("TOPLEFT", 1, -1)
	flashTex:SetPoint("BOTTOMRIGHT", -1, 1)
	if flashTex.SetBlendMode then flashTex:SetBlendMode("ADD") end
	SetSolidColor(flashTex, 1.0, 0.92, 0.55, 0.45)
	flashTex:Hide()
	local flashAnim = MakeFlashAnim(flashTex, 0.45, 0.55)

	if showTicks then
		local bw = (WIN_W - 24)
		for _, frac in ipairs({ 0.25, 0.50, 0.75 }) do
			local tk = bar:CreateTexture(nil, "OVERLAY")
			tk:SetSize(1, barH - 2)
			tk:SetPoint("LEFT", bar, "LEFT", math.floor(bw * frac + 0.5), 0)
			SetSolidColor(tk, 0, 0, 0, 0.36)
		end
	end

	local bd = theme and theme.border or { 0.35, 0.35, 0.45 }
	local brd = {}
	for i = 1, 4 do
		local t = bar:CreateTexture(nil, "OVERLAY", nil, 3)
		SetSolidColor(t, bd[1], bd[2], bd[3], 0.80)
		brd[i] = t
	end
	brd[1]:SetPoint("TOPLEFT");     brd[1]:SetPoint("TOPRIGHT");    brd[1]:SetHeight(1)
	brd[2]:SetPoint("BOTTOMLEFT");  brd[2]:SetPoint("BOTTOMRIGHT"); brd[2]:SetHeight(1)
	brd[3]:SetPoint("TOPLEFT");     brd[3]:SetPoint("BOTTOMLEFT");  brd[3]:SetWidth(1)
	brd[4]:SetPoint("TOPRIGHT");    brd[4]:SetPoint("BOTTOMRIGHT"); brd[4]:SetWidth(1)

	holder.label = lbl
	holder.value = val
	holder.bar = bar
	holder.barEdges = brd
	holder.spark = spark
	holder.questPreview = questPreview
	holder.questPreviewCap = questPreviewCap
	holder.questPreviewPulse = questPreviewPulse
	holder.flashTex = flashTex
	holder.flashAnim = flashAnim
	holder.fixedWidth = compact and 260 or (WIN_W - 24)
	SetBarFillGradient(holder, fillR, fillG, fillB)
	return holder
end
UI.MakeProgressBar = MakeProgressBar

local function FormatGoalEstimate(goal, includeDays, doneText)
	if goal.net <= 0 then return "|cff44ee66" .. doneText .. "|r" end
	local bgUnit = (NS.L and NS.L.BG_SHORT) or "BG"
	if includeDays then
		return string.format("%d %s · %s · %s", goal.bgs, bgUnit, NS.FormatHours(goal.hours), NS.FormatDays(goal.days))
	end
	return string.format("%d %s · %s", goal.bgs, bgUnit, NS.FormatHours(goal.hours))
end
UI.FormatGoalEstimate = FormatGoalEstimate

local function MakeKPICard(parent, xOff, yOff, w, titleText, theme, lblW)
	local card = CreateFrame("Frame", nil, parent)
	card:SetSize(w, 25)
	card:SetPoint("TOPLEFT", xOff, yOff)
	ApplyCardBackdrop(card, { 0.08, 0.085, 0.125, 0.94 }, { 0.045, 0.045, 0.07, 0.96 }, theme.border, 0.68)

	local topLine = card:CreateTexture(nil, "ARTWORK", nil, 2)
	topLine:SetPoint("TOPLEFT", 1, -1)
	topLine:SetPoint("TOPRIGHT", -1, -1)
	topLine:SetHeight(1)
	ApplyGradient(topLine, "HORIZONTAL", theme.accent[1], theme.accent[2], theme.accent[3], 0.65, 0.96, 0.80, 0.30, 0.35)

	local dot = card:CreateTexture(nil, "OVERLAY")
	dot:SetSize(4, 4)
	dot:SetPoint("LEFT", 5, 0)
	SetSolidColor(dot, theme.glow[1], theme.glow[2], theme.glow[3], 0.90)

	local lbl = MakeText(card, "GameFontHighlightSmall", "LEFT")
	lbl:SetPoint("LEFT", dot, "RIGHT", 4, 0)
	lbl:SetWidth(lblW or 54)
	lbl:SetText(titleText)
	lbl:SetTextColor(theme.glow[1], theme.glow[2], theme.glow[3])

	local val = MakeText(card, "GameFontHighlightSmall", "RIGHT")
	val:SetPoint("RIGHT", -6, 0)
	val:SetPoint("LEFT", lbl, "RIGHT", 2, 0)
	val:SetText("-")
	val:SetTextColor(0.95, 0.96, 0.98)

	card.dot = dot
	card.topLine = topLine
	card.label = lbl
	card.value = val
	return card
end

local function MakeEstimateRow(parent, yOff, nameText)
	local row = CreateFrame("Frame", nil, parent)
	row:SetPoint("TOPLEFT", 10, yOff)
	row:SetPoint("TOPRIGHT", -8, yOff)
	row:SetHeight(16)

	local lbl = MakeText(row, "GameFontNormalSmall", "LEFT")
	lbl:SetPoint("LEFT", 0, 0)
	lbl:SetWidth(94)
	lbl:SetText(nameText)
	lbl:SetTextColor(0.92, 0.83, 0.60)

	local val = MakeText(row, "GameFontHighlightSmall", "RIGHT")
	val:SetPoint("RIGHT", 0, 0)
	val:SetPoint("LEFT", lbl, "RIGHT", 4, 0)
	val:SetText("-")

	row.label = lbl
	row.value = val
	return row
end

local function MakeStepperRow(parent, yOff, labelText, theme, onDelta, onToggleAuto, onTooltip)
	local row = CreateFrame("Frame", nil, parent)
	row:SetPoint("TOPLEFT", 10, yOff)
	row:SetPoint("TOPRIGHT", -10, yOff)
	row:SetHeight(21)
	row:EnableMouse(true)
	if row.EnableMouseWheel then row:EnableMouseWheel(true) end
	AttachHoverHighlight(row, theme.glow[1], theme.glow[2], theme.glow[3], 0.06)

	local function refreshTipIfOwned()
		if GameTooltip and GameTooltip:IsOwned(row) and onTooltip then
			onTooltip(row)
		end
	end

	local plus = MakeFlatButton(row, 20, 18, "+", theme)
	plus:SetPoint("RIGHT", 0, 0)
	plus:SetScript("OnClick", function()
		onDelta(1, IsShiftKeyDown and IsShiftKeyDown())
		refreshTipIfOwned()
	end)

	local val = MakeText(row, "GameFontHighlightSmall", "CENTER")
	val:SetPoint("RIGHT", plus, "LEFT", -3, 0)
	val:SetWidth(54)
	val:SetText("0")

	local minus = MakeFlatButton(row, 20, 18, "-", theme)
	minus:SetPoint("RIGHT", val, "LEFT", -3, 0)
	minus:SetScript("OnClick", function()
		onDelta(-1, IsShiftKeyDown and IsShiftKeyDown())
		refreshTipIfOwned()
	end)

	local autoBtn = MakeFlatButton(row, 38, 18, NS.L.QUESTS_AUTO, theme)
	autoBtn:SetPoint("RIGHT", minus, "LEFT", -4, 0)
	if onToggleAuto then
		autoBtn:SetScript("OnClick", function()
			onToggleAuto()
			refreshTipIfOwned()
		end)
	end

	local lbl = MakeText(row, "GameFontHighlightSmall", "LEFT")
	lbl:SetPoint("LEFT", 2, 0)
	lbl:SetPoint("RIGHT", autoBtn, "LEFT", -4, 0)
	lbl:SetText(labelText)
	lbl:SetTextColor(0.86, 0.88, 0.92)

	row:SetScript("OnMouseWheel", function(_, delta)
		onDelta(delta > 0 and 1 or -1, IsShiftKeyDown and IsShiftKeyDown())
		refreshTipIfOwned()
	end)
	if onTooltip then
		local function showTip() onTooltip(row) end
		local function hideTip() if GameTooltip then GameTooltip:Hide() end end
		row:SetScript("OnEnter", showTip)
		row:SetScript("OnLeave", hideTip)
		for _, sub in ipairs({ autoBtn, minus, plus }) do
			if sub.HookScript then
				sub:HookScript("OnEnter", showTip)
				sub:HookScript("OnLeave", hideTip)
			end
		end
	end

	row.label = lbl
	row.value = val
	row.autoBtn = autoBtn
	row.minus = minus
	row.plus = plus
	return row
end

local function FindPvPAnchor()
	local charShown = SafeShown(_G.CharacterFrame)
	local charX = charShown and 38 or -32
	if SafeShown(_G.PVPRankFrame) then return _G.PVPRankFrame, charX, -12 end
	if SafeShown(_G.PVPFrame) then return _G.PVPFrame, charX, -12 end
	if SafeShown(_G.HonorFrame) then return _G.HonorFrame, charX, -12 end
	if SafeShown(_G.PVPParentFrame) then return _G.PVPParentFrame, 6, 0 end
	local cached = NS.GetCachedPvPFrame and NS:GetCachedPvPFrame()
	if cached and SafeShown(cached) then
		if _G.CharacterFrame and charShown and cached ~= _G.CharacterFrame then
			return _G.CharacterFrame, 38, -12
		end
		return cached, charX, -12
	end
	return nil, 0, 0
end
UI.FindPvPAnchor = FindPvPAnchor

function NS:HasVisiblePvPAnchor()
	return FindPvPAnchor() ~= nil
end

local function ResolveToggleHost()
	local host = _G.PVPRankFrame or _G.PVPFrame or _G.HonorFrame or _G.PVPParentFrame
	if not host and NS.GetCachedPvPFrame then
		local cached = NS:GetCachedPvPFrame()
		if cached and cached ~= _G.CharacterFrame then
			host = cached
		end
	end
	return host
end

local function UpdatePvPToggleLabel()
	if not pvpToggleBtn then return end
	local w = NS:GetWeeklySummary()
	if w.unpicked > 0 then
		pvpToggleBtn.text:SetText("R14!")
	elseif w.ready > 0 then
		pvpToggleBtn.text:SetText("R14*")
	else
		pvpToggleBtn.text:SetText(NS.L.BTN_R14)
	end
end

local function EnsurePvPToggleButton(theme)
	local db = NS:EnsureDB()
	if db.embedPvP ~= false then
		if pvpToggleBtn then
			pvpToggleBtn:Hide()
		end
		return
	end
	local host = ResolveToggleHost()
	if not host or (host.IsForbidden and host:IsForbidden()) then return end

	if not pvpToggleBtn then
		local btn = MakeFlatButton(host, 44, 18, NS.L.BTN_R14, theme, true)
		btn:SetFrameLevel((host:GetFrameLevel() or 1) + 12)
		btn.text:SetTextColor(1.0, 0.86, 0.36)
		btn:SetScript("OnClick", function()
			local db = NS:EnsureDB()
			db.docked = true
			db.shown = not db.shown
			NS:UpdateDockLayout()
			if db.shown then NS:RefreshUI() end
		end)
		btn:SetScript("OnEnter", function(selfBtn)
			if not GameTooltip then return end
			local w = NS:GetWeeklySummary()
			local L = NS.L
			GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
			GameTooltip:ClearLines()
			GameTooltip:AddLine(L.TITLE .. " (" .. theme.className .. ")")
			GameTooltip:AddLine(L.TT_TOGGLE_CLICK, 0.85, 0.85, 0.85, true)
			if w.unpicked > 0 then
				local missPts = (w.unpickedPts and w.unpickedPts > 0) and w.unpickedPts or NS.QUEST_PTS
				GameTooltip:AddLine(string.format(L.WEEKLY_MISSING_ONE, missPts), 1, 0.72, 0.25)
			elseif w.ready > 0 then
				GameTooltip:AddLine(string.format(L.WEEKLY_READY_FMT, L.WEEKLY_DEFAULT_TITLE, w.readyPts or 0), 1, 0.88, 0.30)
			end
			GameTooltip:Show()
		end)
		btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		btn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -56, -14)
		pvpToggleBtn = btn
		UpdatePvPToggleLabel()
	end

	local hostShown = SafeShown(host)
	if lastHostShown ~= hostShown then
		lastHostShown = hostShown
		pvpToggleBtn:SetShown(hostShown)
	end
end

local function HookWatchTarget(c)
	if not c or hookedPvPFrames[c] or (c.IsForbidden and c:IsForbidden()) or not c.HookScript then
		return
	end
	hookedPvPFrames[c] = true
	c:HookScript("OnShow", function()
		NS:UpdateDockLayout()
		if _G.C_Timer and type(_G.C_Timer.After) == "function" and NS.CheckEmbedLayout then
			_G.C_Timer.After(0, function()
				if NS.CheckEmbedLayout then NS:CheckEmbedLayout() end
			end)
		end
		if NS.ScheduleScan then NS:ScheduleScan(0.15, true) end
	end)
	c:HookScript("OnSizeChanged", function()
		if NS.CheckEmbedLayout then NS:CheckEmbedLayout() end
	end)
	c:HookScript("OnHide", function()
		NS:UpdateDockLayout()
	end)
end

local function WatchPvPFrames()
	for i = 1, #PVP_WATCH_NAMES do
		HookWatchTarget(_G[PVP_WATCH_NAMES[i]])
	end
	if NS.GetCachedPvPFrame then
		HookWatchTarget(NS:GetCachedPvPFrame())
	end
end

function NS:ApplyWindowScale()
	if not self.frame or not self.frame.SetScale then return end
	local db = self:EnsureDB()
	local sc = NS.Clamp(tonumber(db.uiScale) or 1.0, 0.75, 1.35)
	self.frame:SetScale(sc)
end

function NS:ApplyWindowPosition()
	if not self.frame then return end
	local db = self:EnsureDB()
	local pos = db.pos or {}
	self.frame:ClearAllPoints()
	self.frame:SetPoint(pos.point or "CENTER", UIParent, pos.relPoint or "CENTER", pos.x or 0, pos.y or 0)
end

function NS:UpdateDockLayout()
	if not self.frame then return end
	local db = self:EnsureDB()
	local didRefresh = false
	WatchPvPFrames()
	EnsurePvPToggleButton(self:GetTheme())

	local docked = db.docked and true or false
	local shownOpt = (db.shown ~= false)
	local anyPvPShown = (FindPvPAnchor() ~= nil)
	if anyPvPShown and not lastAnyPvPShown then
		lastAnyPvPShown = true
		if self.ResetAutoScanFlag then self:ResetAutoScanFlag() end
		if self.ScheduleScan then self:ScheduleScan(0.15, true) end
	elseif not anyPvPShown and lastAnyPvPShown then
		lastAnyPvPShown = false
		if self.ResetAutoScanFlag then self:ResetAutoScanFlag() end
	end

	if docked then
		local anchor, offX, offY = FindPvPAnchor()
		if anchor and shownOpt then
			local atlasSide = SafeShown(_G.AtlasLootPVPSidePanel) and _G.AtlasLootPVPSidePanel or nil
			local target = atlasSide or anchor
			local x = atlasSide and 6 or offX
			local y = atlasSide and 0 or offY

			if lastDocked ~= true or lastShown ~= true or lastTarget ~= target or lastOffX ~= x or lastOffY ~= y then
				lastDocked, lastShown, lastTarget, lastOffX, lastOffY = true, true, target, x, y
				self.frame:SetFrameStrata("HIGH")
				self.frame:ClearAllPoints()
				self.frame:SetPoint("TOPLEFT", target, "TOPRIGHT", x, y)
			end
			if not self.frame:IsShown() then
				self.frame:Show()
				self:RefreshUI()
				didRefresh = true
				if self.ScheduleScan then self:ScheduleScan(0.20, true) end
			end
		else
			if lastDocked ~= true or lastShown ~= false or lastTarget ~= nil then
				lastDocked, lastShown, lastTarget, lastOffX, lastOffY = true, false, nil, nil, nil
			end
			if self.frame:IsShown() then self.frame:Hide() end
		end
	else
		if lastDocked ~= false or lastTarget ~= nil then
			lastDocked = false
			lastTarget, lastOffX, lastOffY = nil, nil, nil
			self.frame:SetFrameStrata("MEDIUM")
			self:ApplyWindowPosition()
		end
		lastShown = shownOpt
		if shownOpt and not self.frame:IsShown() then
			self.frame:Show()
			self:RefreshUI()
			didRefresh = true
		elseif not shownOpt and self.frame:IsShown() then
			self.frame:Hide()
		end
	end

	if not didRefresh and self.RefreshPvPEmbed then
		self:RefreshPvPEmbed()
	end
	lastHostShown = SafeShown(ResolveToggleHost())
end

function NS:UpdateLiveStatusLine()
	if self.UpdatePvPEmbedStatus then
		self:UpdatePvPEmbedStatus()
	end
	if not ui.statusText then return end
	local L = self.L
	local state, mapName, elapsed, queuedCount = "idle", "", 0, 0
	if self.GetLivePrimaryStatus then
		state, mapName, elapsed, queuedCount = self:GetLivePrimaryStatus()
	end

	local textVal, dr, dg, dbCol, tr, tg, tb
	if state == "active" then
		dr, dg, dbCol = 0.96, 0.30, 0.24
		tr, tg, tb = 0.98, 0.42, 0.34
		textVal = string.format(L.ACTIVE_STATUS, mapName, self.FormatMMSS(elapsed))
	elseif state == "confirm" then
		dr, dg, dbCol = 1.0, 0.82, 0.18
		tr, tg, tb = 1.0, 0.84, 0.22
		textVal = string.format(L.CONFIRM_STATUS, mapName, self.FormatMMSS(elapsed))
	elseif state == "queued" then
		dr, dg, dbCol = 0.25, 0.80, 1.0
		tr, tg, tb = 0.40, 0.85, 1.0
		if (queuedCount or 1) > 1 and L.QUEUED_MULTI then
			textVal = string.format(L.QUEUED_MULTI, queuedCount, mapName, self.FormatMMSS(elapsed))
		else
			textVal = string.format(L.QUEUED_STATUS, mapName, self.FormatMMSS(elapsed))
		end
	else
		dr, dg, dbCol = 0.42, 0.45, 0.50
		tr, tg, tb = 0.65, 0.67, 0.72
		textVal = L.IDLE_STATUS
	end

	if lastStatusState ~= state or lastStatusTextVal ~= textVal then
		lastStatusTextVal = textVal
		SetSolidColor(ui.statusDot, dr, dg, dbCol, 1)
		ui.statusText:SetTextColor(tr, tg, tb)
		ui.statusText:SetText(textVal)
	end

	if ui.statusPill and lastStatusState ~= state then
		lastStatusState = state
		if state == "confirm" then
			SetBackdropBorder(ui.statusPill, 1.0, 0.84, 0.20, 1.0)
			if ui.statusPulse then
				SetPulseSpeed(ui.statusPulse, 0.42)
				ui.statusPulse:Play()
			end
		elseif state == "active" then
			SetBackdropBorder(ui.statusPill, 0.90, 0.28, 0.24, 0.78)
			if ui.statusPulse then
				SetPulseSpeed(ui.statusPulse, 0.75)
				ui.statusPulse:Play()
			end
		elseif state == "queued" then
			SetBackdropBorder(ui.statusPill, 0.25, 0.72, 0.95, 0.72)
			if ui.statusPulse then
				SetPulseSpeed(ui.statusPulse, 1.15)
				ui.statusPulse:Play()
			end
		else
			if ui.statusPulse then ui.statusPulse:Stop(); ui.statusDot:SetAlpha(1) end
			local bd = self:GetTheme().border
			SetBackdropBorder(ui.statusPill, bd[1], bd[2], bd[3], 0.55)
		end
	end

	if ui.collapseBtn and ui.collapseBtn.text then
		if NS.db and NS.db.collapsed then
			if state == "confirm" then ui.collapseBtn.text:SetTextColor(1.0, 0.84, 0.22)
			elseif state == "active" then ui.collapseBtn.text:SetTextColor(0.98, 0.42, 0.34)
			elseif state == "queued" then ui.collapseBtn.text:SetTextColor(0.40, 0.85, 1.0)
			else ui.collapseBtn.text:SetTextColor(0.92, 0.94, 0.98) end
		else
			ui.collapseBtn.text:SetTextColor(0.92, 0.94, 0.98)
		end
	end

	if self.frame then
		local fbMode = (NS.db and NS.db.collapsed and state) or "normal"
		if lastFrameBorderMode ~= fbMode then
			lastFrameBorderMode = fbMode
			if fbMode == "confirm" then
				SetBackdropBorder(self.frame, 1.0, 0.84, 0.20, 0.98)
			elseif fbMode == "active" then
				SetBackdropBorder(self.frame, 0.95, 0.30, 0.24, 0.94)
			elseif fbMode == "queued" then
				SetBackdropBorder(self.frame, 0.25, 0.78, 1.0, 0.92)
			else
				local bd = self:GetTheme().border
				SetBackdropBorder(self.frame, bd[1], bd[2], bd[3], 0.92)
			end
		end
	end

	local ses = self.session or { wins = 0, losses = 0, pts = 0, streak = 0 }
	local sWins, sLosses, sPts = ses.wins or 0, ses.losses or 0, ses.pts or 0
	local streak = ses.streak or 0
	local tSum = self.lastTodaySummary
	local useToday = (sWins == 0 and sLosses == 0 and sPts == 0 and tSum and ((tSum.wins or 0) + (tSum.losses or 0)) > 0) and true or false
	local tWins = useToday and (tSum.wins or 0) or 0
	local tLosses = useToday and (tSum.losses or 0) or 0
	local sesKey = useToday
		and string.format("T:%d:%d", tWins, tLosses)
		or string.format("%d:%d:%d:%d", sWins, sLosses, sPts, streak)
	if lastSessionKey ~= sesKey then
		lastSessionKey = sesKey
		if useToday then
			ui.sessionText:SetText(string.format("|cff72cfff%s|r %d%s-%d%s", L.TODAY_SHORT, tWins, L.W_SHORT, tLosses, L.L_SHORT))
		elseif streak >= 2 then
			ui.sessionText:SetText(string.format("%d%s-%d%s |cff44ee66(%d%s)|r", sWins, L.W_SHORT, sLosses, L.L_SHORT, streak, L.W_SHORT))
		elseif streak <= -2 then
			ui.sessionText:SetText(string.format("%d%s-%d%s |cffff6655(%d%s)|r", sWins, L.W_SHORT, sLosses, L.L_SHORT, math.abs(streak), L.L_SHORT))
		else
			local ptsStr = NS.FormatNumber(sPts)
			local ptsText = (sPts > 0) and string.format("|cffffcc33+%s%s|r", ptsStr, L.PTS_SHORT or "p") or string.format("+%s%s", ptsStr, L.PTS_SHORT or "p")
			ui.sessionText:SetText(string.format("%d%s-%d%s (%s)", sWins, L.W_SHORT, sLosses, L.L_SHORT, ptsText))
		end
	end
end

function NS:OnQueuePop(mapName)
	lastStatusState = nil
	if ui.statusPill then
		SetBackdropBorder(ui.statusPill, 1.0, 0.86, 0.22, 1.0)
	end
	if self.PlayAlertSound then self:PlayAlertSound("pop") end
	self:Debug("Pop BG: " .. tostring(mapName or "?"))
	if self.UpdateLiveStatusLine then self:UpdateLiveStatusLine() end
	if self.UpdateMinimapBadge then self:UpdateMinimapBadge() end
end

-- Tooltips interactivos (100% multidioma, con deteccion inteligente de bordes de pantalla)
local function GetSmartAnchor(frame, preferred)
	local pref = preferred or "ANCHOR_RIGHT"
	if pref ~= "ANCHOR_RIGHT" and pref ~= "ANCHOR_LEFT" then
		return pref
	end
	if frame and frame.GetCenter and _G.UIParent and _G.UIParent.GetWidth then
		local okC, cx = pcall(frame.GetCenter, frame)
		local sw = _G.UIParent:GetWidth()
		if okC and NS.IsPlain(cx) and type(cx) == "number" and sw and sw > 0 then
			local scale = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1
			local uScale = (_G.UIParent.GetEffectiveScale and _G.UIParent:GetEffectiveScale()) or 1
			local screenX = cx * (scale / math.max(0.01, uScale))
			if pref == "ANCHOR_RIGHT" and screenX > (sw * 0.62) then
				return "ANCHOR_LEFT"
			elseif pref == "ANCHOR_LEFT" and screenX < (sw * 0.35) then
				return "ANCHOR_RIGHT"
			end
		end
	end
	return pref
end
UI.GetSmartAnchor = GetSmartAnchor

local function ShowHKTooltip(anchorFrame, anchorDir)
	if not GameTooltip then return end
	local db = NS:EnsureDB()
	local st = NS:ComputeStats()
	local L = NS.L
	local theme = NS:GetTheme()

	GameTooltip:SetOwner(anchorFrame, GetSmartAnchor(anchorFrame, anchorDir or "ANCHOR_TOP"))
	GameTooltip:ClearLines()
	GameTooltip:AddLine(L.HK_TITLE, theme.glow[1], theme.glow[2], theme.glow[3])
	GameTooltip:AddDoubleLine(L.HK_LIFETIME, NS.FormatNumber(st.hkLifetime), 0.85, 0.85, 0.85, 1.0, 0.86, 0.30)
	GameTooltip:AddDoubleLine(L.HK_TODAY, NS.FormatNumber(st.hkToday), 0.8, 0.8, 0.8, 0.45, 0.90, 1.0)
	GameTooltip:AddDoubleLine(L.HK_YESTERDAY, NS.FormatNumber(st.hkYesterday), 0.8, 0.8, 0.8, 0.92, 0.92, 0.95)
	GameTooltip:AddDoubleLine(L.HK_WEEK, NS.FormatNumber(st.hkWeek), 0.8, 0.8, 0.8, 0.45, 0.92, 0.58)
	GameTooltip:AddDoubleLine(L.HK_LAST_WEEK, NS.FormatNumber(st.hkLastWeek), 0.8, 0.8, 0.8, 0.84, 0.86, 0.92)

	GameTooltip:AddLine(" ")
	local maxRankStr = (st.highestRankNumber or 0) > 0
		and string.format("R%d %s", st.highestRankNumber, (st.highestRankName ~= "" and st.highestRankName) or (db.rankName or ""))
		or L.NO_RANK_TAG
	GameTooltip:AddDoubleLine(L.HIGHEST_RANK, maxRankStr, 0.8, 0.8, 0.8, 1.0, 0.84, 0.28)
	GameTooltip:AddDoubleLine(L.CAREER_BGS, string.format("%d%s - %d%s (%.0f%%)", st.wins, L.W_SHORT, st.losses, L.L_SHORT, st.wrPct), 0.8, 0.8, 0.8, 0.95, 0.95, 0.95)
	local pShort = L.PTS_SHORT or "p"
	if ((st.todayWins or 0) + (st.todayLosses or 0)) > 0 then
		GameTooltip:AddDoubleLine("  " .. L.HK_TODAY, string.format("%d%s-%d%s (+%s%s)", st.todayWins, L.W_SHORT, st.todayLosses, L.L_SHORT, NS.FormatNumber(st.todayPts or 0), pShort), 0.72, 0.76, 0.84, 0.45, 0.90, 1.0)
	end
	if ((st.weekWins or 0) + (st.weekLosses or 0)) > 0 then
		GameTooltip:AddDoubleLine("  " .. L.HK_WEEK, string.format("%d%s-%d%s (+%s%s)", st.weekWins, L.W_SHORT, st.weekLosses, L.L_SHORT, NS.FormatNumber(st.weekPts or 0), pShort), 0.72, 0.76, 0.84, 0.45, 0.92, 0.58)
	end
	if (st.totalPlaySec or 0) > 0 then
		GameTooltip:AddDoubleLine(L.CAREER_PLAYTIME, string.format("%s (%d%s)", NS.FormatHours(st.totalPlaySec / 3600), st.activeDays or 0, L.DAY_SHORT or "d"), 0.8, 0.8, 0.8, 0.65, 0.85, 1.0)
	end
	if (st.capInc or 0) > 0 then
		GameTooltip:AddDoubleLine(L.CAREER_CAP_INC, "+" .. NS.FormatNumber(st.capInc) .. " " .. (L.PTS_UNIT or "pts"), 0.8, 0.8, 0.8, 0.40, 0.92, 0.55)
	end
	if (st.avIgnored or 0) > 0 then
		GameTooltip:AddLine(string.format(L.AV_IGNORED_FMT, tostring(st.avIgnored)), 0.65, 0.65, 0.68)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.TT_CLICK_STATS, 0.55, 0.82, 1.0)
	GameTooltip:Show()
end
UI.ShowHKTooltip = ShowHKTooltip

local function ShowWeeklyTooltip(cardFrame)
	if not GameTooltip then return end
	local db = NS:EnsureDB()
	local L = NS.L
	local w = NS:GetWeeklySummary()
	local theme = NS:GetTheme()

	GameTooltip:SetOwner(cardFrame, GetSmartAnchor(cardFrame, "ANCHOR_RIGHT"))
	GameTooltip:ClearLines()
	GameTooltip:AddLine(L.WEEKLY_TT_TITLE, theme.glow[1], theme.glow[2], theme.glow[3])
	GameTooltip:AddDoubleLine(L.WEEKLY_TT_RESET, NS.FormatResetCountdown(w.secUntilReset), 0.8, 0.8, 0.8, 0.45, 0.85, 1)
	GameTooltip:AddDoubleLine(L.WEEKLY_TT_STATE, string.format("%d / %d", w.completed, w.target), 0.8, 0.8, 0.8, 1, 1, 1)

	local pShort = L.PTS_SHORT or "p"
	if #(w.activeList or {}) > 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.WEEKLY_TT_ACTIVE, 0.45, 0.88, 1.0)
		for i = 1, #w.activeList do
			local q = w.activeList[i]
			local ptsTag = string.format(" (+%s%s%s)", NS.FormatNumber(q.pts or NS.QUEST_PTS), pShort, q.verified and "" or "*")
			local tag = (q.ready and ("|cff44ee66" .. L.WEEKLY_TT_READY_TAG .. "|r") or ("|cffffcc33" .. (q.progress or L.WEEKLY_TT_PROG_TAG) .. "|r")) .. ptsTag
			GameTooltip:AddDoubleLine("  " .. tostring(q.title), tag, 0.92, 0.92, 0.92, 1, 1, 1)
		end
	end

	if #(w.completedList or {}) > 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.WEEKLY_TT_COMPLETED, 0.35, 0.92, 0.55)
		for i = 1, #w.completedList do
			local c = w.completedList[i]
			GameTooltip:AddLine(string.format("  [OK] %s (+%s%s)", tostring(c.title), NS.FormatNumber(c.pts or NS.QUEST_PTS), pShort), 0.85, 0.92, 0.85)
		end
	elseif (db.weeklyChatCompleted or 0) > 0 then
		GameTooltip:AddLine(L.WEEKLY_TT_CHAT_COMP .. tostring(db.weeklyChatCompleted), 0.35, 0.92, 0.55)
	end

	if w.unpicked > 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(string.format(L.WEEKLY_TT_UNPICKED, w.unpicked, w.unpickedPts or 0), 1.0, 0.72, 0.25)
		if #(w.unpickedList or {}) > 0 then
			for i = 1, #w.unpickedList do
				local u = w.unpickedList[i]
				GameTooltip:AddLine(string.format("  [!] %s (+%s%s)", tostring(u.title), NS.FormatNumber(u.pts or NS.QUEST_PTS), pShort), 0.95, 0.80, 0.45)
			end
		else
			for i = 1, #(w.unpickedTitles or {}) do
				GameTooltip:AddLine("  [!] " .. tostring(w.unpickedTitles[i]), 0.95, 0.80, 0.45)
			end
		end
	end

	if (w.oneTimeCount or 0) > 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(string.format(L.WEEKLY_TT_ONETIME, w.oneTimeCount), 0.60, 0.62, 0.68)
		local oList = w.oneTimeList or {}
		local maxShow = math.min(#oList, 4)
		for i = 1, maxShow do
			GameTooltip:AddLine("  · " .. tostring(oList[i].title), 0.55, 0.57, 0.64)
		end
		if #oList > 4 then
			GameTooltip:AddLine("  ...", 0.55, 0.57, 0.64)
		end
	end

	if not db.autoQuests then
		GameTooltip:AddLine(string.format(L.WEEKLY_TT_MANUAL, tostring(db.pendingQuests or 0)), 0.45, 0.82, 1.0)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.WEEKLY_TT_CLICK, 0.55, 0.82, 1.0)
	GameTooltip:Show()
end
UI.ShowWeeklyTooltip = ShowWeeklyTooltip

local function ShowProgressTooltip(barHolder, kind)
	if not GameTooltip then return end
	local db = NS:EnsureDB()
	local L = NS.L
	local st = NS:ComputeStats()
	local theme = NS:GetTheme()
	local w = st.weekly

	GameTooltip:SetOwner(barHolder, GetSmartAnchor(barHolder, "ANCHOR_RIGHT"))
	GameTooltip:ClearLines()
	if kind == "rank" then
		local rankTitle = (db.rankNumber or 0) > 0 and string.format(L.RANK_FMT, db.rankNumber, db.rankName or "") or L.RANK_UNKNOWN
		GameTooltip:AddLine(L.NEXT_RANK, 0.98, 0.82, 0.28)
		GameTooltip:AddDoubleLine(L.TT_CUR, rankTitle, 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(L.TT_PTS, string.format("%s / %s (%s %s)", NS.FormatNumber(st.rankCur), NS.FormatNumber(st.rankMax), L.TT_MISSING, NS.FormatNumber(st.nextRank.raw)), 0.8, 0.8, 0.8, 1, 0.88, 0.45)
		if (db.rankNumber or 0) < 14 and not st.isR14 and st.nextRankCumEnd then
			GameTooltip:AddDoubleLine(L.TT_NEXT_CUM, string.format("R%d: %s (%s)", (db.rankNumber or 0) + 1, NS.FormatNumber(st.nextRankCumEnd), string.format(L.WEEK_NUM_SHORT, st.nextRankWeek or 1)), 0.8, 0.8, 0.8, 0.72, 0.88, 1.0)
		end
		GameTooltip:AddDoubleLine(L.TT_EST, FormatGoalEstimate(st.nextRank, false, L.DONE), 0.8, 0.8, 0.8, 0.45, 0.90, 1.0)
	elseif kind == "cap" then
		GameTooltip:AddLine(L.WEEKLY_CAP, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddDoubleLine(L.TT_PROGRESS, string.format("%s / %s (%s %s)", NS.FormatNumber(st.totalPts), NS.FormatNumber(st.weeklyCap), L.TT_MISSING, NS.FormatNumber(st.cap.raw)), 0.8, 0.8, 0.8, 1, 1, 1)
		if st.seasonWeek and st.seasonWeeksTotal then
			GameTooltip:AddDoubleLine(L.TT_SEASON_WEEK, string.format(L.SEASON_WEEK_FMT, st.seasonWeek, st.seasonWeeksTotal), 0.8, 0.8, 0.8, 1.0, 0.86, 0.34)
		end
		if (st.capRankCeiling or 0) > 0 then
			GameTooltip:AddDoubleLine(L.TT_CAP_CEILING, string.format("R%d", st.capRankCeiling), 0.8, 0.8, 0.8, 0.72, 0.88, 1.0)
		end
		if st.nextCapTarget and st.nextCapTarget > st.weeklyCap then
			GameTooltip:AddDoubleLine(L.TT_NEXT_CAP, NS.FormatNumber(st.nextCapTarget), 0.8, 0.8, 0.8, 0.58, 0.90, 0.68)
		end
		if st.capInc > 0 then
			GameTooltip:AddDoubleLine(L.TT_CAP_INC, "+" .. NS.FormatNumber(st.capInc) .. " " .. (L.PTS_UNIT or "pts"), 0.8, 0.8, 0.8, 0.40, 0.92, 0.55)
		end
		if st.questBonus > 0 then
			GameTooltip:AddDoubleLine(L.TT_WEEKLY_BONUS, string.format("-%s %s (%d %s)", NS.FormatNumber(st.questBonus), L.PTS_UNIT or "pts", st.effectiveQuests, L.QUESTS_SHORT), 0.8, 0.8, 0.8, 1, 0.82, 0.30)
		end
		GameTooltip:AddDoubleLine(L.TT_NET_REM, FormatGoalEstimate(st.cap, true, L.CAPPED_LABEL or L.DONE), 0.8, 0.8, 0.8, 0.45, 0.90, 1.0)
		if st.cap.net > 0 and (w.secUntilReset or 0) > 3600 then
			local reqH = st.cap.hours / (w.secUntilReset / 86400)
			local pr, pg, pb = 0.35, 0.92, 0.55
			if reqH > st.hoursPerDay * 1.5 then
				pr, pg, pb = 1.0, 0.42, 0.35
			elseif reqH > st.hoursPerDay then
				pr, pg, pb = 1.0, 0.80, 0.25
			end
			GameTooltip:AddDoubleLine(L.TT_CAP_PACE_NEED, string.format("%.1fh/%s", reqH, L.DAY_SHORT or "d"), 0.8, 0.8, 0.8, pr, pg, pb)
		end
		GameTooltip:AddDoubleLine(L.WEEKLY_TT_RESET, NS.FormatResetCountdown(w.secUntilReset), 0.8, 0.8, 0.8, 0.72, 0.82, 0.96)
	else
		GameTooltip:AddLine(L.R14_GOAL, 1, 0.82, 0.25)
		GameTooltip:AddDoubleLine(L.TT_TOTAL_ACC, string.format("%s / %s (%.1f%%)", NS.FormatNumber(st.totalPts), NS.FormatNumber(st.r14Target), (st.totalPts * 100 / st.r14Target)), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(L.TT_MISSING, string.format(L.TT_NET_FMT, NS.FormatNumber(st.r14.raw), NS.FormatNumber(st.r14.net)), 0.8, 0.8, 0.8, 1, 0.88, 0.45)
		GameTooltip:AddDoubleLine(L.TT_EST, FormatGoalEstimate(st.r14, true, L.DONE), 0.8, 0.8, 0.8, 0.45, 0.90, 1.0)
		if st.weeksToR14Cap and st.r14.net > 0 then
			GameTooltip:AddDoubleLine(L.TT_R14_UNLOCK, string.format("~%d (%s)", st.weeksToR14Cap, string.format(L.CAP_INC_SHORT, NS.FormatNumber(st.capInc))), 0.8, 0.8, 0.8, 0.45, 0.92, 0.58)
		end
	end
	GameTooltip:Show()
end
UI.ShowProgressTooltip = ShowProgressTooltip

local function ShowStatusTooltip(pill)
	if not GameTooltip then return end
	local L = NS.L
	local st = NS:ComputeStats()
	local info = NS.GetLiveTimerInfo and NS:GetLiveTimerInfo() or { queuesList = {} }
	local ses = NS.session or {}

	GameTooltip:SetOwner(pill, GetSmartAnchor(pill, "ANCHOR_RIGHT"))
	GameTooltip:ClearLines()
	GameTooltip:AddLine(L.TT_TELEMETRY, 0.40, 0.85, 1.0)

	local list = info.queuesList or {}
	if #list > 0 then
		for i = 1, #list do
			local q = list[i]
			local tag = (q.state == "active" and ("|cffff6655" .. L.TT_IN_BG .. "|r"))
				or (q.state == "confirm" and ("|cffffd100" .. L.TT_POP_READY .. "|r"))
				or ("|cff55ccff" .. L.TT_IN_QUEUE .. "|r")
			GameTooltip:AddDoubleLine("  " .. tostring(q.mapName), tag .. " · " .. NS.FormatMMSS(q.elapsed), 0.92, 0.92, 0.92, 1, 1, 1)
		end
	else
		GameTooltip:AddLine("  " .. L.IDLE_STATUS, 0.65, 0.68, 0.72)
	end

	GameTooltip:AddLine(" ")
	local streak = ses.streak or 0
	local streakStr = (streak > 0 and ("|cff44ee66" .. string.format(L.STREAK_WIN_FMT, streak) .. "|r"))
		or (streak < 0 and ("|cffff5555" .. string.format(L.STREAK_LOSS_FMT, math.abs(streak)) .. "|r"))
		or "-"
	local pShort = L.PTS_SHORT or "p"
	GameTooltip:AddDoubleLine(L.TT_CUR_SESSION, string.format("%d%s-%d%s (+%s%s)", ses.wins or 0, L.W_SHORT, ses.losses or 0, L.L_SHORT, NS.FormatNumber(ses.pts or 0), pShort), 0.8, 0.8, 0.8, 1, 1, 1)
	if ((st.todayWins or 0) + (st.todayLosses or 0)) > 0 then
		local tTime = ((st.todayPlaySec or 0) >= 60) and (" · " .. NS.FormatHours(st.todayPlaySec / 3600)) or ""
		GameTooltip:AddDoubleLine(L.HK_TODAY, string.format("%d%s-%d%s (+%s%s)%s", st.todayWins, L.W_SHORT, st.todayLosses, L.L_SHORT, NS.FormatNumber(st.todayPts or 0), pShort, tTime), 0.8, 0.8, 0.8, 0.45, 0.90, 1.0)
	end
	if ((st.weekWins or 0) + (st.weekLosses or 0)) > 0 then
		GameTooltip:AddDoubleLine(L.HK_WEEK, string.format("%d%s-%d%s (+%s%s)", st.weekWins, L.W_SHORT, st.weekLosses, L.L_SHORT, NS.FormatNumber(st.weekPts or 0), pShort), 0.8, 0.8, 0.8, 0.45, 0.92, 0.58)
	end
	GameTooltip:AddDoubleLine(L.TT_STREAK_PACE, string.format("%s · %s", streakStr, st.sessionPtsPerHour and string.format("%.0f/h", st.sessionPtsPerHour) or L.NO_DATA_TAG), 0.8, 0.8, 0.8, 1, 1, 1)
	GameTooltip:AddDoubleLine(L.TT_AVERAGES, string.format("%s %.1fm · %s %.1fm", L.QUEUE, st.queueMin, L.MATCH, st.matchMin), 0.8, 0.8, 0.8, 0.78, 0.88, 1.0)
	if pill and pill == ui.statusPill then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.TT_STATUS_CLICK_HINT, 0.55, 0.82, 1.0)
	end
	GameTooltip:Show()
end
UI.ShowStatusTooltip = ShowStatusTooltip

local function ShowKPITooltip(card, kind)
	if not GameTooltip then return end
	local db = NS:EnsureDB()
	local L = NS.L
	local st = NS:ComputeStats()
	local theme = NS:GetTheme()

	GameTooltip:SetOwner(card, GetSmartAnchor(card, "ANCHOR_RIGHT"))
	GameTooltip:ClearLines()
	if kind == "wr" then
		GameTooltip:AddLine(L.TT_WR_TITLE, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddDoubleLine(L.TT_GLOBAL, string.format("%.1f%% (%d%s - %d%s)", st.wrPct, st.wins, L.W_SHORT, st.losses, L.L_SHORT), 0.8, 0.8, 0.8, 1, 1, 1)
		for mapName, ms in pairs(st.byMap or {}) do
			local mwr = (ms.total > 0) and (ms.wins * 100 / ms.total) or 0
			GameTooltip:AddDoubleLine("  " .. mapName, string.format("%d%s-%d%s (%.0f%%)", ms.wins, L.W_SHORT, ms.losses, L.L_SHORT, mwr), 0.78, 0.82, 0.88, 0.92, 0.92, 0.92)
		end
		GameTooltip:AddLine(" "); GameTooltip:AddLine(L.TT_CLICK_HISTORY, 0.55, 0.82, 1.0)
	elseif kind == "time" then
		GameTooltip:AddLine(L.TT_TIME_TITLE, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddDoubleLine(L.TT_AVG_QUEUE, string.format("%.1f m (%d %s)", st.queueMin, st.queueSamples or 0, L.TT_SAMPLES), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(L.TT_AVG_MATCH, string.format("%.1f m (%d %s)", st.matchMin, st.totalMatches or 0, L.BG_SHORT), 0.8, 0.8, 0.8, 1, 1, 1)
		for mapName, ms in pairs(st.byMap or {}) do
			if (ms.avgMatchSec or 0) > 0 then
				GameTooltip:AddDoubleLine("  " .. mapName, NS.FormatMMSS(ms.avgMatchSec), 0.78, 0.82, 0.88, 0.9, 0.9, 0.9)
			end
		end
		GameTooltip:AddLine(" "); GameTooltip:AddLine(L.TT_CLICK_SETTINGS, 0.55, 0.82, 1.0)
	elseif kind == "rate" then
		local ptsUnit = L.PTS_UNIT or "pts"
		GameTooltip:AddLine(L.TT_PERF_TITLE, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddDoubleLine(L.TT_AVG_BG, string.format("%.1f %s", st.avgPts, ptsUnit), 0.8, 0.8, 0.8, 1, 0.88, 0.45)
		GameTooltip:AddDoubleLine(L.TT_HIST_PACE, string.format("%.0f %s/h", st.ptsPerHour, ptsUnit), 0.8, 0.8, 0.8, 0.45, 0.92, 0.60)
		if st.sessionPtsPerHour then
			GameTooltip:AddDoubleLine(L.TT_SES_PACE, string.format("%.0f %s/h", st.sessionPtsPerHour, ptsUnit), 0.8, 0.8, 0.8, 0.45, 0.85, 1.0)
		end
	elseif kind == "mode" then
		GameTooltip:AddLine(L.TT_MODE_TITLE, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddDoubleLine(L.TT_PTS_WL, string.format("+%d / +%d", st.ptsWin, st.ptsLoss), 0.8, 0.8, 0.8, 1, 0.88, 0.40)
		local bonusBG = NS.GetActiveBonusBGName and NS:GetActiveBonusBGName() or nil
		if bonusBG and bonusBG ~= "" then
			GameTooltip:AddDoubleLine(L.TT_BONUS_BG_LABEL, bonusBG, 0.8, 0.8, 0.8, 1.0, 0.84, 0.28)
		end
		GameTooltip:AddDoubleLine(L.TT_MODE_DETECT, db.autoMode and L.AUTO_TAG or L.MANUAL_TAG, 0.8, 0.8, 0.8, 0.45, 0.92, 0.58)
		GameTooltip:AddDoubleLine(L.HOURS_DAY .. ":", string.format("%.1fh/%s (%s)", st.hoursPerDay, L.DAY_SHORT or "d", st.usingAutoHours and L.MEASURED_TAG or L.MANUAL_TAG), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddLine(" "); GameTooltip:AddLine(L.TT_MODE_CLICK, 0.55, 0.82, 1.0)
	end
	GameTooltip:Show()
end

local function FormatSettingSourceTag(L, isAuto, hasReal)
	if not isAuto then return "|cff55b5ff" .. L.MANUAL_TAG .. "|r" end
	if hasReal then return "|cff44ee66" .. L.MEASURED_TAG .. "|r" end
	return "|cffffcc33" .. (L.TT_FALLBACK_TAG or L.BASE_TAG) .. "|r"
end

local function ShowSettingStepperTooltip(anchorFrame, kind)
	if not GameTooltip then return end
	local db = NS:EnsureDB()
	local L = NS.L
	local st = NS:ComputeStats()
	local theme = NS:GetTheme()

	GameTooltip:SetOwner(anchorFrame, GetSmartAnchor(anchorFrame, "ANCHOR_RIGHT"))
	GameTooltip:ClearLines()
	if kind == "wr" then
		GameTooltip:AddLine(L.WINRATE, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddDoubleLine(L.TT_ACTIVE_SOURCE, FormatSettingSourceTag(L, st.autoWR, st.hasRealWR) .. string.format(" (%.0f%%)", st.wrPct), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(L.TT_MEASURED_VAL, st.realWR and string.format("%.1f%% (%d%s-%d%s)", st.realWR * 100, st.wins, L.W_SHORT, st.losses, L.L_SHORT) or L.NO_DATA_TAG, 0.8, 0.8, 0.8, 0.88, 0.92, 0.98)
	elseif kind == "queue" then
		GameTooltip:AddLine(L.QUEUE, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddDoubleLine(L.TT_ACTIVE_SOURCE, FormatSettingSourceTag(L, st.autoQueue, st.hasRealQueue) .. " (" .. NS.FormatMin(st.queueMin) .. ")", 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(L.TT_MEASURED_VAL, st.realQueueMin and string.format("%.1fm (%d %s)", st.realQueueMin, st.queueSamples or 0, L.TT_SAMPLES) or L.NO_DATA_TAG, 0.8, 0.8, 0.8, 0.88, 0.92, 0.98)
	elseif kind == "match" then
		GameTooltip:AddLine(L.MATCH, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddDoubleLine(L.TT_ACTIVE_SOURCE, FormatSettingSourceTag(L, st.autoMatch, st.hasRealMatch) .. " (" .. NS.FormatMin(st.matchMin) .. ")", 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(L.TT_MEASURED_VAL, st.realMatchMin and string.format("%.1fm (%d %s)", st.realMatchMin, st.totalMatches or 0, L.BG_SHORT) or L.NO_DATA_TAG, 0.8, 0.8, 0.8, 0.88, 0.92, 0.98)
	elseif kind == "hours" then
		GameTooltip:AddLine(L.HOURS_DAY, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddDoubleLine(L.TT_ACTIVE_SOURCE, FormatSettingSourceTag(L, db.autoHours ~= false, st.usingAutoHours) .. string.format(" (%.1fh/%s)", st.hoursPerDay, L.DAY_SHORT or "d"), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(L.TT_MEASURED_VAL, st.realHoursPerDay and string.format("%.1fh/%s (%s / %d%s)", st.realHoursPerDay, L.DAY_SHORT or "d", NS.FormatHours((st.totalPlaySec or 0) / 3600), st.paceDays or st.activeDays or 0, L.DAY_SHORT or "d") or L.NO_DATA_TAG, 0.8, 0.8, 0.8, 0.88, 0.92, 0.98)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.TT_SET_STEP_HINT, 0.55, 0.82, 1.0, true)
	GameTooltip:Show()
end

-- Constructores modulares por pestaña (mantiene bajo el limite de locales/upvalues)
local function BuildOverviewTab(parent, theme, db)
	local L = NS.L
	local ac, bd, gl, fc = theme.accent, theme.border, theme.glow, theme.factionColor

	local statusPill = CreateFrame("Frame", nil, parent)
	statusPill:SetPoint("TOPLEFT", 12, -2)
	statusPill:SetPoint("TOPRIGHT", -12, -2)
	statusPill:SetHeight(22)
	statusPill:EnableMouse(true)
	ApplyCardBackdrop(statusPill, { 0.08, 0.085, 0.12, 0.94 }, { 0.04, 0.045, 0.07, 0.96 }, bd, 0.58)
	statusPill:SetScript("OnEnter", function(p) ShowStatusTooltip(p) end)
	statusPill:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	statusPill:SetScript("OnMouseUp", function(p, btn)
		if btn == "RightButton" then
			NS.session = { wins = 0, losses = 0, pts = 0, playSec = 0, streak = 0 }
			lastSessionKey = nil
			NS:RefreshUI()
			NS.Print(NS.L.SESSION_CLEARED)
			if GameTooltip and GameTooltip:IsOwned(p) then
				ShowStatusTooltip(p)
			end
		else
			db.activeTab = "history"
			NS:RefreshUI()
		end
	end)
	AttachHoverHighlight(statusPill, theme.glow[1], theme.glow[2], theme.glow[3], 0.08)

	local statusDotBg = statusPill:CreateTexture(nil, "OVERLAY", nil, 1)
	statusDotBg:SetSize(9, 9)
	statusDotBg:SetPoint("LEFT", 6, 0)
	SetSolidColor(statusDotBg, 0, 0, 0, 0.78)

	local statusDot = statusPill:CreateTexture(nil, "OVERLAY", nil, 2)
	statusDot:SetSize(7, 7)
	statusDot:SetPoint("CENTER", statusDotBg, "CENTER", 0, 0)
	SetSolidColor(statusDot, 0.45, 0.48, 0.52, 1)

	local sessionText = MakeText(statusPill, "GameFontHighlightSmall", "RIGHT")
	sessionText:SetPoint("RIGHT", -7, 0)
	sessionText:SetWidth(108)
	sessionText:SetTextColor(0.86, 0.88, 0.92)
	sessionText:SetText(string.format("0%s-0%s (+0%s)", L.W_SHORT, L.L_SHORT, L.PTS_SHORT or "p"))

	local statusText = MakeText(statusPill, "GameFontHighlightSmall", "LEFT")
	statusText:SetPoint("LEFT", statusDot, "RIGHT", 6, 0)
	statusText:SetPoint("RIGHT", sessionText, "LEFT", -6, 0)
	statusText:SetText(L.IDLE_STATUS)

	local barRank = MakeProgressBar(parent, -28, L.NEXT_RANK, 0.92, 0.66, 0.16, theme, false, false)
	local barCap  = MakeProgressBar(parent, -58, L.WEEKLY_CAP, ac[1], ac[2], ac[3], theme, true, false)
	local barR14  = MakeProgressBar(parent, -88, L.R14_GOAL, fc[1], fc[2], fc[3], theme, true, false)
	for barKey, barHolder in pairs({ rank = barRank, cap = barCap, r14 = barR14 }) do
		barHolder:EnableMouse(true)
		barHolder:SetScript("OnEnter", function(bh) ShowProgressTooltip(bh, barKey) end)
		barHolder:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		barHolder:SetScript("OnMouseUp", function()
			if barKey == "rank" and IsShiftKeyDown and IsShiftKeyDown() and NS.PrintRankTable then
				NS:PrintRankTable()
			else
				db.activeTab = "settings"
				NS:RefreshUI()
			end
		end)
		AttachHoverHighlight(barHolder, 1.0, 0.92, 0.65, 0.06)
	end

	local weeklyCard = CreateFrame("Frame", nil, parent)
	weeklyCard:SetPoint("TOPLEFT", 12, -120)
	weeklyCard:SetPoint("TOPRIGHT", -12, -120)
	weeklyCard:SetHeight(26)
	weeklyCard:EnableMouse(true)
	ApplyCardBackdrop(weeklyCard, { 0.08, 0.085, 0.12, 0.95 }, { 0.045, 0.045, 0.07, 0.97 }, bd, 0.72)
	weeklyCard:SetScript("OnEnter", function(c) ShowWeeklyTooltip(c) end)
	weeklyCard:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	weeklyCard:SetScript("OnMouseUp", function()
		if NS.ScanWeeklyPvPQuests then
			NS:ScanWeeklyPvPQuests()
		elseif NS.RefreshUI then
			NS:RefreshUI()
		end
		local w = NS:GetWeeklySummary()
		NS.Print(string.format(NS.L.WEEKLY_PRINT_FMT,
			w.completed, w.target, w.ready, w.inProgress, w.unpicked))
	end)
	AttachHoverHighlight(weeklyCard, 1.0, 0.88, 0.38, 0.08)

	local weeklyStripe = weeklyCard:CreateTexture(nil, "ARTWORK", nil, 2)
	weeklyStripe:SetPoint("TOPLEFT", 1, -1)
	weeklyStripe:SetPoint("BOTTOMLEFT", 1, 1)
	weeklyStripe:SetWidth(3)
	SetSolidColor(weeklyStripe, ac[1], ac[2], ac[3], 1)

	local weeklyBadge = MakeText(weeklyCard, "GameFontNormalSmall", "RIGHT")
	weeklyBadge:SetPoint("RIGHT", -8, 0)
	weeklyBadge:SetWidth(68)

	local weeklyText = MakeText(weeklyCard, "GameFontHighlightSmall", "LEFT")
	weeklyText:SetPoint("LEFT", 10, 0)
	weeklyText:SetPoint("RIGHT", weeklyBadge, "LEFT", -6, 0)

	local kpiW = 174
	local kpiWR   = MakeKPICard(parent, 12,            -151, kpiW, L.KPI_WR,       theme, 56)
	local kpiTime = MakeKPICard(parent, 12 + kpiW + 4, -151, kpiW, L.KPI_QUEUE_BG, theme, 68)
	local kpiRate = MakeKPICard(parent, 12,            -179, kpiW, L.KPI_PACE,     theme, 52)
	local kpiMode = MakeKPICard(parent, 12 + kpiW + 4, -179, kpiW, L.KPI_MODE,     theme, 50)
	for kpiKind, kpiCard in pairs({ wr = kpiWR, time = kpiTime, rate = kpiRate, mode = kpiMode }) do
		kpiCard:EnableMouse(true)
		kpiCard:SetScript("OnEnter", function(kc) ShowKPITooltip(kc, kpiKind) end)
		kpiCard:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		AttachHoverHighlight(kpiCard, theme.glow[1], theme.glow[2], theme.glow[3], 0.10)
	end
	kpiWR:SetScript("OnMouseUp", function()
		db.activeTab = "history"
		NS:RefreshUI()
	end)
	kpiTime:SetScript("OnMouseUp", function()
		db.activeTab = "settings"
		NS:RefreshUI()
	end)
	kpiRate:SetScript("OnMouseUp", function(_, btn)
		db.activeTab = (btn == "RightButton") and "history" or "settings"
		NS:RefreshUI()
	end)
	kpiMode:SetScript("OnMouseUp", function(_, btn)
		if btn == "RightButton" then
			NS:RestoreAutoMode()
			NS.Print(NS.L.AUTO_OK)
		else
			db.autoMode = false
			db.bonusMode = not db.bonusMode
			NS:RefreshUI()
		end
	end)

	-- Tira visible de Muertes con Honor Totales y Carrera (clic -> Historial)
	local hkStrip = CreateFrame("Frame", nil, parent)
	hkStrip:SetPoint("TOPLEFT", 12, -208)
	hkStrip:SetPoint("TOPRIGHT", -12, -208)
	hkStrip:SetHeight(24)
	hkStrip:EnableMouse(true)
	ApplyCardBackdrop(hkStrip, { 0.085, 0.075, 0.105, 0.95 }, { 0.045, 0.040, 0.065, 0.97 }, { 0.72, 0.56, 0.24 }, 0.72)
	hkStrip:SetScript("OnEnter", function(s) ShowHKTooltip(s, "ANCHOR_RIGHT") end)
	hkStrip:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	hkStrip:SetScript("OnMouseUp", function()
		db.activeTab = "history"
		NS:RefreshUI()
	end)
	AttachHoverHighlight(hkStrip, 1.0, 0.86, 0.34, 0.09)

	local hkStripDotBg = hkStrip:CreateTexture(nil, "OVERLAY", nil, 1)
	hkStripDotBg:SetSize(8, 8)
	hkStripDotBg:SetPoint("LEFT", 6, 0)
	SetSolidColor(hkStripDotBg, 0, 0, 0, 0.78)

	local hkStripDot = hkStrip:CreateTexture(nil, "OVERLAY", nil, 2)
	hkStripDot:SetSize(6, 6)
	hkStripDot:SetPoint("CENTER", hkStripDotBg, "CENTER", 0, 0)
	SetSolidColor(hkStripDot, 0.96, 0.78, 0.28, 1)

	local hkStripRight = MakeText(hkStrip, "GameFontHighlightSmall", "RIGHT")
	hkStripRight:SetPoint("RIGHT", -8, 0)
	hkStripRight:SetWidth(86)
	hkStripRight:SetTextColor(1.0, 0.86, 0.34)

	local hkStripLeft = MakeText(hkStrip, "GameFontHighlightSmall", "LEFT")
	hkStripLeft:SetPoint("LEFT", hkStripDotBg, "RIGHT", 5, 0)
	hkStripLeft:SetPoint("RIGHT", hkStripRight, "LEFT", -6, 0)
	hkStripLeft:SetTextColor(0.92, 0.94, 0.98)

	local estBox = CreateFrame("Frame", nil, parent)
	estBox:SetPoint("TOPLEFT", 12, -236)
	estBox:SetPoint("TOPRIGHT", -12, -236)
	estBox:SetHeight(78)
	ApplyCardBackdrop(estBox, { 0.08, 0.075, 0.115, 0.95 }, { 0.04, 0.035, 0.06, 0.98 }, bd, 0.88)
	AddCornerAccents(estBox, 0.80, 0.64, 0.26, 0.65, 5)

	local estStripe = estBox:CreateTexture(nil, "ARTWORK", nil, 2)
	estStripe:SetPoint("TOPLEFT", 1, -1)
	estStripe:SetPoint("BOTTOMLEFT", 1, 1)
	estStripe:SetWidth(3)
	ApplyGradient(estStripe, "VERTICAL", ac[1], ac[2], ac[3], 0.95, gl[1], gl[2], gl[3], 0.95)

	local estRank = MakeEstimateRow(estBox, -6,  L.EST_RANK)
	local estCap  = MakeEstimateRow(estBox, -23, L.EST_CAP)
	local estR14  = MakeEstimateRow(estBox, -40, L.EST_R14)
	for _, divY in ipairs({ -22, -39, -55 }) do
		local div = estBox:CreateTexture(nil, "ARTWORK", nil, 1)
		div:SetPoint("TOPLEFT", 10, divY)
		div:SetPoint("TOPRIGHT", -8, divY)
		div:SetHeight(1)
		SetSolidColor(div, 1, 1, 1, 0.055)
	end
	for estKind, estRow in pairs({ rank = estRank, cap = estCap, r14 = estR14 }) do
		estRow:EnableMouse(true)
		AttachHoverHighlight(estRow, 1.0, 0.90, 0.50, 0.08)
		estRow:SetScript("OnEnter", function(er) ShowProgressTooltip(er, estKind) end)
		estRow:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		estRow:SetScript("OnMouseUp", function()
			db.activeTab = "settings"
			NS:RefreshUI()
		end)
	end

	local estFoot = MakeText(estBox, "GameFontHighlightSmall", "LEFT")
	estFoot:SetPoint("TOPLEFT", 10, -57)
	estFoot:SetPoint("TOPRIGHT", -8, -57)
	estFoot:SetTextColor(0.65, 0.72, 0.84)
	estFoot:SetText("")

	ui.statusPill = statusPill
	ui.statusDot = statusDot
	ui.statusPulse = MakePulseAnim(statusDot, 0.25, 1.0, 0.55)
	ui.statusText = statusText
	ui.sessionText = sessionText
	ui.barRank = barRank
	ui.barCap = barCap
	ui.barR14 = barR14
	ui.weeklyCard = weeklyCard
	ui.weeklyStripe = weeklyStripe
	ui.weeklyPulse = MakePulseAnim(weeklyStripe, 0.30, 1.0, 0.70)
	ui.weeklyText = weeklyText
	ui.weeklyBadge = weeklyBadge
	ui.kpiWR = kpiWR
	ui.kpiTime = kpiTime
	ui.kpiRate = kpiRate
	ui.kpiMode = kpiMode
	ui.hkStripLeft = hkStripLeft
	ui.hkStripRight = hkStripRight
	ui.estRank = estRank
	ui.estCap = estCap
	ui.estR14 = estR14
	ui.estFoot = estFoot
end

local function MakeStatCell(parent, xOff, yOff, w, lblText, valColor)
	local cell = CreateFrame("Frame", nil, parent)
	cell:SetPoint("TOPLEFT", xOff, yOff)
	cell:SetSize(w, 16)

	local lbl = MakeText(cell, "GameFontHighlightSmall", "LEFT")
	lbl:SetPoint("LEFT", 0, 0)
	lbl:SetWidth(math.floor(w * 0.60))
	lbl:SetText(lblText)
	lbl:SetTextColor(0.76, 0.80, 0.88)

	local val = MakeText(cell, "GameFontHighlightSmall", "RIGHT")
	val:SetPoint("RIGHT", 0, 0)
	val:SetPoint("LEFT", lbl, "RIGHT", 2, 0)
	val:SetText("-")
	if valColor then
		val:SetTextColor(valColor[1], valColor[2], valColor[3])
	end

	cell.label = lbl
	cell.value = val
	return cell
end

local function ShowMapTooltip(row)
	if not GameTooltip or not row or not row._mapStat then return end
	local ms = row._mapStat
	local L = NS.L
	local theme = NS:GetTheme()
	local mwr = (ms.total > 0) and (ms.wins * 100 / ms.total) or 0
	local ptsUnit = L.PTS_UNIT or "pts"

	GameTooltip:SetOwner(row, GetSmartAnchor(row, "ANCHOR_RIGHT"))
	GameTooltip:ClearLines()
	GameTooltip:AddLine(row._mapName or L.UNKNOWN_MAP, theme.glow[1], theme.glow[2], theme.glow[3])
	local bonusBG = NS.GetActiveBonusBGName and NS:GetActiveBonusBGName() or nil
	if bonusBG and bonusBG ~= "" and row._mapName and NS.NormalizeMapKey
		and NS.NormalizeMapKey(row._mapName) == NS.NormalizeMapKey(bonusBG) then
		GameTooltip:AddDoubleLine(L.TT_BONUS_BG_LABEL, L.MODE_BONUS, 0.8, 0.8, 0.8, 1.0, 0.84, 0.28)
	end
	GameTooltip:AddDoubleLine(L.TT_GLOBAL, string.format("%d%s - %d%s (%.1f%%)", ms.wins, L.W_SHORT, ms.losses, L.L_SHORT, mwr), 0.8, 0.8, 0.8, 1, 1, 1)
	GameTooltip:AddDoubleLine(L.TT_AVG_MATCH, NS.FormatMMSS(ms.avgMatchSec), 0.8, 0.8, 0.8, 0.92, 0.94, 0.98)
	local qStr = ((tonumber(ms.avgQueueSec) or 0) >= 5) and NS.FormatMMSS(ms.avgQueueSec) or "-"
	GameTooltip:AddDoubleLine(L.TT_AVG_QUEUE, qStr, 0.8, 0.8, 0.8, 0.45, 0.88, 1.0)
	GameTooltip:AddDoubleLine(L.TT_AVG_BG, string.format("%.1f %s", ms.avgPts or 0, ptsUnit), 0.8, 0.8, 0.8, 1, 0.88, 0.45)
	GameTooltip:AddDoubleLine(L.TT_MAP_TOTAL_PTS, string.format("+%s %s", NS.FormatNumber(ms.ptsSum or 0), ptsUnit), 0.8, 0.8, 0.8, 0.40, 0.92, 0.58)
	if (ms.bonusCnt or 0) > 0 then
		GameTooltip:AddDoubleLine(L.TT_MAP_BONUS_CNT, string.format("%d / %d", ms.bonusCnt, ms.total or 0), 0.8, 0.8, 0.8, 1.0, 0.84, 0.28)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.TT_MAP_FILTER_HINT, 0.55, 0.82, 1.0, true)
	GameTooltip:Show()
end

local function ShowMatchTooltip(row)
	if not GameTooltip or not row or not row._matchData then return end
	local h = row._matchData
	local L = NS.L
	local theme = NS:GetTheme()
	local isWin = h.win and true or false

	GameTooltip:SetOwner(row, GetSmartAnchor(row, "ANCHOR_RIGHT"))
	GameTooltip:ClearLines()
	local resTag = isWin and ("|cff44ee66" .. L.VICTORY .. "|r") or ("|cffff5555" .. L.DEFEAT .. "|r")
	GameTooltip:AddLine((h.map or L.UNKNOWN_MAP) .. " — " .. resTag, theme.glow[1], theme.glow[2], theme.glow[3])
	GameTooltip:AddDoubleLine(L.TT_MATCH_DATE, NS.FormatFullDateTime and NS.FormatFullDateTime(h.time) or "-", 0.8, 0.8, 0.8, 1, 1, 1)
	local bonusTag = h.bonus and L.MODE_BONUS_SHORT or L.MODE_NORMAL_SHORT
	GameTooltip:AddDoubleLine(L.TT_MATCH_REWARD, string.format("+%d %s (%s)", h.pts or 0, L.PTS_UNIT or "pts", bonusTag), 0.8, 0.8, 0.8, 1, 0.88, 0.40)
	local qStr = ((tonumber(h.queueSec) or 0) >= 5) and NS.FormatMMSS(h.queueSec) or "-"
	GameTooltip:AddDoubleLine(L.TT_MATCH_QUEUE, qStr, 0.8, 0.8, 0.8, 0.45, 0.88, 1.0)
	-- Tooltip de duracion / cola / fecha / scroll de historial
	GameTooltip:AddDoubleLine(L.TT_MATCH_DUR, NS.FormatMMSS(h.matchSec), 0.8, 0.8, 0.8, 0.92, 0.94, 0.98)
	GameTooltip:AddLine(" ")
	if #filteredMatchIndices > 5 then
		GameTooltip:AddLine(L.TT_SCROLL_HIST, 0.55, 0.82, 1.0)
	end
	GameTooltip:AddLine(L.TT_MATCH_TOGGLE_BONUS, 1.0, 0.86, 0.34)
	GameTooltip:AddLine(L.TT_MATCH_DELETE, 1.0, 0.56, 0.45)
	GameTooltip:Show()
end

local function BuildHistoryTab(parent, theme)
	local L = NS.L
	local bd, gl = theme.border, theme.glow

	-- Tarjeta de HK Totales y Estadisticas PvP de Carrera
	local statsCard = CreateFrame("Frame", nil, parent)
	statsCard:SetPoint("TOPLEFT", 12, -2)
	statsCard:SetPoint("TOPRIGHT", -12, -2)
	statsCard:SetHeight(66)
	statsCard:EnableMouse(true)
	ApplyCardBackdrop(statsCard, { 0.085, 0.075, 0.115, 0.95 }, { 0.04, 0.04, 0.068, 0.98 }, { 0.72, 0.56, 0.24 }, 0.80)
	AddCornerAccents(statsCard, 0.82, 0.66, 0.28, 0.75, 5)
	local statsCardTopTrim = statsCard:CreateTexture(nil, "ARTWORK", nil, 2)
	statsCardTopTrim:SetPoint("TOPLEFT", 1, -1)
	statsCardTopTrim:SetPoint("TOPRIGHT", -1, -1)
	statsCardTopTrim:SetHeight(2)
	ApplyGradient(statsCardTopTrim, "HORIZONTAL", theme.accent[1], theme.accent[2], theme.accent[3], 0.85, 0.96, 0.78, 0.28, 0.85)
	statsCard:SetScript("OnEnter", function(c) ShowHKTooltip(c, "ANCHOR_RIGHT") end)
	statsCard:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	AttachHoverHighlight(statsCard, 1.0, 0.88, 0.42, 0.07)

	local leftW, rightW = 168, 164
	ui.statHKLife = MakeStatCell(statsCard, 8,   -6,  leftW,  L.HK_LIFETIME, { 1.0, 0.86, 0.30 })
	ui.statHKDay  = MakeStatCell(statsCard, 180, -6,  rightW, L.TODAY_SHORT .. " / " .. L.YESTERDAY_SHORT .. ":", { 0.45, 0.90, 1.0 })
	ui.statHKWk   = MakeStatCell(statsCard, 8,   -25, leftW,  L.WEEK_SHORT .. " / " .. L.LAST_WEEK_SHORT .. ":", { 0.45, 0.92, 0.58 })
	ui.statMaxR   = MakeStatCell(statsCard, 180, -25, rightW, L.HIGHEST_RANK, { 0.98, 0.82, 0.28 })
	ui.statBGs    = MakeStatCell(statsCard, 8,   -44, leftW,  L.CAREER_BGS, { 0.95, 0.96, 0.98 })
	ui.statTime   = MakeStatCell(statsCard, 180, -44, rightW, L.CAREER_PLAYTIME, { 0.75, 0.86, 1.0 })

	local mapHdr = MakeText(parent, "GameFontNormalSmall", "LEFT")
	mapHdr:SetPoint("TOPLEFT", 14, -74)
	mapHdr:SetText(L.MAP_BREAKDOWN)
	mapHdr:SetTextColor(gl[1], gl[2], gl[3])
	ui.mapHdr = mapHdr

	local mapCount = MakeText(parent, "GameFontHighlightSmall", "RIGHT")
	mapCount:SetPoint("TOPRIGHT", -14, -74)
	mapCount:SetWidth(90)
	mapCount:SetTextColor(0.58, 0.72, 0.88)
	ui.mapCount = mapCount

	local function ScrollMaps(delta)
		local stCur = NS:ComputeStats()
		local nMaps = 0
		for _ in pairs(stCur.byMap or {}) do nMaps = nMaps + 1 end
		local maxM = math.max(0, nMaps - 3)
		local nextM = NS.Clamp(mapScroll - delta, 0, maxM)
		if nextM ~= mapScroll then
			mapScroll = nextM
			if RefreshHistoryTab then
				RefreshHistoryTab(stCur, NS:EnsureDB())
			end
		end
	end

	ui.mapRows = {}
	for i = 1, 3 do
		local row = CreateFrame("Frame", nil, parent)
		row:SetPoint("TOPLEFT", 12, -90 - (i - 1) * 21)
		row:SetPoint("TOPRIGHT", -12, -90 - (i - 1) * 21)
		row:SetHeight(19)
		row:EnableMouse(true)
		if row.EnableMouseWheel then
			row:EnableMouseWheel(true)
			row:SetScript("OnMouseWheel", function(_, delta) ScrollMaps(delta) end)
		end
		if (i % 2 == 0) then
			ApplyCardBackdrop(row, { 0.055, 0.060, 0.095, 0.92 }, { 0.032, 0.035, 0.058, 0.94 }, bd, 0.48)
		else
			ApplyCardBackdrop(row, { 0.075, 0.080, 0.115, 0.92 }, { 0.040, 0.045, 0.070, 0.94 }, bd, 0.55)
		end
		row:SetScript("OnEnter", function(r) ShowMapTooltip(r) end)
		row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		row:SetScript("OnMouseUp", function(r, mouseBtn)
			if mouseBtn == "RightButton" or historyMapFilter == r._mapName then
				historyMapFilter = nil
			elseif r._mapName then
				historyMapFilter = r._mapName
			end
			historyScroll = 0
			if RefreshHistoryTab then
				RefreshHistoryTab(NS:ComputeStats(), NS:EnsureDB())
			end
		end)
		AttachHoverHighlight(row, gl[1], gl[2], gl[3], 0.08)

		local name = MakeText(row, "GameFontHighlightSmall", "LEFT")
		name:SetPoint("LEFT", 7, 0)
		name:SetWidth(112)

		local bar = CreateFrame("StatusBar", nil, row)
		bar:SetPoint("LEFT", name, "RIGHT", 4, 0)
		bar:SetSize(56, 7)
		bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
		bar:SetMinMaxValues(0, 100)
		bar:SetValue(0)
		local bBg = bar:CreateTexture(nil, "BACKGROUND")
		bBg:SetAllPoints()
		SetSolidColor(bBg, 0.03, 0.03, 0.05, 0.95)
		local bGloss = bar:CreateTexture(nil, "ARTWORK", nil, 2)
		bGloss:SetPoint("TOPLEFT", 1, -1)
		bGloss:SetPoint("TOPRIGHT", -1, -1)
		bGloss:SetHeight(2)
		SetSolidColor(bGloss, 1, 1, 1, 0.14)
		for edgeIdx = 1, 4 do
			local eb = bar:CreateTexture(nil, "OVERLAY", nil, 2)
			SetSolidColor(eb, 0, 0, 0, 0.65)
			if edgeIdx == 1 then eb:SetPoint("TOPLEFT"); eb:SetPoint("TOPRIGHT"); eb:SetHeight(1)
			elseif edgeIdx == 2 then eb:SetPoint("BOTTOMLEFT"); eb:SetPoint("BOTTOMRIGHT"); eb:SetHeight(1)
			elseif edgeIdx == 3 then eb:SetPoint("TOPLEFT"); eb:SetPoint("BOTTOMLEFT"); eb:SetWidth(1)
			else eb:SetPoint("TOPRIGHT"); eb:SetPoint("BOTTOMRIGHT"); eb:SetWidth(1) end
		end

		local stat = MakeText(row, "GameFontHighlightSmall", "RIGHT")
		stat:SetPoint("RIGHT", -7, 0)
		stat:SetPoint("LEFT", bar, "RIGHT", 4, 0)

		local bonusStripe = row:CreateTexture(nil, "ARTWORK", nil, 2)
		bonusStripe:SetPoint("TOPRIGHT", -1, -1)
		bonusStripe:SetPoint("BOTTOMRIGHT", -1, 1)
		bonusStripe:SetWidth(2)
		SetSolidColor(bonusStripe, 1.0, 0.80, 0.22, 0.92)
		bonusStripe:Hide()

		row.bonusStripe = bonusStripe
		row.name = name
		row.bar = bar
		row.stat = stat
		row:Hide()
		ui.mapRows[i] = row
	end

	local matchHdr = MakeText(parent, "GameFontNormalSmall", "LEFT")
	matchHdr:SetPoint("TOPLEFT", 14, -158)
	matchHdr:SetText(L.RECENT_MATCHES)
	matchHdr:SetTextColor(gl[1], gl[2], gl[3])
	ui.matchHdr = matchHdr

	local matchCountBtn = CreateFrame("Button", nil, parent)
	matchCountBtn:SetPoint("TOPRIGHT", -12, -156)
	matchCountBtn:SetSize(96, 14)
	matchCountBtn:EnableMouse(false)
	AttachHoverHighlight(matchCountBtn, 1.0, 0.84, 0.28, 0.14)
	matchCountBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip or (not historyMapFilter and historyOutcomeFilter == "all") then return end
		local Lc = NS.L
		local outLbl = (historyOutcomeFilter == "win" and Lc.VICTORY)
			or (historyOutcomeFilter == "loss" and Lc.DEFEAT)
			or (historyOutcomeFilter == "bonus" and Lc.MODE_BONUS)
			or nil
		local tipTitle = historyMapFilter
		if tipTitle and outLbl then
			tipTitle = tipTitle .. " · " .. outLbl
		elseif not tipTitle then
			tipTitle = outLbl or Lc.FILTER_ACTIVE_TAG
		end
		GameTooltip:SetOwner(btn, GetSmartAnchor(btn, "ANCHOR_RIGHT"))
		GameTooltip:ClearLines()
		GameTooltip:AddLine(tostring(tipTitle), 1.0, 0.84, 0.28)
		GameTooltip:AddLine(Lc.TT_MAP_FILTER_HINT, 0.55, 0.82, 1.0, true)
		GameTooltip:Show()
	end)
	matchCountBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	matchCountBtn:SetScript("OnClick", function(btn)
		if not historyMapFilter and historyOutcomeFilter == "all" then return end
		historyMapFilter = nil
		historyOutcomeFilter = "all"
		historyScroll = 0
		if GameTooltip and GameTooltip:IsOwned(btn) then GameTooltip:Hide() end
		if RefreshHistoryTab then RefreshHistoryTab(NS:ComputeStats(), NS:EnsureDB()) end
	end)

	local fBonus = MakeFlatButton(parent, 24, 14, L.HIST_FILTER_BONUS, theme)
	fBonus:SetPoint("RIGHT", matchCountBtn, "LEFT", -2, 0)
	local fLoss = MakeFlatButton(parent, 20, 14, L.L_SHORT, theme)
	fLoss:SetPoint("RIGHT", fBonus, "LEFT", -2, 0)
	local fWin = MakeFlatButton(parent, 20, 14, L.W_SHORT, theme)
	fWin:SetPoint("RIGHT", fLoss, "LEFT", -2, 0)
	local fAll = MakeFlatButton(parent, 32, 14, L.HIST_FILTER_ALL, theme)
	fAll:SetPoint("RIGHT", fWin, "LEFT", -2, 0)
	matchHdr:SetPoint("RIGHT", fAll, "LEFT", -4, 0)

	ui.filterBtns = { all = fAll, win = fWin, loss = fLoss, bonus = fBonus }
	for fk, fbtn in pairs(ui.filterBtns) do
		fbtn:SetScript("OnEnter", function(btn)
			if not GameTooltip then return end
			local Lc = NS.L
			local fLbl = (fk == "win" and Lc.VICTORY)
				or (fk == "loss" and Lc.DEFEAT)
				or (fk == "bonus" and Lc.MODE_BONUS)
				or Lc.HIST_FILTER_ALL
			GameTooltip:SetOwner(btn, "ANCHOR_TOP")
			GameTooltip:SetText(Lc.FILTER_ACTIVE_TAG .. ": " .. fLbl)
			GameTooltip:Show()
		end)
		fbtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		fbtn:SetScript("OnClick", function()
			if historyOutcomeFilter == fk and fk ~= "all" then
				historyOutcomeFilter = "all"
			else
				historyOutcomeFilter = fk
			end
			historyScroll = 0
			if RefreshHistoryTab then RefreshHistoryTab(NS:ComputeStats(), NS:EnsureDB()) end
		end)
	end

	local matchCount = MakeText(matchCountBtn, "GameFontHighlightSmall", "RIGHT")
	matchCount:SetPoint("LEFT", 2, 0)
	matchCount:SetPoint("RIGHT", -2, 0)
	matchCount:SetTextColor(0.58, 0.72, 0.88)
	ui.matchCount = matchCount
	ui.matchCountBtn = matchCountBtn

	local function ScrollHistory(delta)
		local dbCur = NS:EnsureDB()
		local hist = dbCur.history or {}
		local totalH = #hist
		if historyMapFilter or historyOutcomeFilter ~= "all" then
			totalH = 0
			for hi = 1, #hist do
				local hh = hist[hi]
				if hh and (not historyMapFilter or hh.map == historyMapFilter)
					and (historyOutcomeFilter == "all"
						or (historyOutcomeFilter == "win" and hh.win)
						or (historyOutcomeFilter == "loss" and not hh.win)
						or (historyOutcomeFilter == "bonus" and hh.bonus)) then
					totalH = totalH + 1
				end
			end
		end
		local maxScroll = math.max(0, totalH - 5)
		local nextScroll = NS.Clamp(historyScroll - delta, 0, maxScroll)
		if nextScroll ~= historyScroll then
			historyScroll = nextScroll
			if RefreshHistoryTab then
				RefreshHistoryTab(NS:ComputeStats(), dbCur)
			end
		end
	end

	if parent.EnableMouseWheel then
		parent:EnableMouseWheel(true)
		parent:SetScript("OnMouseWheel", function(_, delta) ScrollHistory(delta) end)
	end

	ui.matchRows = {}
	for i = 1, 5 do
		local row = CreateFrame("Frame", nil, parent)
		row:SetPoint("TOPLEFT", 12, -174 - (i - 1) * 20)
		row:SetPoint("TOPRIGHT", -12, -174 - (i - 1) * 20)
		row:SetHeight(18)
		row:EnableMouse(true)
		if row.EnableMouseWheel then
			row:EnableMouseWheel(true)
			row:SetScript("OnMouseWheel", function(_, delta) ScrollHistory(delta) end)
		end
		if (i % 2 == 0) then
			ApplyCardBackdrop(row, { 0.055, 0.060, 0.090, 0.90 }, { 0.032, 0.035, 0.058, 0.92 }, bd, 0.42)
		else
			ApplyCardBackdrop(row, { 0.078, 0.083, 0.115, 0.90 }, { 0.045, 0.048, 0.072, 0.92 }, bd, 0.48)
		end
		row:SetScript("OnEnter", function(r) ShowMatchTooltip(r) end)
		row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		row:SetScript("OnMouseUp", function(r, mouseBtn)
			if mouseBtn == "RightButton" and r._matchIdx then
				if IsShiftKeyDown and IsShiftKeyDown() then
					local rem = NS:RemoveMatchAt(r._matchIdx)
					if GameTooltip and GameTooltip:IsOwned(r) then GameTooltip:Hide() end
					if rem then
						NS.Print(string.format(NS.L.MATCH_REMOVED_FMT, rem.map or NS.L.UNKNOWN_MAP, NS.FormatMMSS(rem.matchSec)))
					end
				else
					local updated = NS.ToggleMatchBonusAt and NS:ToggleMatchBonusAt(r._matchIdx)
					if updated then
						local modeWord = updated.bonus and NS.L.MODE_BONUS_SHORT or NS.L.MODE_NORMAL_SHORT
						NS.Print(string.format(NS.L.MATCH_BONUS_TOGGLED_FMT, updated.map or NS.L.UNKNOWN_MAP, updated.pts or 0, modeWord))
						if GameTooltip and GameTooltip:IsOwned(r) then
							ShowMatchTooltip(r)
						end
					end
				end
			end
		end)
		AttachHoverHighlight(row, 1.0, 0.92, 0.65, 0.09)

		local stripe = row:CreateTexture(nil, "ARTWORK", nil, 2)
		stripe:SetPoint("TOPLEFT", 1, -1)
		stripe:SetPoint("BOTTOMLEFT", 1, 1)
		stripe:SetWidth(3)
		SetSolidColor(stripe, 0.22, 0.88, 0.48, 0.9)

		local bonusStripe = row:CreateTexture(nil, "ARTWORK", nil, 2)
		bonusStripe:SetPoint("TOPRIGHT", -1, -1)
		bonusStripe:SetPoint("BOTTOMRIGHT", -1, 1)
		bonusStripe:SetWidth(2)
		SetSolidColor(bonusStripe, 1.0, 0.80, 0.22, 0.92)
		bonusStripe:Hide()

		local res = MakeText(row, "GameFontHighlightSmall", "LEFT")
		res:SetPoint("LEFT", 8, 0)
		res:SetWidth(34)

		local map = MakeText(row, "GameFontHighlightSmall", "LEFT")
		map:SetPoint("LEFT", res, "RIGHT", 4, 0)
		map:SetWidth(134)

		local info = MakeText(row, "GameFontHighlightSmall", "RIGHT")
		info:SetPoint("RIGHT", -7, 0)
		info:SetPoint("LEFT", map, "RIGHT", 4, 0)
		info:SetTextColor(0.80, 0.84, 0.90)

		row.stripe = stripe
		row.bonusStripe = bonusStripe
		row.res = res
		row.map = map
		row.info = info
		row:Hide()
		ui.matchRows[i] = row
	end

	local emptyText = MakeText(parent, "GameFontHighlightSmall", "CENTER")
	emptyText:SetPoint("TOPLEFT", 20, -142)
	emptyText:SetPoint("TOPRIGHT", -20, -142)
	if emptyText.SetWordWrap then emptyText:SetWordWrap(true) end
	emptyText:SetTextColor(0.65, 0.68, 0.74)
	emptyText:SetText(L.NO_HISTORY)
	emptyText:Hide()
	ui.historyEmpty = emptyText

	local shareBtn = MakeFlatButton(parent, 114, 22, L.SHARE_BTN, theme, true)
	shareBtn:SetPoint("BOTTOMLEFT", 12, 8)
	shareBtn.text:SetTextColor(1.0, 0.86, 0.34)
	shareBtn:SetScript("OnClick", function()
		local ch = nil
		if _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
			if _G.IsInInstance and _G.IsInInstance() then ch = "bg"
			elseif _G.IsInRaid and _G.IsInRaid() then ch = "raid"
			elseif _G.IsInGroup and _G.IsInGroup() then ch = "party" end
		end
		NS:ShareSummary(ch)
	end)
	shareBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip then return end
		local Lc = NS.L
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(Lc.TT_SHARE_TITLE)
		GameTooltip:AddLine(Lc.TT_SHARE_CLICK, 0.85, 0.85, 0.85)
		GameTooltip:AddLine(Lc.TT_SHARE_SHIFT, 0.55, 0.85, 1.0)
		GameTooltip:Show()
	end)
	shareBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	ui.shareBtn = shareBtn

	local clearSesBtn = MakeFlatButton(parent, 114, 22, L.CLEAR_SES_BTN, theme)
	clearSesBtn:SetPoint("LEFT", shareBtn, "RIGHT", 4, 0)
	clearSesBtn:SetScript("OnClick", function()
		NS.session = { wins = 0, losses = 0, pts = 0, playSec = 0, streak = 0 }
		NS:RefreshUI()
		NS.Print(NS.L.SESSION_CLEARED)
	end)
	clearSesBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip then return end
		local Lc = NS.L
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(Lc.TT_CLEAR_SES_TITLE)
		GameTooltip:AddLine(Lc.TT_CLEAR_SES_DESC, 0.85, 0.85, 0.85, true)
		GameTooltip:Show()
	end)
	clearSesBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	ui.clearSesBtn = clearSesBtn

	local clearHistBtn = MakeFlatButton(parent, 116, 22, L.CLEAR_HIST_BTN, theme)
	clearHistBtn:SetPoint("LEFT", clearSesBtn, "RIGHT", 4, 0)
	clearHistBtn.text:SetTextColor(1.0, 0.56, 0.45)
	clearHistBtn:SetScript("OnClick", function()
		if type(_G.StaticPopup_Show) == "function" then
			_G.StaticPopup_Show("WARLORDRANK_CONFIRM_CLEAR_HISTORY", NS.L.CLEAR_HIST_CONFIRM)
		else
			NS:ClearHistory()
			NS.Print(NS.L.RESET_OK)
		end
	end)
	clearHistBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip then return end
		local Lc = NS.L
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(Lc.TT_CLEAR_HIST_TITLE)
		GameTooltip:AddLine(Lc.TT_CLEAR_HIST_DESC, 0.85, 0.85, 0.85, true)
		GameTooltip:Show()
	end)
	clearHistBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	ui.clearHistBtn = clearHistBtn
end

local function BuildSettingsTab(parent, theme, db)
	local L = NS.L
	local bd = theme.border
	local ac, gl = theme.accent, theme.glow

	local function wireSimpleTooltip(btn, getTitle, getDesc)
		btn:SetScript("OnEnter", function(b)
			if not GameTooltip then return end
			GameTooltip:SetOwner(b, GetSmartAnchor(b, "ANCHOR_RIGHT"))
			GameTooltip:ClearLines()
			GameTooltip:AddLine(getTitle(NS.L), theme.glow[1], theme.glow[2], theme.glow[3])
			GameTooltip:AddLine(getDesc(NS.L), 0.85, 0.88, 0.94, true)
			GameTooltip:Show()
		end)
		btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	end

	local modeBtn = MakeFlatButton(parent, 172, 21, L.MODE_NORMAL, theme)
	modeBtn:SetPoint("TOPLEFT", 12, -3)
	modeBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	modeBtn:SetScript("OnClick", function(_, mouseBtn)
		if mouseBtn == "RightButton" then
			NS:RestoreAutoMode()
			NS.Print(NS.L.AUTO_OK)
		else
			db.autoMode = false
			db.bonusMode = not db.bonusMode
			NS:RefreshUI()
		end
	end)
	wireSimpleTooltip(modeBtn, function(Lc) return Lc.TT_MODE_TITLE end, function(Lc) return Lc.TT_MODE_CLICK end)

	local sourceBtn = MakeFlatButton(parent, 172, 21, L.STATS_REAL, theme)
	sourceBtn:SetPoint("TOPRIGHT", -12, -3)
	sourceBtn:SetScript("OnClick", function()
		local stCur = NS:ComputeStats()
		if stCur.isAllRealAuto then
			if stCur.hasRealWR then db.manualWinrate = math.floor(stCur.wrPct + 0.5) end
			if stCur.hasRealQueue then db.manualQueueMin = math.floor(stCur.queueMin * 2 + 0.5) / 2 end
			if stCur.hasRealMatch then db.manualMatchMin = math.floor(stCur.matchMin + 0.5) end
			db.autoWR = false
			db.autoQueue = false
			db.autoMatch = false
		else
			db.autoWR = true
			db.autoQueue = true
			db.autoMatch = true
		end
		if NS.SyncRealStatsFlag then NS:SyncRealStatsFlag() end
		NS:RefreshUI()
	end)
	wireSimpleTooltip(sourceBtn, function(Lc) return Lc.TT_SET_SOURCE_TITLE end, function(Lc) return Lc.TT_SET_SOURCE_DESC end)

	local embOn = (db.embedPvP ~= false)
	local embedBtn = MakeFlatButton(parent, 172, 21, L.EMBED_LABEL .. ": " .. (embOn and "ON" or "OFF"), theme)
	embedBtn:SetPoint("TOPLEFT", 12, -27)
	embedBtn:SetScript("OnClick", function()
		db.embedPvP = not (db.embedPvP ~= false)
		if NS.RefreshPvPEmbed then NS:RefreshPvPEmbed() end
		NS:RefreshUI()
		NS.Print(db.embedPvP and NS.L.EMBED_ON or NS.L.EMBED_OFF)
	end)
	wireSimpleTooltip(embedBtn, function(Lc) return Lc.EMBED_LABEL end, function(Lc) return Lc.TT_SET_EMBED_DESC end)

	local minimapBtnOpt = MakeFlatButton(parent, 172, 21, L.MINIMAP_LABEL .. ": ON", theme)
	minimapBtnOpt:SetPoint("TOPRIGHT", -12, -27)
	minimapBtnOpt:SetScript("OnClick", function()
		db.minimap = db.minimap or { hide = false, angle = 220 }
		db.minimap.hide = not db.minimap.hide
		if NS.UpdateMinimapButton then NS:UpdateMinimapButton() end
		NS:RefreshUI()
		NS.Print(db.minimap.hide and NS.L.MINIMAP_HIDDEN or NS.L.MINIMAP_SHOWN)
	end)
	wireSimpleTooltip(minimapBtnOpt, function(Lc) return Lc.MINIMAP_LABEL end, function(Lc) return Lc.TT_SET_MINIMAP_DESC end)

	local langBtn = MakeFlatButton(parent, 146, 21, L.LANG_LABEL .. ": Auto", theme, true)
	langBtn:SetPoint("TOPLEFT", 12, -51)
	langBtn.text:SetTextColor(1.0, 0.88, 0.42)
	langBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	if langBtn.EnableMouseWheel then
		langBtn:EnableMouseWheel(true)
		langBtn:SetScript("OnMouseWheel", function(btn, delta)
			if NS.CycleLanguage then NS:CycleLanguage(delta > 0) end
			if NS.ApplyLocalizedLabels then NS:ApplyLocalizedLabels() end
			NS:RefreshUI()
			if GameTooltip and GameTooltip:IsOwned(btn) then
				GameTooltip:SetText(NS.L.LANG_LABEL .. ": " .. (NS.GetLanguageDisplayName and NS:GetLanguageDisplayName(db.language) or tostring(db.language)))
				GameTooltip:AddLine(NS.L.TT_LANG_SCROLL_HINT, 0.55, 0.85, 1.0)
				GameTooltip:Show()
			end
		end)
	end
	langBtn:SetScript("OnClick", function(btn, mouseBtn)
		if mouseBtn == "RightButton" then
			db.language = "auto"
			if NS.ApplyLocale then NS:ApplyLocale("auto") end
		elseif NS.CycleLanguage then
			NS:CycleLanguage(IsShiftKeyDown and IsShiftKeyDown())
		end
		if NS.ApplyLocalizedLabels then NS:ApplyLocalizedLabels() end
		NS:RefreshUI()
		local disp = NS.GetLanguageDisplayName and NS:GetLanguageDisplayName(db.language) or tostring(db.language)
		NS.Print(string.format(NS.L.LANG_SET_OK, disp))
	end)
	langBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip then return end
		local Lc = NS.L
		GameTooltip:SetOwner(btn, GetSmartAnchor(btn, "ANCHOR_RIGHT"))
		GameTooltip:SetText(Lc.LANG_LABEL)
		GameTooltip:AddLine(Lc.TT_LANG_SCROLL_HINT, 0.55, 0.85, 1.0)
		GameTooltip:Show()
	end)
	langBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	local soundBtn = MakeFlatButton(parent, 100, 21, L.ALERTS_LABEL .. ": ON", theme)
	soundBtn:SetPoint("LEFT", langBtn, "RIGHT", 4, 0)
	soundBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	soundBtn:SetScript("OnClick", function(_, mouseBtn)
		if mouseBtn == "RightButton" then
			if NS.PreviewMilestoneAlert then NS:PreviewMilestoneAlert() end
		else
			db.soundAlerts = not (db.soundAlerts ~= false)
			NS:RefreshUI()
			NS.Print(db.soundAlerts and NS.L.ALERTS_ON or NS.L.ALERTS_OFF)
		end
	end)
	soundBtn:SetScript("OnEnter", function(b)
		if not GameTooltip then return end
		local Lc = NS.L
		GameTooltip:SetOwner(b, GetSmartAnchor(b, "ANCHOR_RIGHT"))
		GameTooltip:ClearLines()
		GameTooltip:AddLine(Lc.ALERTS_LABEL, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddLine(Lc.TT_SET_ALERTS_DESC, 0.85, 0.88, 0.94, true)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(Lc.TT_SET_ALERTS_HINT, 0.55, 0.85, 1.0)
		GameTooltip:Show()
	end)
	soundBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	local scalePresets = { 0.80, 0.90, 1.00, 1.10, 1.20, 1.30 }
	local function showScaleTip(b)
		if not GameTooltip then return end
		local Lc = NS.L
		local curPct = math.floor(NS.Clamp(tonumber(db.uiScale) or 1.0, 0.75, 1.35) * 100 + 0.5)
		GameTooltip:SetOwner(b, GetSmartAnchor(b, "ANCHOR_RIGHT"))
		GameTooltip:ClearLines()
		GameTooltip:AddLine(string.format("%s (%d%%)", Lc.SCALE_LABEL, curPct), theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddLine(Lc.TT_SET_SCALE_DESC, 0.85, 0.88, 0.94, true)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(Lc.TT_SET_SCALE_HINT, 0.55, 0.85, 1.0)
		GameTooltip:Show()
	end
	local function applyScaleVal(newSc, b)
		db.uiScale = math.floor(NS.Clamp(tonumber(newSc) or 1.0, 0.75, 1.35) * 100 + 0.5) / 100
		if NS.ApplyWindowScale then NS:ApplyWindowScale() end
		NS:RefreshUI()
		if GameTooltip and GameTooltip:IsOwned(b) then showScaleTip(b) end
	end
	local scaleBtn = MakeFlatButton(parent, 98, 21, L.SCALE_LABEL .. ": 100%", theme)
	scaleBtn:SetPoint("TOPRIGHT", -12, -51)
	scaleBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	if scaleBtn.EnableMouseWheel then
		scaleBtn:EnableMouseWheel(true)
		scaleBtn:SetScript("OnMouseWheel", function(b, delta)
			local cur = tonumber(db.uiScale) or 1.0
			applyScaleVal(cur + (delta > 0 and 0.05 or -0.05), b)
		end)
	end
	scaleBtn:SetScript("OnClick", function(b, mouseBtn)
		if mouseBtn == "RightButton" then
			applyScaleVal(1.0, b)
			NS.Print(string.format(NS.L.SCALE_SET_FMT, 100))
		else
			local cur = tonumber(db.uiScale) or 1.0
			local back = IsShiftKeyDown and IsShiftKeyDown()
			local bestIdx = 3
			local bestDiff = 99
			for idx = 1, #scalePresets do
				local d = math.abs(scalePresets[idx] - cur)
				if d < bestDiff then
					bestDiff = d
					bestIdx = idx
				end
			end
			local nextIdx = back and ((bestIdx - 2) % #scalePresets + 1) or (bestIdx % #scalePresets + 1)
			applyScaleVal(scalePresets[nextIdx], b)
			NS.Print(string.format(NS.L.SCALE_SET_FMT, math.floor(db.uiScale * 100 + 0.5)))
		end
	end)
	scaleBtn:SetScript("OnEnter", showScaleTip)
	scaleBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	local panel = CreateFrame("Frame", nil, parent)
	panel:SetPoint("TOPLEFT", 12, -76)
	panel:SetPoint("TOPRIGHT", -12, -76)
	panel:SetHeight(222)
	ApplyCardBackdrop(panel, { 0.08, 0.075, 0.115, 0.95 }, { 0.04, 0.035, 0.06, 0.98 }, bd, 0.85)
	AddCornerAccents(panel, 0.80, 0.64, 0.26, 0.55, 5)

	local questRow = CreateFrame("Frame", nil, panel)
	questRow:SetPoint("TOPLEFT", 10, -8)
	questRow:SetPoint("TOPRIGHT", -10, -8)
	questRow:SetHeight(21)
	questRow:EnableMouse(true)
	if questRow.EnableMouseWheel then questRow:EnableMouseWheel(true) end
	AttachHoverHighlight(questRow, theme.glow[1], theme.glow[2], theme.glow[3], 0.06)

	local showQuestTip
	local function refreshQuestTipIfOwned()
		if GameTooltip and GameTooltip:IsOwned(questRow) and showQuestTip then
			showQuestTip()
		end
	end
	local function seedManualQuestsIfAuto()
		if db.autoQuests then
			local stCur = NS:ComputeStats()
			db.pendingQuests = NS.Clamp(stCur.effectiveQuests or 0, 0, 10)
			db.autoQuests = false
		end
	end

	local questSubBtn = CreateFrame("Button", nil, questRow)
	questSubBtn:SetPoint("RIGHT", 0, 0)
	questSubBtn:SetSize(56, 18)
	AttachHoverHighlight(questSubBtn, theme.glow[1], theme.glow[2], theme.glow[3], 0.14)
	questSubBtn:SetScript("OnClick", function()
		seedManualQuestsIfAuto()
		local curQ = tonumber(db.manualQuestPts) or NS.QUEST_PTS
		if curQ == 500 then
			db.manualQuestPts = 750
		elseif curQ == 750 then
			db.manualQuestPts = 1000
		else
			db.manualQuestPts = 500
		end
		if (db.pendingQuests or 0) == 0 then
			db.pendingQuests = 1
		end
		NS:RefreshUI()
		refreshQuestTipIfOwned()
	end)

	local questSub = MakeText(questSubBtn, "GameFontHighlightSmall", "RIGHT")
	questSub:SetAllPoints()
	questSub:SetText("(0)")
	questSub:SetTextColor(0.45, 0.90, 0.55)

	local qPlus = MakeFlatButton(questRow, 20, 18, "+", theme)
	qPlus:SetPoint("RIGHT", questSubBtn, "LEFT", -3, 0)
	qPlus:SetScript("OnClick", function()
		seedManualQuestsIfAuto()
		db.pendingQuests = NS.Clamp((db.pendingQuests or 0) + 1, 0, 10)
		NS:RefreshUI()
		refreshQuestTipIfOwned()
	end)

	local questVal = MakeText(questRow, "GameFontNormalSmall", "CENTER")
	questVal:SetPoint("RIGHT", qPlus, "LEFT", -2, 0)
	questVal:SetWidth(22)
	questVal:SetText("0")

	local qMinus = MakeFlatButton(questRow, 20, 18, "-", theme)
	qMinus:SetPoint("RIGHT", questVal, "LEFT", -2, 0)
	qMinus:SetScript("OnClick", function()
		seedManualQuestsIfAuto()
		db.pendingQuests = NS.Clamp((db.pendingQuests or 0) - 1, 0, 10)
		NS:RefreshUI()
		refreshQuestTipIfOwned()
	end)

	local qAutoBtn = MakeFlatButton(questRow, 38, 18, L.QUESTS_AUTO, theme)
	qAutoBtn:SetPoint("RIGHT", qMinus, "LEFT", -4, 0)
	qAutoBtn:SetScript("OnClick", function()
		if db.autoQuests then
			seedManualQuestsIfAuto()
			NS:RefreshUI()
		else
			db.autoQuests = true
			if NS.ScanWeeklyPvPQuests then
				NS:ScanWeeklyPvPQuests()
			else
				NS:RefreshUI()
			end
		end
		refreshQuestTipIfOwned()
	end)

	local questLbl = MakeText(questRow, "GameFontHighlightSmall", "LEFT")
	questLbl:SetPoint("LEFT", 2, 0)
	questLbl:SetPoint("RIGHT", qAutoBtn, "LEFT", -4, 0)
	questLbl:SetText(L.QUESTS_LABEL)
	questLbl:SetTextColor(0.92, 0.85, 0.70)

	questRow:SetScript("OnMouseWheel", function(_, delta)
		seedManualQuestsIfAuto()
		db.pendingQuests = NS.Clamp((db.pendingQuests or 0) + (delta > 0 and 1 or -1), 0, 10)
		NS:RefreshUI()
		refreshQuestTipIfOwned()
	end)
	showQuestTip = function()
		if not GameTooltip then return end
		local Lc = NS.L
		local stCur = NS:ComputeStats()
		GameTooltip:SetOwner(questRow, GetSmartAnchor(questRow, "ANCHOR_RIGHT"))
		GameTooltip:ClearLines()
		GameTooltip:AddLine(Lc.WEEKLY_TT_TITLE, theme.glow[1], theme.glow[2], theme.glow[3])
		if db.autoQuests then
			GameTooltip:AddDoubleLine(Lc.WEEKLY_TT_STATE, string.format("%d/%d (-%s %s)", stCur.weekly.completed, stCur.weekly.target, NS.FormatNumber(stCur.questBonus), Lc.PTS_UNIT or "pts"), 0.8, 0.8, 0.8, 1, 0.88, 0.40)
		else
			GameTooltip:AddDoubleLine(Lc.TT_ACTIVE_SOURCE, string.format("%d × %s = -%s %s", stCur.effectiveQuests, NS.FormatNumber(stCur.manualQuestPts or NS.QUEST_PTS), NS.FormatNumber(stCur.questBonus), Lc.PTS_UNIT or "pts"), 0.8, 0.8, 0.8, 0.45, 0.90, 1.0)
		end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(Lc.TT_SET_QUESTS_DESC, 0.85, 0.88, 0.94, true)
		GameTooltip:AddLine(Lc.TT_QUEST_PTS_CLICK, 0.55, 0.82, 1.0, true)
		GameTooltip:Show()
	end
	local function hideQuestTip() if GameTooltip then GameTooltip:Hide() end end
	questRow:SetScript("OnEnter", showQuestTip)
	questRow:SetScript("OnLeave", hideQuestTip)
	for _, qsub in ipairs({ qAutoBtn, qMinus, qPlus, questSubBtn }) do
		if qsub.HookScript then
			qsub:HookScript("OnEnter", showQuestTip)
			qsub:HookScript("OnLeave", hideQuestTip)
		end
	end

	local stepWR = MakeStepperRow(panel, -33, L.WINRATE .. " (%):", theme,
		function(delta, isShift)
			if db.autoWR ~= false then
				local stCur = NS:ComputeStats()
				if stCur.hasRealWR then db.manualWinrate = math.floor(stCur.wrPct + 0.5) end
			end
			db.autoWR = false
			if NS.SyncRealStatsFlag then NS:SyncRealStatsFlag() end
			db.manualWinrate = NS.Clamp((tonumber(db.manualWinrate) or 50) + delta * (isShift and 10 or 5), 0, 100)
			NS:RefreshUI()
		end,
		function()
			local wantManual = (db.autoWR ~= false)
			if wantManual then
				local stCur = NS:ComputeStats()
				if stCur.hasRealWR then db.manualWinrate = math.floor(stCur.wrPct + 0.5) end
				db.autoWR = false
			else
				db.autoWR = true
			end
			if NS.SyncRealStatsFlag then NS:SyncRealStatsFlag() end
			NS:RefreshUI()
		end,
		function(r) ShowSettingStepperTooltip(r, "wr") end)

	local stepQueue = MakeStepperRow(panel, -57, L.QUEUE .. " (min):", theme,
		function(delta, isShift)
			if db.autoQueue ~= false then
				local stCur = NS:ComputeStats()
				if stCur.hasRealQueue then db.manualQueueMin = math.floor(stCur.queueMin * 2 + 0.5) / 2 end
			end
			db.autoQueue = false
			if NS.SyncRealStatsFlag then NS:SyncRealStatsFlag() end
			local nextVal = (tonumber(db.manualQueueMin) or 9) + delta * (isShift and 2 or 0.5)
			db.manualQueueMin = NS.Clamp(math.floor(nextVal * 2 + 0.5) / 2, 0, 60)
			NS:RefreshUI()
		end,
		function()
			local wantManual = (db.autoQueue ~= false)
			if wantManual then
				local stCur = NS:ComputeStats()
				if stCur.hasRealQueue then db.manualQueueMin = math.floor(stCur.queueMin * 2 + 0.5) / 2 end
				db.autoQueue = false
			else
				db.autoQueue = true
			end
			if NS.SyncRealStatsFlag then NS:SyncRealStatsFlag() end
			NS:RefreshUI()
		end,
		function(r) ShowSettingStepperTooltip(r, "queue") end)

	local stepMatch = MakeStepperRow(panel, -81, L.MATCH .. " (min):", theme,
		function(delta, isShift)
			if db.autoMatch ~= false then
				local stCur = NS:ComputeStats()
				if stCur.hasRealMatch then db.manualMatchMin = math.floor(stCur.matchMin + 0.5) end
			end
			db.autoMatch = false
			if NS.SyncRealStatsFlag then NS:SyncRealStatsFlag() end
			db.manualMatchMin = NS.Clamp((tonumber(db.manualMatchMin) or 14) + delta * (isShift and 5 or 1), 1, 60)
			NS:RefreshUI()
		end,
		function()
			local wantManual = (db.autoMatch ~= false)
			if wantManual then
				local stCur = NS:ComputeStats()
				if stCur.hasRealMatch then db.manualMatchMin = math.floor(stCur.matchMin + 0.5) end
				db.autoMatch = false
			else
				db.autoMatch = true
			end
			if NS.SyncRealStatsFlag then NS:SyncRealStatsFlag() end
			NS:RefreshUI()
		end,
		function(r) ShowSettingStepperTooltip(r, "match") end)

	local stepHours = MakeStepperRow(panel, -105, L.HOURS_DAY .. ":", theme,
		function(delta, isShift)
			if db.autoHours ~= false then
				local stCur = NS:ComputeStats()
				if stCur.usingAutoHours then db.hoursPerDay = math.floor(stCur.hoursPerDay * 2 + 0.5) / 2 end
			end
			db.autoHours = false
			local nextVal = (tonumber(db.hoursPerDay) or 8) + delta * (isShift and 2 or 0.5)
			db.hoursPerDay = NS.Clamp(math.floor(nextVal * 2 + 0.5) / 2, 0.5, 24)
			NS:RefreshUI()
		end,
		function()
			local wantManual = (db.autoHours ~= false)
			if wantManual then
				local stCur = NS:ComputeStats()
				if stCur.usingAutoHours then db.hoursPerDay = math.floor(stCur.hoursPerDay * 2 + 0.5) / 2 end
				db.autoHours = false
			else
				db.autoHours = true
			end
			NS:RefreshUI()
		end,
		function(r) ShowSettingStepperTooltip(r, "hours") end)

	-- Vista previa en vivo del impacto de los ajustes en tiempo y puntos/h
	local simBox = CreateFrame("Frame", nil, panel)
	simBox:SetPoint("TOPLEFT", 10, -132)
	simBox:SetPoint("TOPRIGHT", -10, -132)
	simBox:SetHeight(54)
	simBox:EnableMouse(true)
	ApplyCardBackdrop(simBox, { 0.055, 0.060, 0.095, 0.96 }, { 0.030, 0.032, 0.052, 0.98 }, bd, 0.72)
	AddCornerAccents(simBox, 0.80, 0.64, 0.26, 0.55, 4)
	AttachHoverHighlight(simBox, theme.glow[1], theme.glow[2], theme.glow[3], 0.07)
	simBox:SetScript("OnEnter", function(b)
		if not GameTooltip then return end
		local Lc = NS.L
		local stCur = NS:ComputeStats()
		local wk = stCur.weekly
		GameTooltip:SetOwner(b, GetSmartAnchor(b, "ANCHOR_RIGHT"))
		GameTooltip:ClearLines()
		GameTooltip:AddLine(Lc.EST_CAP .. " / " .. Lc.EST_R14, theme.glow[1], theme.glow[2], theme.glow[3])
		if stCur.seasonWeek and stCur.seasonWeeksTotal then
			GameTooltip:AddDoubleLine(Lc.TT_SEASON_WEEK, string.format(Lc.SEASON_WEEK_FMT, stCur.seasonWeek, stCur.seasonWeeksTotal), 0.8, 0.8, 0.8, 1.0, 0.86, 0.34)
		end
		if stCur.cap.net > 0 and (wk.secUntilReset or 0) > 3600 then
			local reqH = stCur.cap.hours / (wk.secUntilReset / 86400)
			local pr, pg, pb = 0.35, 0.92, 0.55
			if reqH > stCur.hoursPerDay * 1.5 then
				pr, pg, pb = 1.0, 0.42, 0.35
			elseif reqH > stCur.hoursPerDay then
				pr, pg, pb = 1.0, 0.80, 0.25
			end
			GameTooltip:AddDoubleLine(Lc.TT_CAP_PACE_NEED, string.format("%.1fh/%s", reqH, Lc.DAY_SHORT or "d"), 0.8, 0.8, 0.8, pr, pg, pb)
		end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(Lc.TT_SIM_CLICK_HINT, 0.55, 0.85, 1.0)
		GameTooltip:Show()
	end)
	simBox:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	simBox:SetScript("OnMouseUp", function()
		db.activeTab = "overview"
		NS:RefreshUI()
	end)

	local simStripe = simBox:CreateTexture(nil, "ARTWORK", nil, 2)
	simStripe:SetPoint("TOPLEFT", 1, -1)
	simStripe:SetPoint("BOTTOMLEFT", 1, 1)
	simStripe:SetWidth(3)
	ApplyGradient(simStripe, "VERTICAL", ac[1], ac[2], ac[3], 0.95, gl[1], gl[2], gl[3], 0.95)

	local simRate = MakeText(simBox, "GameFontHighlightSmall", "LEFT")
	simRate:SetPoint("TOPLEFT", 9, -5)
	simRate:SetPoint("TOPRIGHT", -7, -5)
	simRate:SetTextColor(gl[1], gl[2], gl[3])

	local simCapRow = MakeEstimateRow(simBox, -21, L.EST_CAP)
	local simR14Row = MakeEstimateRow(simBox, -36, L.EST_R14)

	local restoreAutoBtn = MakeFlatButton(panel, 332, 22, L.RESTORE_AUTO, theme, true)
	restoreAutoBtn:SetPoint("TOP", panel, "TOP", 0, -193)
	restoreAutoBtn.text:SetTextColor(0.42, 0.94, 0.58)
	restoreAutoBtn:SetScript("OnClick", function()
		NS:RestoreAutoMode()
		NS.Print(NS.L.AUTO_OK)
	end)
	wireSimpleTooltip(restoreAutoBtn, function(Lc) return Lc.RESTORE_AUTO end, function(Lc) return Lc.TT_SET_RESTORE_DESC end)

	local creditsText = MakeText(parent, "GameFontHighlightSmall", "CENTER")
	creditsText:SetPoint("TOPLEFT", 12, -303)
	creditsText:SetPoint("TOPRIGHT", -12, -303)
	creditsText:SetTextColor(0.58, 0.62, 0.70)
	creditsText:SetText(string.format(L.CREDITS_LINE or "By %s · Character: %s", NS.BATTLETAG, NS.CHARACTER_CREDIT))

	ui.modeBtn = modeBtn
	ui.sourceBtn = sourceBtn
	ui.embedBtn = embedBtn
	ui.minimapBtnOpt = minimapBtnOpt
	ui.langBtn = langBtn
	ui.soundBtn = soundBtn
	ui.scaleBtn = scaleBtn
	ui.questLbl = questLbl
	ui.qAutoBtn = qAutoBtn
	ui.questVal = questVal
	ui.questSub = questSub
	ui.stepWR = stepWR
	ui.stepQueue = stepQueue
	ui.stepMatch = stepMatch
	ui.stepHours = stepHours
	ui.simRate = simRate
	ui.simCapLbl = simCapRow.label
	ui.simCapVal = simCapRow.value
	ui.simR14Lbl = simR14Row.label
	ui.simR14Val = simR14Row.value
	ui.restoreAutoBtn = restoreAutoBtn
	ui.creditsText = creditsText
end

local mapSortKeys = {}
local activeMapStats = nil
local function SortMapKeysByTotal(a, b)
	local ma = activeMapStats and activeMapStats[a]
	local mb = activeMapStats and activeMapStats[b]
	local ta = ma and ma.total or 0
	local tb = mb and mb.total or 0
	if ta ~= tb then return ta > tb end
	local pa = ma and ma.ptsSum or 0
	local pb = mb and mb.ptsSum or 0
	if pa ~= pb then return pa > pb end
	return tostring(a) < tostring(b)
end

RefreshHistoryTab = function(st, db)
	local L = NS.L
	local history = db.history or {}
	local rawTotal = #history
	if rawTotal == 0 then
		historyMapFilter = nil
		historyOutcomeFilter = "all"
		historyScroll = 0
		mapScroll = 0
	elseif historyMapFilter and not (st.byMap and st.byMap[historyMapFilter]) then
		historyMapFilter = nil
	end

	-- Actualizar tarjeta de HK Totales y Estadisticas de Carrera
	if ui.statHKLife then
		ui.statHKLife.value:SetText(NS.FormatNumber(st.hkLifetime))
		ui.statHKDay.value:SetText(string.format("%s / %s", NS.FormatNumber(st.hkToday), NS.FormatNumber(st.hkYesterday)))
		ui.statHKWk.value:SetText(string.format("%s / %s", NS.FormatNumber(st.hkWeek), NS.FormatNumber(st.hkLastWeek)))
		local maxRStr = (st.highestRankNumber or 0) > 0
			and string.format("R%d", st.highestRankNumber)
			or L.NO_RANK_TAG
		ui.statMaxR.value:SetText(maxRStr)
		local streak = st.sessionStreak or 0
		local streakTag = (streak >= 2 and string.format(" |cff44ee66(%d%s)|r", streak, L.W_SHORT))
			or (streak <= -2 and string.format(" |cffff5555(%d%s)|r", math.abs(streak), L.L_SHORT))
			or ""
		ui.statBGs.value:SetText(string.format("%d%s-%d%s%s", st.wins, L.W_SHORT, st.losses, L.L_SHORT, streakTag))
		ui.statTime.value:SetText(string.format("%s (%d%s)", NS.FormatHours((st.totalPlaySec or 0) / 3600), st.activeDays or 0, L.DAY_SHORT or "d"))
	end

	local hasMatches = (st.totalMatches or 0) > 0

	for k in pairs(mapSortKeys) do mapSortKeys[k] = nil end
	local nMaps = 0
	for mName in pairs(st.byMap or {}) do
		nMaps = nMaps + 1
		mapSortKeys[nMaps] = mName
	end
	if nMaps > 1 then
		activeMapStats = st.byMap
		table.sort(mapSortKeys, SortMapKeysByTotal)
	end

	local maxMapScroll = math.max(0, nMaps - 3)
	mapScroll = NS.Clamp(mapScroll, 0, maxMapScroll)
	if ui.mapCount then
		if nMaps > 3 then
			ui.mapCount:SetText(string.format("%d-%d / %d", mapScroll + 1, math.min(nMaps, mapScroll + 3), nMaps))
		else
			ui.mapCount:SetText("")
		end
	end

	local bonusMapKey = NS.GetActiveBonusBGName and NS.NormalizeMapKey and NS.NormalizeMapKey(NS:GetActiveBonusBGName()) or ""
	for i = 1, 3 do
		local row = ui.mapRows[i]
		local mName = mapSortKeys[mapScroll + i]
		local ms = mName and st.byMap[mName]
		if row and ms then
			row._mapName = mName
			row._mapStat = ms
			local mwr = (ms.total > 0) and (ms.wins * 100 / ms.total) or 0
			local isBonusMap = (bonusMapKey ~= "" and NS.NormalizeMapKey(mName) == bonusMapKey)
			row.name:SetText(mName)
			if isBonusMap then
				row.name:SetTextColor(1.0, 0.86, 0.34)
			else
				row.name:SetTextColor(0.92, 0.94, 0.98)
			end
			if row.bonusStripe then
				row.bonusStripe:SetShown(isBonusMap)
			end
			local bd = NS:GetTheme().border
			if historyMapFilter ~= nil and historyMapFilter == mName then
				SetBackdropBorder(row, 1.0, 0.84, 0.28, 0.95)
			else
				SetBackdropBorder(row, bd[1], bd[2], bd[3], (i % 2 == 0) and 0.48 or 0.55)
			end
			row.bar:SetValue(mwr)
			if mwr >= 55 then
				SetBarFillGradient(row, 0.24, 0.84, 0.48)
			elseif mwr >= 45 then
				SetBarFillGradient(row, 0.95, 0.78, 0.24)
			else
				SetBarFillGradient(row, 0.92, 0.34, 0.28)
			end
			row.stat:SetText(string.format("%d%s-%d%s (%.0f%%) · %s", ms.wins, L.W_SHORT, ms.losses, L.L_SHORT, mwr, NS.FormatMMSS(ms.avgMatchSec)))
			row:Show()
		elseif row then
			row._mapName = nil
			row._mapStat = nil
			row:Hide()
		end
	end

	if ui.filterBtns then
		local bd = NS:GetTheme().border
		for fk, fbtn in pairs(ui.filterBtns) do
			local active = (historyOutcomeFilter == fk)
			if active then
				SetBackdropBorder(fbtn, 1.0, 0.84, 0.28, 0.96)
				fbtn.text:SetTextColor(1.0, 0.86, 0.34)
			else
				SetBackdropBorder(fbtn, bd[1], bd[2], bd[3], 0.50)
				fbtn.text:SetTextColor(0.66, 0.70, 0.78)
			end
		end
	end

	for k in pairs(filteredMatchIndices) do filteredMatchIndices[k] = nil end
	local nFilt = 0
	if historyMapFilter or historyOutcomeFilter ~= "all" then
		for hi = 1, rawTotal do
			local hh = history[hi]
			if hh and (not historyMapFilter or hh.map == historyMapFilter)
				and (historyOutcomeFilter == "all"
					or (historyOutcomeFilter == "win" and hh.win)
					or (historyOutcomeFilter == "loss" and not hh.win)
					or (historyOutcomeFilter == "bonus" and hh.bonus)) then
				nFilt = nFilt + 1
				filteredMatchIndices[nFilt] = hi
			end
		end
		if nFilt == 0 and historyMapFilter and historyOutcomeFilter == "all" then
			historyMapFilter = nil
		end
	end
	if not historyMapFilter and historyOutcomeFilter == "all" then
		for hi = 1, rawTotal do
			nFilt = nFilt + 1
			filteredMatchIndices[nFilt] = hi
		end
	end

	local hasAnyFilter = (historyMapFilter ~= nil or historyOutcomeFilter ~= "all")
	local maxScroll = math.max(0, nFilt - 5)
	historyScroll = NS.Clamp(historyScroll, 0, maxScroll)
	if ui.matchCountBtn then
		ui.matchCountBtn:EnableMouse(hasAnyFilter)
	end
	if ui.matchCount then
		if hasAnyFilter then
			if nFilt > 5 then
				ui.matchCount:SetText(string.format("|cffffcc33[x] %s %d-%d/%d|r", L.FILTER_ACTIVE_TAG, historyScroll + 1, math.min(nFilt, historyScroll + 5), nFilt))
			else
				ui.matchCount:SetText(string.format("|cffffcc33[x] %s: %d|r", L.FILTER_ACTIVE_TAG, nFilt))
			end
		elseif nFilt > 5 then
			ui.matchCount:SetText(string.format("%d-%d / %d", historyScroll + 1, math.min(nFilt, historyScroll + 5), nFilt))
		elseif nFilt > 0 then
			ui.matchCount:SetText(string.format("%d %s", nFilt, L.BG_SHORT))
		else
			ui.matchCount:SetText("")
		end
	end
	if not hasMatches and ui.historyEmpty then
		ui.historyEmpty:SetText(L.NO_HISTORY)
		ui.historyEmpty:Show()
	elseif nFilt == 0 and ui.historyEmpty then
		ui.historyEmpty:SetText(L.NO_FILTER_MATCHES)
		ui.historyEmpty:Show()
	elseif ui.historyEmpty then
		ui.historyEmpty:Hide()
	end
	for i = 1, 5 do
		local row = ui.matchRows[i]
		local fIdx = nFilt - historyScroll - i + 1
		local idx = fIdx >= 1 and filteredMatchIndices[fIdx] or nil
		local h = idx and history[idx] or nil
		if row and h then
			row._matchData = h
			row._matchIdx = idx
			if row.stripe then
				if h.win then
					SetSolidColor(row.stripe, 0.22, 0.88, 0.48, 0.92)
				else
					SetSolidColor(row.stripe, 0.95, 0.30, 0.26, 0.92)
				end
			end
			if row.bonusStripe then
				row.bonusStripe:SetShown(h.bonus == true)
			end
			row.res:SetText(h.win and ("|cff44ee66" .. L.WIN_TAG .. "|r") or ("|cffff5555" .. L.LOSS_TAG .. "|r"))
			row.map:SetText(h.map or L.UNKNOWN_MAP)
			local pShort = L.PTS_SHORT or "p"
			local ptsStr = h.bonus and string.format("|cffffcc33+%d%s|r", h.pts or 0, pShort) or string.format("+%d%s", h.pts or 0, pShort)
			local dateStr = NS.FormatShortDate and NS.FormatShortDate(h.time) or ""
			local durStr = NS.FormatMMSS(h.matchSec)
			if dateStr ~= "" then
				row.info:SetText(string.format("%s · %s · %s", ptsStr, durStr, dateStr))
			else
				row.info:SetText(string.format("%s · %s", ptsStr, durStr))
			end
			row:Show()
		elseif row then
			row._matchData = nil
			row._matchIdx = nil
			row:Hide()
		end
	end
end

function NS:ApplyLocalizedLabels()
	if not self.frame then return end
	local L = self.L
	lastStatusTextVal = nil
	lastSessionKey = nil

	if ui.tabButtons then
		if ui.tabButtons.overview then ui.tabButtons.overview.text:SetText(L.TAB_OVERVIEW) end
		if ui.tabButtons.history  then ui.tabButtons.history.text:SetText(L.TAB_HISTORY) end
		if ui.tabButtons.settings then ui.tabButtons.settings.text:SetText(L.TAB_SETTINGS) end
	end
	if ui.barRank and ui.barRank.label then ui.barRank.label:SetText(L.NEXT_RANK) end
	if ui.barCap and ui.barCap.label   then ui.barCap.label:SetText(L.WEEKLY_CAP) end
	if ui.barR14 and ui.barR14.label   then ui.barR14.label:SetText(L.R14_GOAL) end
	if ui.kpiWR and ui.kpiWR.label     then ui.kpiWR.label:SetText(L.KPI_WR) end
	if ui.kpiTime and ui.kpiTime.label then ui.kpiTime.label:SetText(L.KPI_QUEUE_BG) end
	if ui.kpiRate and ui.kpiRate.label then ui.kpiRate.label:SetText(L.KPI_PACE) end
	if ui.kpiMode and ui.kpiMode.label then ui.kpiMode.label:SetText(L.KPI_MODE) end
	if ui.estRank and ui.estRank.label then ui.estRank.label:SetText(L.EST_RANK) end
	if ui.estCap and ui.estCap.label   then ui.estCap.label:SetText(L.EST_CAP) end
	if ui.estR14 and ui.estR14.label   then ui.estR14.label:SetText(L.EST_R14) end

	if ui.statHKLife then ui.statHKLife.label:SetText(L.HK_LIFETIME) end
	if ui.statHKDay  then ui.statHKDay.label:SetText(L.TODAY_SHORT .. " / " .. L.YESTERDAY_SHORT .. ":") end
	if ui.statHKWk   then ui.statHKWk.label:SetText(L.WEEK_SHORT .. " / " .. L.LAST_WEEK_SHORT .. ":") end
	if ui.statMaxR   then ui.statMaxR.label:SetText(L.HIGHEST_RANK) end
	if ui.statBGs    then ui.statBGs.label:SetText(L.CAREER_BGS) end
	if ui.statTime   then ui.statTime.label:SetText(L.CAREER_PLAYTIME) end

	if ui.mapHdr       then ui.mapHdr:SetText(L.MAP_BREAKDOWN) end
	if ui.matchHdr     then ui.matchHdr:SetText(L.RECENT_MATCHES) end
	if ui.filterBtns then
		if ui.filterBtns.all   then ui.filterBtns.all.text:SetText(L.HIST_FILTER_ALL) end
		if ui.filterBtns.win   then ui.filterBtns.win.text:SetText(L.W_SHORT) end
		if ui.filterBtns.loss  then ui.filterBtns.loss.text:SetText(L.L_SHORT) end
		if ui.filterBtns.bonus then ui.filterBtns.bonus.text:SetText(L.HIST_FILTER_BONUS) end
	end
	if ui.historyEmpty then ui.historyEmpty:SetText(L.NO_HISTORY) end
	if ui.shareBtn     then ui.shareBtn.text:SetText(L.SHARE_BTN) end
	if ui.clearSesBtn  then ui.clearSesBtn.text:SetText(L.CLEAR_SES_BTN) end
	if ui.clearHistBtn then ui.clearHistBtn.text:SetText(L.CLEAR_HIST_BTN) end

	if ui.questLbl      then ui.questLbl:SetText(L.QUESTS_LABEL) end
	if ui.stepWR        then ui.stepWR.label:SetText(L.WINRATE .. " (%):") end
	if ui.stepQueue     then ui.stepQueue.label:SetText(L.QUEUE .. " (min):") end
	if ui.stepMatch     then ui.stepMatch.label:SetText(L.MATCH .. " (min):") end
	if ui.stepHours     then ui.stepHours.label:SetText(L.HOURS_DAY .. ":") end
	if ui.simCapLbl     then ui.simCapLbl:SetText(L.EST_CAP) end
	if ui.simR14Lbl     then ui.simR14Lbl:SetText(L.EST_R14) end
	if ui.restoreAutoBtn then ui.restoreAutoBtn.text:SetText(L.RESTORE_AUTO) end
	if ui.creditsText    then ui.creditsText:SetText(string.format(L.CREDITS_LINE or "By %s · Character: %s", NS.BATTLETAG, NS.CHARACTER_CREDIT)) end

	if self.ApplyEmbedLocale then
		self:ApplyEmbedLocale()
	end
end

local function SetBarWithText(widget, cur, maxV)
	local safeMax = math.max(1, maxV)
	local frac = NS.Clamp(cur / safeMax, 0, 1)
	local pctFmt = (frac > 0 and frac < 1) and "%.1f%%" or "%.0f%%"
	widget.value:SetText(string.format("%s / %s (" .. pctFmt .. ")", NS.FormatNumber(cur), NS.FormatNumber(maxV), frac * 100))
	SetBarTarget(widget, cur, safeMax, false)
end

local function StyleAutoPill(btn, isAuto, hasReal)
	if not btn or not btn.text then return end
	local L = NS.L
	if not isAuto then
		btn.text:SetText(L.QUESTS_MAN)
		btn.text:SetTextColor(0.45, 0.82, 1.0)
	elseif hasReal then
		btn.text:SetText(L.QUESTS_AUTO)
		btn.text:SetTextColor(0.35, 0.92, 0.55)
	else
		btn.text:SetText(L.QUESTS_AUTO)
		btn.text:SetTextColor(1.0, 0.82, 0.30)
	end
end

function NS:RefreshUI()
	if not self.frame then return end
	local db = self:EnsureDB()
	if not self.frame:IsShown() then
		if db.embedPvP == false then
			EnsurePvPToggleButton(self:GetTheme())
			UpdatePvPToggleLabel()
		end
		if self.UpdateMinimapButton then self:UpdateMinimapButton() end
		local pvpOpen = (self.HasVisiblePvPAnchor and self:HasVisiblePvPAnchor())
			or (self.IsEmbedShown and self:IsEmbedShown())
		if pvpOpen and self.RefreshPvPEmbed then
			self:RefreshPvPEmbed()
		end
		return
	end
	local L = self.L
	local st = self:ComputeStats()
	local theme = self:GetTheme()
	local w = st.weekly

	-- Colapso o vista completa de 3 pestañas
	if db.collapsed then
		ui.body:Hide()
		self.frame:SetHeight(COLLAPSED_H)
		ui.collapseBtn.text:SetText("+")
	else
		ui.body:Show()
		self.frame:SetHeight(EXPANDED_H)
		ui.collapseBtn.text:SetText("-")

		local tab = db.activeTab or "overview"
		local tabChanged = (lastActiveTab ~= nil and lastActiveTab ~= tab)
		lastActiveTab = tab
		ui.tabOverview:SetShown(tab == "overview")
		ui.tabHistory:SetShown(tab == "history")
		ui.tabSettings:SetShown(tab == "settings")
		if tabChanged then
			local targetTab = (tab == "overview" and ui.tabOverview) or (tab == "history" and ui.tabHistory) or ui.tabSettings
			if targetTab and targetTab._fadeIn then
				if targetTab._fadeIn.IsPlaying and targetTab._fadeIn:IsPlaying() then targetTab._fadeIn:Stop() end
				targetTab._fadeIn:Play()
			end
		end

		for k, btn in pairs(ui.tabButtons) do
			local active = (k == tab)
			if btn._tabActiveState ~= active then
				btn._tabActiveState = active
				btn.ind:SetShown(active)
				if active then
					btn.text:SetTextColor(1, 0.88, 0.42)
					SetBackdropBorder(btn, 0.86, 0.70, 0.28, 0.92)
					ApplyGradient(btn._wrBg, "VERTICAL",
						theme.header[1] * 1.15, theme.header[2] * 1.15, theme.header[3] * 1.15, 0.96,
						theme.accent[1] * 0.25, theme.accent[2] * 0.25, theme.accent[3] * 0.25, 0.96)
				else
					btn.text:SetTextColor(0.68, 0.72, 0.78)
					SetBackdropBorder(btn, theme.border[1], theme.border[2], theme.border[3], 0.65)
					ApplyGradient(btn._wrBg, "VERTICAL", 0.04, 0.045, 0.07, 0.92, 0.07, 0.075, 0.11, 0.92)
				end
			end
		end
	end

	-- Icono de rango, marca WarlordRank o faccion (destello al subir de rango)
	local curRankNum = tonumber(db.rankNumber) or 0
	if lastShownRank ~= nil and curRankNum > lastShownRank and ui.crestFlash then
		TriggerFlash(ui.crestFlash, ui.crestFlashAnim)
	end
	lastShownRank = curRankNum

	if lastCrestRank ~= curRankNum then
		lastCrestRank = curRankNum
		local rankIcon = self:GetRankIconPath(db.rankNumber)
		local validRankIcon = rankIcon and (type(_G.GetFileIDFromPath) ~= "function" or _G.GetFileIDFromPath(rankIcon))
		if validRankIcon then
			ui.crestTex:SetTexture(rankIcon)
			if not ui.crestTex:GetTexture() then
				ui.crestTex:SetTexture(NS.BRAND_ICON or theme.crestFallback)
				if not ui.crestTex:GetTexture() then ui.crestTex:SetTexture(theme.crestFallback) end
			end
		else
			ui.crestTex:SetTexture(NS.BRAND_ICON or theme.crest)
			if not ui.crestTex:GetTexture() then ui.crestTex:SetTexture(theme.crestFallback) end
		end
	end

	local isFullyAuto = st.isAllRealAuto and db.autoMode and db.autoQuests and (db.autoHours ~= false)
	if not isFullyAuto then
		ui.autoBadge:SetText("|cff55b5ff" .. L.BADGE_MAN .. "|r")
	elseif st.totalPts == 0 and st.rankCur == 0 and (db.lastScanAt or 0) == 0 then
		ui.autoBadge:SetText("|cffff9933SYNC|r")
	elseif st.dataQuality == "live" then
		ui.autoBadge:SetText("|cff44ee66" .. L.BADGE_AUTO .. "|r")
	else
		ui.autoBadge:SetText("|cffffcc33" .. L.BADGE_AUTO .. "|r")
	end

	if (db.rankNumber or 0) > 0 and type(db.rankName) == "string" and db.rankName ~= "" then
		ui.rankText:SetText(string.format(L.RANK_FMT, db.rankNumber, db.rankName))
		ui.rankText:SetTextColor(0.98, 0.82, 0.28)
	else
		ui.rankText:SetText(L.RANK_UNKNOWN)
		ui.rankText:SetTextColor(0.68, 0.70, 0.75)
	end
	if (st.hkToday or 0) > 0 then
		ui.hkBadge:SetText(string.format("%s: |cffffcc33%s|r (+%s)", L.HK_SHORT, NS.FormatCompact(st.hkLifetime), NS.FormatNumber(st.hkToday)))
	else
		ui.hkBadge:SetText(string.format("%s: |cffffcc33%s|r", L.HK_SHORT, NS.FormatCompact(st.hkLifetime)))
	end
	ui.dockBtn.text:SetText(db.docked and "F" or "A")

	local crestMode = st.isR14 and "r14" or (st.isCapped and "cap" or "norm")
	if ui._crestGlowMode ~= crestMode then
		ui._crestGlowMode = crestMode
		if crestMode == "r14" then
			if ui.crestHalo then ui.crestHalo:SetVertexColor(1.0, 0.84, 0.24, 0.42) end
			SetBackdropBorder(ui.crestFrame, 1.0, 0.86, 0.30, 1.0)
		elseif crestMode == "cap" then
			if ui.crestHalo then ui.crestHalo:SetVertexColor(0.24, 0.92, 0.54, 0.36) end
			SetBackdropBorder(ui.crestFrame, 0.28, 0.90, 0.54, 0.96)
		else
			if ui.crestHalo then ui.crestHalo:SetVertexColor(theme.accent[1], theme.accent[2], theme.accent[3], 0.30) end
			SetBackdropBorder(ui.crestFrame, 0.74, 0.58, 0.24, 0.95)
		end
	end

	self:UpdateLiveStatusLine()

	local tab = db.activeTab or "overview"
	if not db.collapsed and tab == "overview" then
		-- Barras suaves con Lerp + gradiente horizontal + bordes de hito
		if (db.rankNumber or 0) >= 14 or st.isR14 then
			ui.barRank.value:SetText("|cff44ee66MAX (100%)|r")
			SetBarTarget(ui.barRank, 1, 1, false)
			SetBarFillGradient(ui.barRank, 1.0, 0.82, 0.22)
		else
			SetBarWithText(ui.barRank, st.rankCur, st.rankMax)
			SetBarFillGradient(ui.barRank, 0.92, 0.66, 0.16)
		end
		if st.seasonWeek and st.seasonWeeksTotal then
			ui.barCap.label:SetText(string.format("%s · |cffffcc33%s|r", L.WEEKLY_CAP, string.format(L.SEASON_WEEK_FMT, st.seasonWeek, st.seasonWeeksTotal)))
		else
			ui.barCap.label:SetText(L.WEEKLY_CAP)
		end
		if st.isCapped then
			ui.barCap.value:SetText(string.format("%s / %s |cff44ee66(100%% · OK)|r", NS.FormatNumber(st.totalPts), NS.FormatNumber(st.weeklyCap)))
			SetBarTarget(ui.barCap, st.totalPts, st.weeklyCap, false)
			SetBarFillGradient(ui.barCap, 0.22, 0.84, 0.48)
			SetBarBorderColor(ui.barCap, 0.26, 0.92, 0.54, 0.96)
			ui.barCap.label:SetTextColor(0.45, 0.95, 0.62)
		else
			SetBarWithText(ui.barCap, st.totalPts, st.weeklyCap)
			SetBarFillGradient(ui.barCap, theme.accent[1], theme.accent[2], theme.accent[3])
			SetBarBorderColor(ui.barCap, theme.border[1], theme.border[2], theme.border[3], 0.80)
			ui.barCap.label:SetTextColor(0.95, 0.84, 0.54)
		end
		SetBarQuestPreview(ui.barCap, st.totalPts, st.questBonus, st.weeklyCap)
		if st.isR14 then
			ui.barR14.value:SetText(string.format("%s / %s |cffffd100(100%% · MAX)|r", NS.FormatNumber(st.totalPts), NS.FormatNumber(st.r14Target)))
			SetBarTarget(ui.barR14, st.totalPts, st.r14Target, false)
			SetBarFillGradient(ui.barR14, 1.0, 0.82, 0.22)
			SetBarBorderColor(ui.barR14, 1.0, 0.84, 0.28, 0.98)
			SetBarBorderColor(ui.barRank, 1.0, 0.84, 0.28, 0.98)
		else
			SetBarWithText(ui.barR14, st.totalPts, st.r14Target)
			SetBarFillGradient(ui.barR14, theme.factionColor[1], theme.factionColor[2], theme.factionColor[3])
			SetBarBorderColor(ui.barR14, theme.border[1], theme.border[2], theme.border[3], 0.80)
			SetBarBorderColor(ui.barRank, theme.border[1], theme.border[2], theme.border[3], 0.80)
		end

		-- Semanales
		local pShort = L.PTS_SHORT or "p"
		local weeklyBorderState = "progress"
		local wantWeeklyPulse = (db.autoQuests and w.ready > 0) and true or false
		if ui.weeklyPulse then
			local playing = ui.weeklyPulse.IsPlaying and ui.weeklyPulse:IsPlaying()
			if wantWeeklyPulse and not playing then
				ui.weeklyPulse:Play()
			elseif not wantWeeklyPulse and playing then
				ui.weeklyPulse:Stop()
				ui.weeklyStripe:SetAlpha(1)
			end
		end
		if not db.autoQuests then
			weeklyBorderState = "manual"
			SetSolidColor(ui.weeklyStripe, 0.35, 0.75, 1.0, 1)
			ui.weeklyText:SetTextColor(0.55, 0.85, 1.0)
			ui.weeklyText:SetText(string.format(L.WEEKLY_MANUAL_FMT, st.effectiveQuests))
			ui.weeklyBadge:SetText((st.questBonus or 0) > 0 and string.format("-%s%s", NS.FormatNumber(st.questBonus), pShort) or ("0" .. pShort))
			ui.weeklyBadge:SetTextColor(0.45, 0.90, 0.55)
		elseif w.ready > 0 then
			weeklyBorderState = "ready"
			local readyQuest = nil
			for i = 1, #(w.activeList or {}) do
				if w.activeList[i] and w.activeList[i].ready then
					readyQuest = w.activeList[i]
					break
				end
			end
			local firstTitle = (readyQuest and readyQuest.title) or (w.activeList[1] and w.activeList[1].title) or L.WEEKLY_DEFAULT_TITLE
			SetSolidColor(ui.weeklyStripe, 1.0, 0.84, 0.16, 1)
			ui.weeklyText:SetTextColor(1.0, 0.88, 0.28)
			ui.weeklyText:SetText(string.format(L.WEEKLY_READY_FMT, firstTitle, w.readyPts or 0))
			ui.weeklyBadge:SetText(string.format("OK %d/%d", w.completed, w.target))
			ui.weeklyBadge:SetTextColor(1.0, 0.88, 0.28)
		elseif w.unpicked > 0 then
			weeklyBorderState = "unpicked"
			SetSolidColor(ui.weeklyStripe, 1.0, 0.58, 0.12, 1)
			ui.weeklyText:SetTextColor(1.0, 0.68, 0.24)
			if w.unpicked == 1 then
				local missPts = (w.unpickedPts and w.unpickedPts > 0) and w.unpickedPts or self.QUEST_PTS
				ui.weeklyText:SetText("[!] " .. string.format(L.WEEKLY_MISSING_ONE, missPts))
			else
				ui.weeklyText:SetText("[!] " .. string.format(L.WEEKLY_MISSING_MANY, w.unpicked, w.unpickedPts or 0))
			end
			ui.weeklyBadge:SetText(string.format("%d/%d", w.completed, w.target))
			ui.weeklyBadge:SetTextColor(1.0, 0.68, 0.24)
		elseif w.inProgress > 0 then
			weeklyBorderState = "progress"
			local q = nil
			for i = 1, #(w.activeList or {}) do
				if w.activeList[i] and not w.activeList[i].ready then
					q = w.activeList[i]
					break
				end
			end
			q = q or w.activeList[1]
			local rawTitle = (q and q.title) or ""
			local shortTitle = rawTitle ~= "" and rawTitle or L.WEEKLY_DEFAULT_TITLE
			shortTitle = string.gsub(shortTitle, "[Ss]emana ", "sem. ")
			shortTitle = string.gsub(shortTitle, "[Ww]eek ", "wk. ")
			shortTitle = string.gsub(shortTitle, "[Ww]oche ", "Wo. ")
			shortTitle = string.gsub(shortTitle, "[Ss]emaine ", "sem. ")
			shortTitle = string.gsub(shortTitle, "[Ss]ettimana ", "sett. ")
			local label = q and (q.progress and (shortTitle .. " (" .. q.progress .. ")") or shortTitle) or L.WEEKLY_DEFAULT_TITLE
			SetSolidColor(ui.weeklyStripe, theme.accent[1], theme.accent[2], theme.accent[3], 1)
			ui.weeklyText:SetTextColor(theme.glow[1], theme.glow[2], theme.glow[3])
			ui.weeklyText:SetText(string.format(L.WEEKLY_PROG_FMT, label))
			ui.weeklyBadge:SetText(string.format("-%s%s", NS.FormatNumber(w.totalPendingPts or 0), pShort))
			ui.weeklyBadge:SetTextColor(0.85, 0.90, 0.96)
		else
			weeklyBorderState = "done"
			SetSolidColor(ui.weeklyStripe, 0.22, 0.84, 0.45, 1)
			ui.weeklyText:SetTextColor(0.38, 0.92, 0.56)
			ui.weeklyText:SetText(string.format(L.WEEKLY_DONE_FMT, w.completed, w.target))
			ui.weeklyBadge:SetText(NS.FormatResetCountdown(w.secUntilReset))
			ui.weeklyBadge:SetTextColor(0.65, 0.72, 0.80)
		end
		if ui.weeklyCard and ui._weeklyBorderState ~= weeklyBorderState then
			ui._weeklyBorderState = weeklyBorderState
			if weeklyBorderState == "ready" then
				SetBackdropBorder(ui.weeklyCard, 1.0, 0.84, 0.24, 0.90)
			elseif weeklyBorderState == "unpicked" then
				SetBackdropBorder(ui.weeklyCard, 1.0, 0.58, 0.16, 0.85)
			elseif weeklyBorderState == "done" then
				SetBackdropBorder(ui.weeklyCard, 0.26, 0.86, 0.50, 0.72)
			elseif weeklyBorderState == "manual" then
				SetBackdropBorder(ui.weeklyCard, 0.35, 0.75, 1.0, 0.72)
			else
				SetBackdropBorder(ui.weeklyCard, theme.border[1], theme.border[2], theme.border[3], 0.72)
			end
		end

		-- Grid KPI 2x2 con colores semanticos, Tira HK Totales y Proyeccion
		ui.kpiWR.value:SetText(st.hasRealWR and string.format("%.0f%% (%d %s)", st.wrPct, st.totalMatches, L.BG_SHORT) or string.format("%.0f%% (%s)", st.wrPct, L.EST_TAG))
		if st.wrPct >= 55 then
			ui.kpiWR.value:SetTextColor(0.38, 0.94, 0.56)
		elseif st.wrPct >= 45 then
			ui.kpiWR.value:SetTextColor(1.0, 0.86, 0.36)
		else
			ui.kpiWR.value:SetTextColor(1.0, 0.48, 0.42)
		end
		ui.kpiTime.value:SetText(string.format("%s%s / %s%s",
			NS.FormatMin(st.queueMin), st.hasRealQueue and "" or "*",
			NS.FormatMin(st.matchMin), st.hasRealMatch and "" or "*"))
		ui.kpiRate.value:SetText(string.format("%.0f/%s · %.0f/h", st.avgPts, L.BG_SHORT, st.ptsPerHour))
		ui.kpiRate.value:SetTextColor(0.50, 0.94, 0.78)
		ui.kpiMode.value:SetText(string.format("%s · %.1fh/%s", db.bonusMode and L.MODE_BONUS_SHORT or L.MODE_NORMAL_SHORT, st.hoursPerDay, L.DAY_SHORT or "d"))
		local bonusOn = db.bonusMode and true or false
		if bonusOn then
			ui.kpiMode.value:SetTextColor(1.0, 0.84, 0.32)
		else
			ui.kpiMode.value:SetTextColor(0.90, 0.94, 1.0)
		end
		if ui.kpiMode._bonusGlowState ~= bonusOn then
			ui.kpiMode._bonusGlowState = bonusOn
			if ui.kpiMode.dot then
				if bonusOn then
					SetSolidColor(ui.kpiMode.dot, 1.0, 0.82, 0.24, 1)
				else
					SetSolidColor(ui.kpiMode.dot, theme.glow[1], theme.glow[2], theme.glow[3], 0.90)
				end
			end
			if ui.kpiMode.topLine then
				if bonusOn then
					ApplyGradient(ui.kpiMode.topLine, "HORIZONTAL", 1.0, 0.78, 0.18, 0.85, 1.0, 0.90, 0.42, 0.45)
					SetBackdropBorder(ui.kpiMode, 0.88, 0.70, 0.24, 0.88)
				else
					ApplyGradient(ui.kpiMode.topLine, "HORIZONTAL", theme.accent[1], theme.accent[2], theme.accent[3], 0.65, 0.96, 0.80, 0.30, 0.35)
					SetBackdropBorder(ui.kpiMode, theme.border[1], theme.border[2], theme.border[3], 0.68)
				end
			end
		end

		if ui.hkStripLeft then
			ui.hkStripLeft:SetText(string.format("%s: |cffffcc33%s|r · %s %s · %s %s · %s %s",
				L.HK_SHORT, NS.FormatNumber(st.hkLifetime),
				L.TODAY_SHORT, NS.FormatNumber(st.hkToday),
				L.YESTERDAY_SHORT, NS.FormatNumber(st.hkYesterday),
				L.WEEK_SHORT, NS.FormatNumber(st.hkWeek)))
			if st.capInc > 0 then
				ui.hkStripRight:SetText(string.format(L.CAP_INC_SHORT, NS.FormatNumber(st.capInc)))
			elseif (st.highestRankNumber or 0) > 0 then
				ui.hkStripRight:SetText(string.format(L.MAX_RANK_SHORT, st.highestRankNumber))
			else
				ui.hkStripRight:SetText(string.format("%d%s-%d%s", st.wins, L.W_SHORT, st.losses, L.L_SHORT))
			end
		end

		ui.estRank.value:SetText(FormatGoalEstimate(st.nextRank, false, L.DONE))
		ui.estCap.value:SetText(FormatGoalEstimate(st.cap, true, L.CAPPED_LABEL or L.DONE))
		ui.estR14.value:SetText(FormatGoalEstimate(st.r14, true, L.DONE))

		if st.weeksToR14Cap and st.r14.net > 0 then
			ui.estFoot:SetText(string.format(L.EST_FOOT_CAP_FMT,
				st.weeksToR14Cap, NS.FormatNumber(st.capInc), NS.FormatResetCountdown(w.secUntilReset)))
		else
			ui.estFoot:SetText(string.format(L.EST_FOOT_HK_FMT,
				NS.FormatResetCountdown(w.secUntilReset), NS.FormatNumber(st.hkLifetime), NS.FormatNumber(st.hkToday), NS.FormatNumber(st.hkWeek)))
		end
	elseif not db.collapsed and tab == "history" then
		RefreshHistoryTab(st, db)
	elseif not db.collapsed and tab == "settings" then
		ui.modeBtn.text:SetText((db.bonusMode and L.MODE_BONUS or L.MODE_NORMAL) .. (db.autoMode and " [A]" or ""))
		ui.modeBtn.text:SetTextColor(db.bonusMode and 1.0 or 0.92, db.bonusMode and 0.82 or 0.92, db.bonusMode and 0.25 or 0.94)

		if st.isAllRealAuto then
			ui.sourceBtn.text:SetText(L.STATS_REAL)
			ui.sourceBtn.text:SetTextColor(0.35, 0.88, 0.55)
		elseif st.isAnyRealAuto then
			ui.sourceBtn.text:SetText(L.STATS_MIXED or L.STATS_MANUAL)
			ui.sourceBtn.text:SetTextColor(1.0, 0.82, 0.28)
		else
			ui.sourceBtn.text:SetText(L.STATS_MANUAL)
			ui.sourceBtn.text:SetTextColor(0.45, 0.82, 1.0)
		end

		local embOn = (db.embedPvP ~= false)
		ui.embedBtn.text:SetText(L.EMBED_LABEL .. ": " .. (embOn and "|cff44ee66ON|r" or "|cffff6655OFF|r"))

		local mmOn = not (db.minimap and db.minimap.hide)
		ui.minimapBtnOpt.text:SetText(L.MINIMAP_LABEL .. ": " .. (mmOn and "|cff44ee66ON|r" or "|cffff6655OFF|r"))

		if ui.langBtn then
			local dispLang = NS.GetLanguageDisplayName and NS:GetLanguageDisplayName(db.language) or tostring(db.language or "auto")
			ui.langBtn.text:SetText(L.LANG_LABEL .. ": " .. dispLang)
		end
		if ui.soundBtn then
			local sndOn = (db.soundAlerts ~= false)
			ui.soundBtn.text:SetText(L.ALERTS_LABEL .. ": " .. (sndOn and "|cff44ee66ON|r" or "|cffff6655OFF|r"))
		end
		if ui.scaleBtn then
			local scPct = math.floor(NS.Clamp(tonumber(db.uiScale) or 1.0, 0.75, 1.35) * 100 + 0.5)
			ui.scaleBtn.text:SetText(L.SCALE_LABEL .. ": " .. tostring(scPct) .. "%")
			if scPct ~= 100 then
				ui.scaleBtn.text:SetTextColor(1.0, 0.86, 0.34)
			else
				ui.scaleBtn.text:SetTextColor(0.92, 0.94, 0.98)
			end
		end

		ui.qAutoBtn.text:SetText(db.autoQuests and L.QUESTS_AUTO or L.QUESTS_MAN)
		ui.qAutoBtn.text:SetTextColor(db.autoQuests and 0.35 or 0.45, db.autoQuests and 0.90 or 0.82, db.autoQuests and 0.55 or 1.0)
		ui.questVal:SetText(tostring(st.effectiveQuests))
		ui.questSub:SetText((st.questBonus or 0) > 0 and string.format("(-%s)", NS.FormatNumber(st.questBonus)) or "(0)")

		ui.stepWR.value:SetText(string.format("%.0f%%", st.wrPct))
		StyleAutoPill(ui.stepWR.autoBtn, st.autoWR, st.hasRealWR)

		ui.stepQueue.value:SetText(NS.FormatMin(st.queueMin))
		StyleAutoPill(ui.stepQueue.autoBtn, st.autoQueue, st.hasRealQueue)

		ui.stepMatch.value:SetText(NS.FormatMin(st.matchMin))
		StyleAutoPill(ui.stepMatch.autoBtn, st.autoMatch, st.hasRealMatch)

		ui.stepHours.value:SetText(string.format("%.1fh", st.hoursPerDay))
		StyleAutoPill(ui.stepHours.autoBtn, (db.autoHours ~= false), st.usingAutoHours)

		if ui.simRate then
			ui.simRate:SetText(string.format(L.SIM_RATE_FMT, st.cycleMin, st.avgPts, L.BG_SHORT, st.ptsPerHour))
			ui.simCapVal:SetText(FormatGoalEstimate(st.cap, true, L.CAPPED_LABEL or L.DONE))
			ui.simR14Val:SetText(FormatGoalEstimate(st.r14, true, L.DONE))
		end
	end

	EnsurePvPToggleButton(theme)
	UpdatePvPToggleLabel()
	if self.UpdateMinimapButton then self:UpdateMinimapButton() end
	if self.RefreshPvPEmbed then self:RefreshPvPEmbed(st) end
end

local toastFrame = nil

local function ShowMilestoneToast(titleText, subText, iconPath, r, g, b, forceShow)
	local db = NS:EnsureDB()
	if (not forceShow and db.soundAlerts == false) or not _G.UIParent then return end
	if not toastFrame then
		local tf = CreateFrame("Frame", "WarlordRankToast", _G.UIParent)
		tf:SetSize(304, 54)
		tf:SetPoint("TOP", _G.UIParent, "TOP", 0, -135)
		tf:SetFrameStrata("DIALOG")
		tf:EnableMouse(false)
		ApplyCardBackdrop(tf, { 0.06, 0.055, 0.09, 0.96 }, { 0.025, 0.025, 0.045, 0.98 }, { 0.88, 0.70, 0.28 }, 0.96)
		AddCornerAccents(tf, 1.0, 0.86, 0.34, 0.95, 6)

		local trim = tf:CreateTexture(nil, "ARTWORK", nil, 2)
		trim:SetPoint("TOPLEFT", 1, -1)
		trim:SetPoint("TOPRIGHT", -1, -1)
		trim:SetHeight(2)
		tf.trim = trim

		local botTrim = tf:CreateTexture(nil, "ARTWORK", nil, 2)
		botTrim:SetPoint("BOTTOMLEFT", 1, 1)
		botTrim:SetPoint("BOTTOMRIGHT", -1, 1)
		botTrim:SetHeight(1)
		tf.botTrim = botTrim

		local iconBg = CreateFrame("Frame", nil, tf)
		iconBg:SetSize(36, 36)
		iconBg:SetPoint("LEFT", 10, 0)
		ApplyCardBackdrop(iconBg, { 0.03, 0.03, 0.05, 0.96 }, { 0.02, 0.02, 0.03, 0.98 }, { 0.88, 0.70, 0.28 }, 0.95)
		local ico = iconBg:CreateTexture(nil, "ARTWORK")
		ico:SetPoint("TOPLEFT", 2, -2)
		ico:SetPoint("BOTTOMRIGHT", -2, 2)
		ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		tf.icon = ico

		local ttl = MakeText(tf, "GameFontNormal", "LEFT")
		ttl:SetPoint("TOPLEFT", iconBg, "TOPRIGHT", 10, -3)
		ttl:SetPoint("TOPRIGHT", -10, -11)
		tf.title = ttl

		local sub = MakeText(tf, "GameFontHighlightSmall", "LEFT")
		sub:SetPoint("TOPLEFT", ttl, "BOTTOMLEFT", 0, -3)
		sub:SetPoint("TOPRIGHT", -10, -28)
		sub:SetTextColor(0.88, 0.92, 0.96)
		tf.sub = sub

		if tf.CreateAnimationGroup then
			local ag = tf:CreateAnimationGroup()
			local aIn = ag:CreateAnimation("Alpha")
			aIn:SetFromAlpha(0)
			aIn:SetToAlpha(1)
			aIn:SetDuration(0.25)
			aIn:SetOrder(1)
			local aOut = ag:CreateAnimation("Alpha")
			aOut:SetFromAlpha(1)
			aOut:SetToAlpha(0)
			aOut:SetStartDelay(4.0)
			aOut:SetDuration(0.65)
			aOut:SetOrder(2)
			ag:SetScript("OnFinished", function() tf:Hide() end)
			tf.anim = ag
		end
		tf:Hide()
		toastFrame = tf
	end

	local cr, cg, cb = r or 1.0, g or 0.84, b or 0.28
	SetBackdropBorder(toastFrame, cr, cg, cb, 0.96)
	ApplyGradient(toastFrame.trim, "HORIZONTAL", cr, cg, cb, 0.95, 1.0, 0.92, 0.45, 0.95)
	if toastFrame.botTrim then
		ApplyGradient(toastFrame.botTrim, "HORIZONTAL", 1.0, 0.92, 0.45, 0.65, cr, cg, cb, 0.65)
	end
	toastFrame.title:SetText(titleText or "")
	toastFrame.title:SetTextColor(cr, cg, cb)
	toastFrame.sub:SetText(subText or "")
	local theme = NS:GetTheme()
	toastFrame.icon:SetTexture(iconPath or NS.BRAND_ICON or theme.crestFallback)
	if not toastFrame.icon:GetTexture() then
		toastFrame.icon:SetTexture(NS.BRAND_ICON or theme.crestFallback)
	end

	if toastFrame.anim then
		if toastFrame.anim.IsPlaying and toastFrame.anim:IsPlaying() then
			toastFrame.anim:Stop()
		end
		toastFrame:SetAlpha(1)
		toastFrame:Show()
		toastFrame.anim:Play()
	else
		toastFrame:SetAlpha(1)
		toastFrame:Show()
		if _G.C_Timer and type(_G.C_Timer.After) == "function" then
			_G.C_Timer.After(4.5, function()
				if toastFrame then toastFrame:Hide() end
			end)
		end
	end
end

function NS:TriggerRankCelebration(rankNum, rankName, forceShow)
	if self.frame and self.frame:IsShown() and ui.crestFlash then
		TriggerFlash(ui.crestFlash, ui.crestFlashAnim)
	end
	local db = self:EnsureDB()
	local L = self.L
	local rNum = tonumber(rankNum) or tonumber(db.rankNumber) or 0
	local rName = (type(rankName) == "string" and rankName ~= "" and rankName) or tostring(db.rankName or "")
	local rIcon = (rNum > 0 and self.GetRankIconPath) and self:GetRankIconPath(rNum) or nil
	ShowMilestoneToast(
		NS.DISPLAY_NAME or "WarlordRank Forever",
		string.format(L.MILESTONE_RANK_UP_FMT, rNum, rName),
		rIcon,
		1.0, 0.84, 0.28,
		forceShow
	)
end

function NS:TriggerCapCelebration(tot, cap)
	if self.frame and self.frame:IsShown() and ui.barCap and ui.barCap.flashTex then
		TriggerFlash(ui.barCap.flashTex, ui.barCap.flashAnim)
	end
	local db = self:EnsureDB()
	local L = self.L
	local tVal = tonumber(tot) or tonumber(db.totalPoints) or 0
	local cVal = tonumber(cap) or tonumber(db.weeklyCap) or 8400
	ShowMilestoneToast(
		L.CAPPED_LABEL or L.WEEKLY_CAP,
		string.format(L.MILESTONE_CAP_FMT, NS.FormatNumber(tVal), NS.FormatNumber(cVal)),
		NS.BRAND_ICON,
		0.32, 0.92, 0.56
	)
end

local function ShowRankRoadmapTooltip(anchorFrame, anchorDir)
	if not GameTooltip then return end
	local db = NS:EnsureDB()
	if NS.SanitizeWeeklyCap then NS:SanitizeWeeklyCap(db, "roadmap") end
	local L = NS.L
	local curRank = math.max(0, tonumber(db.rankNumber) or 0)
	local totalPts = math.max(0, tonumber(db.totalPoints) or 0)
	local weeklyCap = math.max(1, tonumber(db.weeklyCap) or 8400)
	local pShort = L.PTS_SHORT or "p"

	GameTooltip:SetOwner(anchorFrame, GetSmartAnchor(anchorFrame, anchorDir or "ANCHOR_RIGHT"))
	GameTooltip:ClearLines()
	GameTooltip:AddLine(L.TT_ROADMAP_TITLE, 1.0, 0.84, 0.28)
	GameTooltip:AddLine(L.TT_ROADMAP_LEGEND, 0.70, 0.74, 0.82)
	GameTooltip:AddLine(" ")

	local cum = 0
	for i = 1, #NS.RANK_TABLE do
		local row = NS.RANK_TABLE[i]
		local req = NS:GetExpectedRankMax(i - 1)
		local reqStr = NS.FormatNumber(req)
		cum = cum + req
		local wkStr = string.format(L.WEEK_NUM_SHORT, row.week)
		local lr, lg, lb, rr, rg, rb, leftStr, rightStr
		if i <= curRank then
			lr, lg, lb, rr, rg, rb = 0.35, 0.90, 0.52, 0.45, 0.86, 0.58
			leftStr = string.format("[OK] R%02d (+%s)", i, reqStr)
			rightStr = string.format("%s · %s", NS.FormatNumber(cum), wkStr)
		elseif i == (curRank + 1) then
			lr, lg, lb, rr, rg, rb = 1.0, 0.86, 0.28, 1.0, 0.90, 0.42
			leftStr = string.format("> R%02d (+%s)", i, reqStr)
			rightStr = string.format("%s · -%s%s (%s)", NS.FormatNumber(cum), NS.FormatNumber(math.max(0, cum - totalPts)), pShort, wkStr)
		elseif cum <= weeklyCap then
			lr, lg, lb, rr, rg, rb = 0.85, 0.90, 0.98, 0.78, 0.86, 0.96
			leftStr = string.format("  R%02d (+%s)", i, reqStr)
			rightStr = string.format("%s · %s", NS.FormatNumber(cum), wkStr)
		else
			local is14 = (i == 14)
			lr, lg, lb = is14 and 0.95 or 0.58, is14 and 0.78 or 0.62, is14 and 0.34 or 0.70
			rr, rg, rb = lr, lg, lb
			leftStr = string.format("  R%02d (+%s)", i, reqStr)
			rightStr = string.format("%s · %s", NS.FormatNumber(cum), wkStr)
		end
		GameTooltip:AddDoubleLine(leftStr, rightStr, lr, lg, lb, rr, rg, rb)
		if weeklyCap < 24750 and cum <= weeklyCap and i < #NS.RANK_TABLE then
			local nextReq = NS:GetExpectedRankMax(i)
			if (cum + nextReq) > weeklyCap then
				local wkIdx = NS.GetSeasonWeekForCap and NS:GetSeasonWeekForCap(weeklyCap) or 1
				local wkTag = string.format(L.SEASON_WEEK_FMT, wkIdx, #(NS.SEASON_CAPS or {}))
				GameTooltip:AddLine(string.format(L.ROADMAP_CAP_LINE_FMT, NS.FormatNumber(weeklyCap), wkTag), 1.0, 0.82, 0.24)
			end
		end
	end

	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.TT_ROADMAP_HINT, 0.55, 0.82, 1.0)
	GameTooltip:Show()
end
UI.ShowRankRoadmapTooltip = ShowRankRoadmapTooltip

local function ShowTooltip(selfFrame)
	if not GameTooltip then return end
	local db = NS:EnsureDB()
	local L = NS.L
	local st = NS:ComputeStats()
	local theme = NS:GetTheme()
	local w = st.weekly

	GameTooltip:SetOwner(selfFrame, GetSmartAnchor(selfFrame, "ANCHOR_RIGHT"))
	GameTooltip:ClearLines()
	GameTooltip:AddLine("|cff" .. theme.classHex .. "Warlord|r|cffffcc33Rank|r |cff55ccffForever|r v" .. NS.VERSION .. " · " .. theme.className)

	local rankTitle = (db.rankNumber or 0) > 0 and string.format(L.RANK_FMT, db.rankNumber, db.rankName or "") or L.RANK_UNKNOWN
	GameTooltip:AddDoubleLine(L.TT_CUR, rankTitle, 0.8, 0.8, 0.8, 1, 0.82, 0.25)
	GameTooltip:AddDoubleLine(L.R14_GOAL .. ":", string.format("%s / %s", NS.FormatNumber(st.totalPts), NS.FormatNumber(st.r14Target)), 0.8, 0.8, 0.8, 1, 1, 1)
	local capRight = string.format("%s / %s (%s %s)", NS.FormatNumber(st.totalPts), NS.FormatNumber(st.weeklyCap), L.RESET_SHORT, NS.FormatResetCountdown(w.secUntilReset))
	if st.seasonWeek and st.seasonWeeksTotal then
		capRight = string.format("%s · %s", capRight, string.format(L.SEASON_WEEK_FMT, st.seasonWeek, st.seasonWeeksTotal))
	end
	GameTooltip:AddDoubleLine(L.WEEKLY_CAP .. ":", capRight, 0.8, 0.8, 0.8, 1, 1, 1)
	if st.capInc > 0 then
		GameTooltip:AddDoubleLine(L.TT_CAP_INC, "+" .. NS.FormatNumber(st.capInc), 0.8, 0.8, 0.8, 0.4, 0.9, 0.5)
	end
	GameTooltip:AddDoubleLine(L.HK_LIFETIME, string.format("%s (%s %s · %s %s)", NS.FormatNumber(st.hkLifetime), L.TODAY_SHORT, NS.FormatNumber(st.hkToday), L.WEEK_SHORT, NS.FormatNumber(st.hkWeek)), 0.8, 0.8, 0.8, 0.95, 0.85, 0.5)
	if ((st.todayWins or 0) + (st.todayLosses or 0)) > 0 then
		local pShort = L.PTS_SHORT or "p"
		GameTooltip:AddDoubleLine(L.HK_TODAY, string.format("%d%s-%d%s (+%s%s)", st.todayWins, L.W_SHORT, st.todayLosses, L.L_SHORT, NS.FormatNumber(st.todayPts or 0), pShort), 0.8, 0.8, 0.8, 0.45, 0.90, 1.0)
	end
	GameTooltip:AddDoubleLine(L.QUESTS_LABEL, string.format("%d/%d (-%s %s)", w.completed, w.target, NS.FormatNumber(st.questBonus), L.PTS_UNIT or "pts"), 0.8, 0.8, 0.8, 1, 0.85, 0.3)
	GameTooltip:AddDoubleLine(L.KPI_PACE .. ":", string.format("%.1fh/%s (%s) · %d", st.hoursPerDay, L.DAY_SHORT or "d", st.usingAutoHours and L.MEASURED_TAG or L.BASE_TAG, st.queueSamples or 0), 0.8, 0.8, 0.8, 0.4, 0.85, 1)
	local bonusBG = NS.GetActiveBonusBGName and NS:GetActiveBonusBGName() or nil
	if bonusBG and bonusBG ~= "" then
		GameTooltip:AddDoubleLine(L.TT_BONUS_BG_LABEL, bonusBG, 0.8, 0.8, 0.8, 1.0, 0.84, 0.28)
	end

	local lState, lMap, lElapsed = "idle", "", 0
	if NS.GetLivePrimaryStatus then
		lState, lMap, lElapsed = NS:GetLivePrimaryStatus()
	end
	if lState == "confirm" then
		GameTooltip:AddDoubleLine(L.TT_POP_READY, lMap .. " (" .. NS.FormatMMSS(lElapsed) .. ")", 0.8, 0.8, 0.8, 1, 0.84, 0.16)
	elseif lState == "active" then
		GameTooltip:AddDoubleLine(L.TT_IN_BG .. ":", lMap .. " (" .. NS.FormatMMSS(lElapsed) .. ")", 0.8, 0.8, 0.8, 0.98, 0.42, 0.34)
	elseif lState == "queued" then
		GameTooltip:AddDoubleLine(L.TT_IN_QUEUE .. ":", lMap .. " (" .. NS.FormatMMSS(lElapsed) .. ")", 0.8, 0.8, 0.8, 0.40, 0.85, 1.0)
	end

	if st.avIgnored > 0 then
		GameTooltip:AddLine(string.format(L.AV_IGNORED_FMT, tostring(st.avIgnored)), 0.65, 0.65, 0.68)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(string.format(L.CREDITS_LINE or "By %s · Character: %s", NS.BATTLETAG, NS.CHARACTER_CREDIT), 0.78, 0.72, 0.45)
	GameTooltip:AddLine(L.HELP_LINE, 0.65, 0.75, 0.85, true)
	GameTooltip:Show()
end

function NS:ToggleUI()
	local db = self:EnsureDB()
	if not self.frame then return end

	if db.docked then
		if FindPvPAnchor() then
			db.shown = not db.shown
			self:UpdateDockLayout()
		else
			db.docked = false
			db.shown = true
			self:UpdateDockLayout()
			self:RefreshUI()
			self.Print(self.L.DOCK_OFF)
		end
	else
		db.shown = not db.shown
		self:UpdateDockLayout()
	end
end

-- Boton ligero y arrastrable en el Minimapa (cero librerias externas)
local MINIMAP_SHAPES = {
	["ROUND"]                 = { true, true, true, true },
	["SQUARE"]                = { false, false, false, false },
	["CORNER-TOPLEFT"]        = { false, false, false, true },
	["CORNER-TOPRIGHT"]       = { false, false, true, false },
	["CORNER-BOTTOMLEFT"]     = { false, true, false, false },
	["CORNER-BOTTOMRIGHT"]    = { true, false, false, false },
	["SIDE-LEFT"]             = { false, true, false, true },
	["SIDE-RIGHT"]            = { true, false, true, false },
	["SIDE-TOP"]              = { false, false, true, true },
	["SIDE-BOTTOM"]           = { true, true, false, false },
	["TRICORNER-TOPLEFT"]     = { false, true, true, true },
	["TRICORNER-TOPRIGHT"]    = { true, false, true, true },
	["TRICORNER-BOTTOMLEFT"]  = { true, true, false, true },
	["TRICORNER-BOTTOMRIGHT"] = { true, true, true, false },
}

local function UpdateMinimapButtonPosition()
	if not minimapBtn or not _G.Minimap then return end
	local db = NS:EnsureDB()
	local mm = db.minimap
	local angle = math.rad(mm and mm.angle or 220)
	local cosA, sinA = math.cos(angle), math.sin(angle)
	local q = 1
	if cosA < 0 then q = q + 1 end
	if sinA > 0 then q = q + 2 end
	local r = (_G.Minimap.GetWidth and ((_G.Minimap:GetWidth() or 140) * 0.5 + 10)) or 80
	if r < 75 then r = 80 end
	local shape = (_G.GetMinimapShape and _G.GetMinimapShape()) or "ROUND"
	local quad = MINIMAP_SHAPES[shape] or MINIMAP_SHAPES.ROUND
	local x, y
	if quad[q] then
		x, y = cosA * r, sinA * r
	else
		local diag = math.sqrt(2 * (r * r)) - 10
		x = math.max(-r, math.min(cosA * diag, r))
		y = math.max(-r, math.min(sinA * diag, r))
	end
	minimapBtn:ClearAllPoints()
	minimapBtn:SetPoint("CENTER", _G.Minimap, "CENTER", x, y)
end

local function ShowMinimapTooltip(btn)
	if not GameTooltip then return end
	local db = NS:EnsureDB()
	local L = NS.L
	local st = NS:ComputeStats()
	local theme = NS:GetTheme()
	local w = st.weekly
	local state, mapName, elapsed = "idle", "", 0
	if NS.GetLivePrimaryStatus then
		state, mapName, elapsed = NS:GetLivePrimaryStatus()
	end

	GameTooltip:SetOwner(btn, GetSmartAnchor(btn, "ANCHOR_LEFT"))
	GameTooltip:ClearLines()
	GameTooltip:AddLine("|cff" .. theme.classHex .. "Warlord|r|cffffcc33Rank|r |cff55ccffForever|r v" .. NS.VERSION .. " · " .. theme.className)
	local rankTitle = (db.rankNumber or 0) > 0 and string.format(L.RANK_FMT, db.rankNumber, db.rankName or "") or L.RANK_UNKNOWN
	GameTooltip:AddDoubleLine(L.TT_CUR, rankTitle, 0.8, 0.8, 0.8, 1, 0.84, 0.28)
	local nextRankText = ((db.rankNumber or 0) >= 14 or st.isR14)
		and "|cff44ee66MAX (100%)|r"
		or string.format("%s / %s", NS.FormatNumber(st.rankCur), NS.FormatNumber(st.rankMax))
	GameTooltip:AddDoubleLine(L.NEXT_RANK .. ":", nextRankText, 0.8, 0.8, 0.8, 1, 1, 1)
	GameTooltip:AddDoubleLine(L.WEEKLY_CAP .. ":", string.format("%s / %s (%.0f%%)", NS.FormatNumber(st.totalPts), NS.FormatNumber(st.weeklyCap), (st.totalPts * 100 / math.max(1, st.weeklyCap))), 0.8, 0.8, 0.8, 0.45, 0.90, 1.0)
	GameTooltip:AddDoubleLine(L.R14_GOAL .. ":", string.format("%s / %s (%d %s)", NS.FormatNumber(st.totalPts), NS.FormatNumber(st.r14Target), st.r14.bgs, L.BG_SHORT), 0.8, 0.8, 0.8, 1, 0.88, 0.45)
	GameTooltip:AddDoubleLine(L.HK_LIFETIME, string.format("%s (%s %s)", NS.FormatNumber(st.hkLifetime), L.TODAY_SHORT, NS.FormatNumber(st.hkToday)), 0.8, 0.8, 0.8, 1, 0.86, 0.30)
	if ((st.todayWins or 0) + (st.todayLosses or 0)) > 0 then
		GameTooltip:AddDoubleLine(L.HK_TODAY, string.format("%d%s-%d%s (+%s%s)", st.todayWins, L.W_SHORT, st.todayLosses, L.L_SHORT, NS.FormatNumber(st.todayPts or 0), L.PTS_SHORT or "p"), 0.8, 0.8, 0.8, 0.45, 0.90, 1.0)
	end

	if state == "confirm" then
		GameTooltip:AddDoubleLine(L.TT_POP_READY, mapName .. " (" .. NS.FormatMMSS(elapsed) .. ")", 0.8, 0.8, 0.8, 1, 0.84, 0.16)
	elseif state == "active" then
		GameTooltip:AddDoubleLine(L.TT_IN_BG .. ":", mapName .. " (" .. NS.FormatMMSS(elapsed) .. ")", 0.8, 0.8, 0.8, 0.98, 0.42, 0.34)
	elseif state == "queued" then
		GameTooltip:AddDoubleLine(L.TT_IN_QUEUE .. ":", mapName .. " (" .. NS.FormatMMSS(elapsed) .. ")", 0.8, 0.8, 0.8, 0.40, 0.85, 1.0)
	end

	local wStr = (w.ready > 0 and string.format("|cff44ee66%d %s|r", w.ready, L.WEEKLY_TT_READY_TAG))
		or (w.unpicked > 0 and string.format("|cffff9933%s (%d/%d)|r", L.EMB_WEEKLY_MISSING, w.completed, w.target))
		or string.format("%d/%d (%s %s)", w.completed, w.target, L.RESET_SHORT, NS.FormatResetCountdown(w.secUntilReset))
	GameTooltip:AddDoubleLine(L.WEEKLY_TT_STATE, wStr, 0.8, 0.8, 0.8, 1, 1, 1)
	if st.cap.net > 0 and (w.secUntilReset or 0) > 3600 then
		local reqH = st.cap.hours / (w.secUntilReset / 86400)
		local pr, pg, pb = 0.35, 0.92, 0.55
		if reqH > st.hoursPerDay * 1.5 then
			pr, pg, pb = 1.0, 0.42, 0.35
		elseif reqH > st.hoursPerDay then
			pr, pg, pb = 1.0, 0.80, 0.25
		end
		GameTooltip:AddDoubleLine(L.TT_CAP_PACE_NEED, string.format("%.1fh/%s", reqH, L.DAY_SHORT or "d"), 0.8, 0.8, 0.8, pr, pg, pb)
	end
	local bonusBG = NS.GetActiveBonusBGName and NS:GetActiveBonusBGName() or nil
	if bonusBG and bonusBG ~= "" then
		GameTooltip:AddDoubleLine(L.TT_BONUS_BG_LABEL, bonusBG, 0.8, 0.8, 0.8, 1.0, 0.84, 0.28)
	end

	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.TT_MM_LEFT, 0.55, 0.85, 1.0)
	GameTooltip:AddLine(L.TT_MM_SHIFT, 0.55, 0.85, 1.0)
	GameTooltip:AddLine(L.TT_MM_RIGHT, 0.55, 0.85, 1.0)
	GameTooltip:AddLine(L.TT_MM_DRAG, 0.72, 0.74, 0.78)
	GameTooltip:Show()
end

function NS:UpdateMinimapBadge()
	if not minimapBtn or not minimapBtn.dot then return end
	local state = self.GetLivePrimaryStatus and self:GetLivePrimaryStatus() or "idle"
	local w = self:GetWeeklySummary()
	local pulseSpeed = nil
	if state == "confirm" or w.ready > 0 then
		SetSolidColor(minimapBtn.dot, 1.0, 0.84, 0.16, 1)
		minimapBtn.dot:Show()
		pulseSpeed = 0.42
	elseif state == "active" then
		SetSolidColor(minimapBtn.dot, 0.96, 0.30, 0.24, 1)
		minimapBtn.dot:Show()
		pulseSpeed = 0.75
	elseif state == "queued" then
		SetSolidColor(minimapBtn.dot, 0.25, 0.80, 1.0, 1)
		minimapBtn.dot:Show()
		pulseSpeed = 1.15
	elseif w.unpicked > 0 then
		SetSolidColor(minimapBtn.dot, 1.0, 0.58, 0.12, 1)
		minimapBtn.dot:Show()
	else
		minimapBtn.dot:Hide()
	end

	if minimapBtn.dotBg then
		minimapBtn.dotBg:SetShown(minimapBtn.dot:IsShown())
	end
	if minimapBtn.dotPulse then
		local playing = minimapBtn.dotPulse.IsPlaying and minimapBtn.dotPulse:IsPlaying()
		if pulseSpeed then
			if lastMinimapPulseSpeed ~= pulseSpeed or not playing then
				lastMinimapPulseSpeed = pulseSpeed
				SetPulseSpeed(minimapBtn.dotPulse, pulseSpeed)
				if not playing then minimapBtn.dotPulse:Play() end
			end
		else
			lastMinimapPulseSpeed = nil
			if playing then minimapBtn.dotPulse:Stop() end
			minimapBtn.dot:SetAlpha(1)
		end
	end
end

function NS:UpdateMinimapButton()
	if not minimapBtn then return end
	local db = self:EnsureDB()
	local theme = self:GetTheme()
	if db.minimap and db.minimap.hide then
		minimapBtn:Hide()
		return
	end
	local curRank = tonumber(db.rankNumber) or 0
	if lastMinimapRank ~= curRank then
		lastMinimapRank = curRank
		local rankIcon = self:GetRankIconPath(db.rankNumber)
		local validRank = rankIcon and (type(_G.GetFileIDFromPath) ~= "function" or _G.GetFileIDFromPath(rankIcon))
		minimapBtn.icon:SetTexture(validRank and rankIcon or (NS.BRAND_ICON or theme.crestFallback))
		if not minimapBtn.icon:GetTexture() then
			minimapBtn.icon:SetTexture(theme.crestFallback)
		end
	end
	local curAngle = (db.minimap and db.minimap.angle) or 220
	if lastMinimapAngle ~= curAngle or not minimapBtn:IsShown() then
		lastMinimapAngle = curAngle
		UpdateMinimapButtonPosition()
	end
	self:UpdateMinimapBadge()
	minimapBtn:Show()
end

local function CreateMinimapButton(theme)
	if minimapBtn or not _G.Minimap then return end
	local b = CreateFrame("Button", "WarlordRankMinimapButton", _G.Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")

	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetSize(20, 20)
	bg:SetPoint("CENTER")
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER")
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	icon:SetTexture(theme.crestFallback)
	if b.CreateMaskTexture and icon.AddMaskTexture then
		local mask = b:CreateMaskTexture()
		mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(icon)
		icon:AddMaskTexture(mask)
	end

	local ring = b:CreateTexture(nil, "OVERLAY")
	ring:SetSize(53, 53)
	ring:SetPoint("TOPLEFT")
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

	local dotBg = b:CreateTexture(nil, "OVERLAY", nil, 1)
	dotBg:SetSize(9, 9)
	dotBg:SetPoint("BOTTOMRIGHT", -3, 3)
	SetSolidColor(dotBg, 0, 0, 0, 0.82)
	dotBg:Hide()

	local dot = b:CreateTexture(nil, "OVERLAY", nil, 2)
	dot:SetSize(7, 7)
	dot:SetPoint("CENTER", dotBg, "CENTER", 0, 0)
	dot:Hide()

	b:SetScript("OnDragStart", function(selfBtn)
		selfBtn:LockHighlight()
		selfBtn:SetScript("OnUpdate", function()
			local mx, my = _G.Minimap:GetCenter()
			local cx, cy = GetCursorPosition()
			local scale = _G.Minimap:GetEffectiveScale() or 1
			if mx and my and cx and cy then
				local db = NS:EnsureDB()
				db.minimap = db.minimap or { hide = false, angle = 220 }
				db.minimap.angle = math.deg(math.atan2((cy / scale) - my, (cx / scale) - mx))
				lastMinimapAngle = db.minimap.angle
				UpdateMinimapButtonPosition()
			end
		end)
	end)

	b:SetScript("OnDragStop", function(selfBtn)
		selfBtn:UnlockHighlight()
		selfBtn:SetScript("OnUpdate", nil)
	end)
	b:SetScript("OnHide", function(selfBtn)
		selfBtn:UnlockHighlight()
		selfBtn:SetScript("OnUpdate", nil)
	end)

	b:SetScript("OnClick", function(_, mouseBtn)
		local db = NS:EnsureDB()
		if mouseBtn == "RightButton" then
			if NS.RunFullSync then NS:RunFullSync(true, true) end
		elseif IsShiftKeyDown and IsShiftKeyDown() then
			db.docked = not db.docked
			db.shown = true
			NS:UpdateDockLayout()
			NS:RefreshUI()
			NS.Print(db.docked and NS.L.DOCK_ON or NS.L.DOCK_OFF)
		else
			NS:ToggleUI()
		end
	end)

	b:SetScript("OnEnter", function(selfBtn) ShowMinimapTooltip(selfBtn) end)
	b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	b.icon = icon
	b.dotBg = dotBg
	b.dot = dot
	b.dotPulse = MakePulseAnim(dot, 0.25, 1.0, 0.55)
	minimapBtn = b
	NS.minimapBtn = b
end

function NS:InitUI()
	if self.frame then return end
	local db = self:EnsureDB()
	local L = self.L
	local theme = self:GetTheme()
	local ac, bd, hd, gl, fc = theme.accent, theme.border, theme.header, theme.glow, theme.factionColor

	local f = CreateFrame("Frame", "WarlordRankFrame", UIParent)
	f:SetSize(WIN_W, EXPANDED_H)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	ApplyCardBackdrop(f, { 0.05, 0.055, 0.085, 0.96 }, { 0.025, 0.028, 0.045, 0.98 }, bd, 0.92)
	AddCornerAccents(f, 0.82, 0.66, 0.28, 0.85, 7)
	if f.SetClipsChildren then f:SetClipsChildren(true) end

	-- Fade-in suave al abrir y pausa de crestPulse al ocultar
	local crestPulse = nil
	local function OnFrameShown()
		if crestPulse and not (crestPulse.IsPlaying and crestPulse:IsPlaying()) then
			crestPulse:Play()
		end
		if ui.barCap and ui.barCap.questPreview and ui.barCap.questPreview:IsShown() and ui.barCap.questPreviewPulse then
			if not (ui.barCap.questPreviewPulse.IsPlaying and ui.barCap.questPreviewPulse:IsPlaying()) then
				ui.barCap.questPreviewPulse:Play()
			end
		end
		local wSum = NS.GetWeeklySummary and NS:GetWeeklySummary() or nil
		if (db.autoQuests ~= false) and wSum and (wSum.ready or 0) > 0 and ui.weeklyPulse then
			if not (ui.weeklyPulse.IsPlaying and ui.weeklyPulse:IsPlaying()) then
				ui.weeklyPulse:Play()
			end
		end
		lastStatusState = nil
		if NS.UpdateLiveStatusLine then NS:UpdateLiveStatusLine() end
	end
	if f.CreateAnimationGroup then
		local fadeIn = f:CreateAnimationGroup()
		local alphaAnim = fadeIn:CreateAnimation("Alpha")
		alphaAnim:SetFromAlpha(0.15)
		alphaAnim:SetToAlpha(1.0)
		alphaAnim:SetDuration(0.14)
		f:SetScript("OnShow", function()
			fadeIn:Play()
			OnFrameShown()
		end)
	else
		f:SetScript("OnShow", OnFrameShown)
	end
	f:SetScript("OnHide", function()
		if crestPulse and crestPulse.IsPlaying and crestPulse:IsPlaying() then
			crestPulse:Stop()
		end
		if ui.barCap and ui.barCap.questPreviewPulse and ui.barCap.questPreviewPulse.IsPlaying and ui.barCap.questPreviewPulse:IsPlaying() then
			ui.barCap.questPreviewPulse:Stop()
		end
		if ui.weeklyPulse and ui.weeklyPulse.IsPlaying and ui.weeklyPulse:IsPlaying() then
			ui.weeklyPulse:Stop()
		end
		if ui.statusPulse and ui.statusPulse.IsPlaying and ui.statusPulse:IsPlaying() then
			ui.statusPulse:Stop()
		end
	end)

	f:SetScript("OnDragStart", function(selfFrame)
		if not db.docked then selfFrame:StartMoving() end
	end)
	f:SetScript("OnDragStop", function(selfFrame)
		if db.docked then return end
		selfFrame:StopMovingOrSizing()
		local p, _, rp, x, y = selfFrame:GetPoint()
		db.pos = { point = p or "CENTER", relPoint = rp or "CENTER", x = math.floor((x or 0) + 0.5), y = math.floor((y or 0) + 0.5) }
	end)
	f:SetScript("OnEnter", function(selfFrame) ShowTooltip(selfFrame) end)
	f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	-- Cabecera moderna con gradiente de clase y filete dorado
	local topAccent = f:CreateTexture(nil, "ARTWORK", nil, 2)
	topAccent:SetPoint("TOPLEFT", 1, -1)
	topAccent:SetPoint("TOPRIGHT", -1, -1)
	topAccent:SetHeight(2)
	ApplyGradient(topAccent, "HORIZONTAL", ac[1], ac[2], ac[3], 1, 0.96, 0.78, 0.28, 1)

	local botAccent = f:CreateTexture(nil, "ARTWORK", nil, 2)
	botAccent:SetPoint("BOTTOMLEFT", 1, 1)
	botAccent:SetPoint("BOTTOMRIGHT", -1, 1)
	botAccent:SetHeight(1)
	ApplyGradient(botAccent, "HORIZONTAL", 0.96, 0.78, 0.28, 0.55, ac[1], ac[2], ac[3], 0.55)

	local headerBg = f:CreateTexture(nil, "BACKGROUND", nil, 2)
	headerBg:SetPoint("TOPLEFT", 1, -3)
	headerBg:SetPoint("TOPRIGHT", -1, -3)
	headerBg:SetHeight(45)
	ApplyGradient(headerBg, "VERTICAL", 0.03, 0.035, 0.055, 0.98, hd[1] * 1.25, hd[2] * 1.25, hd[3] * 1.25, 0.98)

	local divider = f:CreateTexture(nil, "ARTWORK", nil, 2)
	divider:SetPoint("TOPLEFT", 1, -48)
	divider:SetPoint("TOPRIGHT", -1, -48)
	divider:SetHeight(1)
	ApplyGradient(divider, "HORIZONTAL", bd[1], bd[2], bd[3], 0.95, 0.72, 0.56, 0.24, 0.95)

	-- Crest circular con mascara + halo oro/clase animado
	local crestHalo = f:CreateTexture(nil, "ARTWORK", nil, 1)
	crestHalo:SetSize(48, 48)
	crestHalo:SetTexture("Interface\\Cooldown\\star4")
	if crestHalo.SetBlendMode then crestHalo:SetBlendMode("ADD") end
	crestHalo:SetVertexColor(ac[1], ac[2], ac[3], 0.30)

	local crestFrame = CreateFrame("Frame", nil, f)
	crestFrame:SetSize(32, 32)
	crestFrame:SetPoint("TOPLEFT", 9, -9)
	crestFrame:EnableMouse(true)
	crestHalo:SetPoint("CENTER", crestFrame, "CENTER", 0, 0)
	crestPulse = MakePulseAnim(crestHalo, 0.14, 0.36, 2.2)
	if crestPulse and f:IsShown() then crestPulse:Play() end
	ApplyCardBackdrop(crestFrame, { 0.04, 0.04, 0.07, 0.96 }, { 0.015, 0.015, 0.03, 0.98 }, { 0.74, 0.58, 0.24 }, 0.95)
	AddCornerAccents(crestFrame, 1.0, 0.84, 0.34, 0.90, 4)
	AttachHoverHighlight(crestFrame, 1.0, 0.88, 0.36, 0.16)
	crestFrame:SetScript("OnEnter", function(cf) ShowRankRoadmapTooltip(cf) end)
	crestFrame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	crestFrame:SetScript("OnMouseUp", function()
		if IsShiftKeyDown and IsShiftKeyDown() and NS.PrintRankTable then
			NS:PrintRankTable()
		else
			if ui.crestFlash then TriggerFlash(ui.crestFlash, ui.crestFlashAnim) end
			db.collapsed = false
			db.activeTab = "overview"
			NS:RefreshUI()
		end
	end)

	local crestTex = crestFrame:CreateTexture(nil, "ARTWORK")
	crestTex:SetPoint("TOPLEFT", 2, -2)
	crestTex:SetPoint("BOTTOMRIGHT", -2, 2)
	crestTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	if crestFrame.CreateMaskTexture and crestTex.AddMaskTexture then
		local mask = crestFrame:CreateMaskTexture()
		mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(crestTex)
		crestTex:AddMaskTexture(mask)
	end

	local crestFlash = crestFrame:CreateTexture(nil, "OVERLAY", nil, 5)
	crestFlash:SetAllPoints()
	if crestFlash.SetBlendMode then crestFlash:SetBlendMode("ADD") end
	SetSolidColor(crestFlash, 1.0, 0.88, 0.35, 0.65)
	crestFlash:Hide()
	local crestFlashAnim = MakeFlashAnim(crestFlash, 0.65, 0.65)

	local factionDotBg = crestFrame:CreateTexture(nil, "OVERLAY", nil, 1)
	factionDotBg:SetSize(9, 9)
	factionDotBg:SetPoint("BOTTOMRIGHT", 0, 0)
	SetSolidColor(factionDotBg, 0, 0, 0, 0.80)

	local factionDot = crestFrame:CreateTexture(nil, "OVERLAY", nil, 2)
	factionDot:SetSize(7, 7)
	factionDot:SetPoint("CENTER", factionDotBg, "CENTER", 0, 0)
	SetSolidColor(factionDot, fc[1], fc[2], fc[3], 1)

	-- Controles de cabecera
	local closeBtn = MakeFlatButton(f, 18, 18, "x", theme)
	closeBtn:SetPoint("TOPRIGHT", -8, -8)
	if closeBtn._hl then SetSolidColor(closeBtn._hl, 0.95, 0.26, 0.24, 0.30) end
	closeBtn:SetScript("OnClick", function()
		db.shown = false
		NS:UpdateDockLayout()
	end)
	closeBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip then return end
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(NS.L.TT_CLOSE_TIP)
		GameTooltip:Show()
	end)
	closeBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	local collapseBtn = MakeFlatButton(f, 18, 18, "-", theme)
	collapseBtn:SetPoint("RIGHT", closeBtn, "LEFT", -3, 0)
	collapseBtn:SetScript("OnClick", function()
		db.collapsed = not db.collapsed
		NS:RefreshUI()
	end)
	collapseBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip then return end
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(NS.L.TT_COLLAPSE_TIP)
		GameTooltip:Show()
	end)
	collapseBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	local dockBtn = MakeFlatButton(f, 18, 18, "F", theme)
	dockBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -3, 0)
	dockBtn:SetScript("OnClick", function()
		db.docked = not db.docked
		db.shown = true
		NS:UpdateDockLayout()
		NS:RefreshUI()
		NS.Print(db.docked and NS.L.DOCK_ON or NS.L.DOCK_OFF)
	end)
	dockBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip then return end
		local Lc = NS.L
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(Lc.TT_CUR_MODE .. " " .. (db.docked and Lc.DOCKED_TAG or Lc.FLOAT_TAG))
		GameTooltip:AddLine(Lc.TT_DOCK_CLICK, 0.85, 0.85, 0.85, true)
		GameTooltip:Show()
	end)
	dockBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	local scanBtn = MakeFlatButton(f, 18, 18, "S", theme, true)
	scanBtn:SetPoint("RIGHT", dockBtn, "LEFT", -3, 0)
	scanBtn:SetScript("OnClick", function()
		if ui.crestFlash then TriggerFlash(ui.crestFlash, ui.crestFlashAnim) end
		if NS.RunFullSync then NS:RunFullSync(true, true) end
	end)
	scanBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip then return end
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(NS.L.TT_SYNC_TIP)
		GameTooltip:Show()
	end)
	scanBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	local autoBadge = MakeText(f, "GameFontHighlightSmall", "RIGHT")
	autoBadge:SetPoint("RIGHT", scanBtn, "LEFT", -5, 8)
	autoBadge:SetWidth(64)
	autoBadge:SetText(L.BADGE_AUTO)

	local autoBadgeBtn = CreateFrame("Button", nil, f)
	autoBadgeBtn:SetAllPoints(autoBadge)
	autoBadgeBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	autoBadgeBtn:SetScript("OnClick", function(_, mouseBtn)
		if mouseBtn == "RightButton" then
			NS:RestoreAutoMode()
			NS.Print(NS.L.AUTO_OK)
		else
			db.collapsed = false
			db.activeTab = "settings"
			NS:RefreshUI()
		end
	end)
	autoBadgeBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip then return end
		local Lc = NS.L
		local stCur = NS:ComputeStats()
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:ClearLines()
		GameTooltip:AddLine(Lc.TT_SET_SOURCE_TITLE, theme.glow[1], theme.glow[2], theme.glow[3])
		GameTooltip:AddDoubleLine(Lc.KPI_MODE .. ":", FormatSettingSourceTag(Lc, db.autoMode, true), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(Lc.QUESTS_LABEL, FormatSettingSourceTag(Lc, db.autoQuests, true), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(Lc.WINRATE .. ":", FormatSettingSourceTag(Lc, stCur.autoWR, stCur.hasRealWR), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(Lc.QUEUE .. ":", FormatSettingSourceTag(Lc, stCur.autoQueue, stCur.hasRealQueue), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(Lc.MATCH .. ":", FormatSettingSourceTag(Lc, stCur.autoMatch, stCur.hasRealMatch), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine(Lc.HOURS_DAY .. ":", FormatSettingSourceTag(Lc, db.autoHours ~= false, stCur.usingAutoHours), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(Lc.TT_BADGE_CLICK, 0.55, 0.82, 1.0)
		GameTooltip:Show()
	end)
	autoBadgeBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	local title = MakeText(f, "GameFontNormal", "LEFT")
	title:SetPoint("TOPLEFT", crestFrame, "TOPRIGHT", 8, 0)
	title:SetPoint("RIGHT", autoBadge, "LEFT", -2, 0)
	title:SetText("|cff" .. theme.classHex .. "Warlord|r|cffffcc33Rank|r |cff55ccffForever|r")

	local hkBadge = MakeText(f, "GameFontHighlightSmall", "RIGHT")
	hkBadge:SetPoint("RIGHT", scanBtn, "LEFT", -5, -9)
	hkBadge:SetWidth(96)
	hkBadge:SetTextColor(0.84, 0.88, 0.94)
	hkBadge:SetText(L.HK_SHORT .. ": 0")

	local hkHover = CreateFrame("Button", nil, f)
	hkHover:SetAllPoints(hkBadge)
	hkHover:EnableMouse(true)
	hkHover:SetScript("OnEnter", function(hFrame) ShowHKTooltip(hFrame, "ANCHOR_TOP") end)
	hkHover:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	hkHover:SetScript("OnClick", function()
		db.activeTab = "history"
		db.collapsed = false
		NS:RefreshUI()
	end)

	local rankText = MakeText(f, "GameFontHighlightSmall", "LEFT")
	rankText:SetPoint("TOPLEFT", crestFrame, "TOPRIGHT", 8, -16)
	rankText:SetPoint("RIGHT", hkBadge, "LEFT", -4, 0)
	rankText:SetText(L.RANK_UNKNOWN)

	-- Contenedor del cuerpo + Barra segmentada de 3 pestañas
	local body = CreateFrame("Frame", nil, f)
	body:SetPoint("TOPLEFT", 0, -49)
	body:SetPoint("BOTTOMRIGHT", 0, 0)

	local tabBar = CreateFrame("Frame", nil, body)
	tabBar:SetPoint("TOPLEFT", 12, -5)
	tabBar:SetPoint("TOPRIGHT", -12, -5)
	tabBar:SetHeight(23)

	ui.tabButtons = {}
	local tabDefs = {
		{ key = "overview", label = L.TAB_OVERVIEW },
		{ key = "history",  label = L.TAB_HISTORY },
		{ key = "settings", label = L.TAB_SETTINGS },
	}
	local tabW = math.floor((WIN_W - 24 - 8) / 3)
	for i = 1, 3 do
		local td = tabDefs[i]
		local b = MakeFlatButton(tabBar, tabW, 22, td.label, theme)
		b:SetPoint("TOPLEFT", (i - 1) * (tabW + 4), 0)
		local ind = b:CreateTexture(nil, "OVERLAY")
		ind:SetPoint("BOTTOMLEFT", 1, 1)
		ind:SetPoint("BOTTOMRIGHT", -1, 1)
		ind:SetHeight(2)
		ApplyGradient(ind, "HORIZONTAL", ac[1], ac[2], ac[3], 1, 0.96, 0.80, 0.30, 1)
		b.ind = ind
		b:SetScript("OnClick", function()
			db.activeTab = td.key
			NS:RefreshUI()
		end)
		ui.tabButtons[td.key] = b
	end

	local tabOverview = CreateFrame("Frame", nil, body)
	tabOverview:SetPoint("TOPLEFT", 0, -32)
	tabOverview:SetPoint("BOTTOMRIGHT", 0, 0)

	local tabHistory = CreateFrame("Frame", nil, body)
	tabHistory:SetPoint("TOPLEFT", 0, -32)
	tabHistory:SetPoint("BOTTOMRIGHT", 0, 0)

	local tabSettings = CreateFrame("Frame", nil, body)
	tabSettings:SetPoint("TOPLEFT", 0, -32)
	tabSettings:SetPoint("BOTTOMRIGHT", 0, 0)

	for _, tp in ipairs({ tabOverview, tabHistory, tabSettings }) do
		if tp.CreateAnimationGroup then
			local ag = tp:CreateAnimationGroup()
			local a = ag:CreateAnimation("Alpha")
			a:SetFromAlpha(0.38)
			a:SetToAlpha(1.0)
			a:SetDuration(0.13)
			a:SetSmoothing("OUT")
			tp._fadeIn = ag
		end
	end

	BuildOverviewTab(tabOverview, theme, db)
	BuildHistoryTab(tabHistory, theme)
	BuildSettingsTab(tabSettings, theme, db)

	ui.crestFrame = crestFrame
	ui.crestHalo = crestHalo
	ui.crestTex = crestTex
	ui.crestFlash = crestFlash
	ui.crestFlashAnim = crestFlashAnim
	ui.autoBadge = autoBadge
	ui.hkBadge = hkBadge
	ui.collapseBtn = collapseBtn
	ui.dockBtn = dockBtn
	ui.rankText = rankText
	ui.body = body
	ui.tabOverview = tabOverview
	ui.tabHistory = tabHistory
	ui.tabSettings = tabSettings

	self.frame = f
	CreateMinimapButton(theme)
	self:ApplyWindowScale()
	self:UpdateDockLayout()
	self:RefreshUI()

	dockMonitor:SetScript("OnUpdate", function(_, elapsed)
		dockTick = dockTick + elapsed
		local interval = (lastAnyPvPShown or lastHostShown) and 0.45 or 1.25
		if dockTick < interval then return end
		dockTick = 0
		watchTicks = watchTicks + 1
		if watchTicks >= 4 then
			watchTicks = 0
			WatchPvPFrames()
		end

		local dbCur = NS:EnsureDB()
		local anchor, offX, offY = FindPvPAnchor()
		local atlasSide = SafeShown(_G.AtlasLootPVPSidePanel) and _G.AtlasLootPVPSidePanel or nil
		local target = atlasSide or anchor
		local host = ResolveToggleHost()
		local hostShown = SafeShown(host)

		if dbCur.docked then
			local shownNow = (anchor ~= nil and dbCur.shown ~= false)
			if target ~= lastTarget or shownNow ~= lastShown or hostShown ~= lastHostShown
				or (target and (offX ~= lastOffX or offY ~= lastOffY)) then
				NS:UpdateDockLayout()
			end
		elseif hostShown ~= lastHostShown then
			NS:UpdateDockLayout()
		end
		if (lastAnyPvPShown or hostShown) and NS.CheckEmbedLayout then
			NS:CheckEmbedLayout()
		end
	end)
end

-- Integracion con Addon Compartment de Blizzard (WoW Forever 16001)
function _G.WarlordRank_OnAddonCompartmentClick(_, buttonName)
	local db = NS:EnsureDB()
	if buttonName == "RightButton" then
		if NS.RunFullSync then NS:RunFullSync(false, true) end
	elseif IsShiftKeyDown and IsShiftKeyDown() then
		db.docked = not db.docked
		db.shown = true
		if NS.UpdateDockLayout then NS:UpdateDockLayout() end
		if NS.RefreshUI then NS:RefreshUI() end
		NS.Print(db.docked and NS.L.DOCK_ON or NS.L.DOCK_OFF)
	elseif NS.ToggleUI then
		NS:ToggleUI()
	end
end

function _G.WarlordRank_OnAddonCompartmentEnter(_, menuButtonFrame)
	if menuButtonFrame then
		ShowMinimapTooltip(menuButtonFrame)
	end
end

function _G.WarlordRank_OnAddonCompartmentLeave()
	if GameTooltip then GameTooltip:Hide() end
end
