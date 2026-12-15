-- WarlordRank / EmbedPvP.lua
-- Author: Deathztalker (John Matias Ortiz Peñailillo) | Character: Augustø Pynøchet
-- Integracion nativa v4.1 dentro de "Jugador contra Jugador": Siguiente Rango, HK Totales y 100% multidioma
local NS = _G.WarlordRank
if not NS then return end

local embedRoot = nil
local embedHost = nil
local embedRef = nil
local wasEmbedShown = false
local lastEmbedState = nil
local lastEmbedStatusVal = nil
local lastEmbedSessionKey = nil
local lastEmbedLocale = nil
local lastEmbedRefW = nil
local lastEmbedWide = nil
local rightPositioned = false
local lastEmbedBaseLvl = nil
local hookedSizeFrames = {}
local pendingEmbedLayoutCheck = false
local emb = {}

local GOLD_BD = { 0.68, 0.54, 0.24 }
local LEATHER_TOP = { 0.085, 0.065, 0.055, 0.94 }
local LEATHER_BOT = { 0.030, 0.025, 0.025, 0.96 }

local function SafeWidth(f)
	if not f or (f.IsForbidden and f:IsForbidden()) or not f.GetWidth then return nil end
	local ok, w = pcall(f.GetWidth, f)
	if ok and NS.IsPlain(w) and type(w) == "number" and w > 0 then
		return w
	end
	return nil
end

local function ResolveEmbedFrames()
	local UI = NS.UI
	local SafeShown = UI and UI.SafeShown
	if not SafeShown then return nil, nil end

	local host = nil
	if SafeShown(_G.PVPRankFrame) then host = _G.PVPRankFrame
	elseif SafeShown(_G.PVPFrame) then host = _G.PVPFrame
	elseif SafeShown(_G.HonorFrame) then host = _G.HonorFrame
	elseif SafeShown(_G.PVPParentFrame) then host = _G.PVPParentFrame
	elseif NS.GetCachedPvPFrame then
		local cached = NS:GetCachedPvPFrame()
		if cached and cached ~= _G.CharacterFrame and SafeShown(cached) then host = cached end
	end
	if not host then return nil, nil end

	local ref = host
	local hW = SafeWidth(host) or 0
	if _G.CharacterFrame and SafeShown(_G.CharacterFrame) and host ~= _G.CharacterFrame then
		local cW = SafeWidth(_G.CharacterFrame) or 0
		if hW > 0 and hW < 440 and cW >= 480 then
			ref = _G.CharacterFrame
		end
	end
	if ref == host and host.GetParent then
		local p = host:GetParent()
		if p and p ~= _G.UIParent and SafeShown(p) then
			local pW = SafeWidth(p) or 0
			if hW > 0 and hW < 440 and pW >= 480 and pW <= 900 then
				ref = p
			end
		end
	end
	return host, ref
end

local function HookEmbedSize(f)
	if not f or hookedSizeFrames[f] or (f.IsForbidden and f:IsForbidden()) or not f.HookScript then
		return
	end
	hookedSizeFrames[f] = true
	f:HookScript("OnSizeChanged", function()
		if NS.CheckEmbedLayout then NS:CheckEmbedLayout() end
	end)
end

local function ScheduleDeferredEmbedCheck()
	if pendingEmbedLayoutCheck or not (_G.C_Timer and type(_G.C_Timer.After) == "function") then
		return
	end
	pendingEmbedLayoutCheck = true
	_G.C_Timer.After(0, function()
		pendingEmbedLayoutCheck = false
		if NS.CheckEmbedLayout then NS:CheckEmbedLayout() end
		if not lastEmbedWide and _G.C_Timer and type(_G.C_Timer.After) == "function" then
			_G.C_Timer.After(0.12, function()
				if NS.CheckEmbedLayout then NS:CheckEmbedLayout() end
			end)
		end
	end)
end

local function RaiseEmbedLevels(host, ref)
	if not embedRoot then return end
	local hLvl = (host and host.GetFrameLevel and host:GetFrameLevel()) or 1
	local rLvl = (ref and ref.GetFrameLevel and ref:GetFrameLevel()) or 1
	local baseLvl = math.max(hLvl, rLvl) + 40
	if lastEmbedBaseLvl == baseLvl then return end
	lastEmbedBaseLvl = baseLvl
	if embedRoot.SetFrameStrata then
		embedRoot:SetFrameStrata("HIGH")
	end
	embedRoot:SetFrameLevel(baseLvl)
	if emb.left then emb.left:SetFrameLevel(baseLvl + 2) end
	if emb.right then emb.right:SetFrameLevel(baseLvl + 2) end
	local list = emb.buttons
	if not list then return end
	for i = 1, #list do
		local b = list[i]
		if b then
			b:SetFrameLevel(baseLvl + 6)
			if b.EnableMouse then b:EnableMouse(true) end
			if b.RegisterForClicks then
				if b == emb.modeBtn then
					b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
				else
					b:RegisterForClicks("LeftButtonUp")
				end
			end
		end
	end
end

local function ToggleDashboard()
	local db = NS:EnsureDB()
	local isOpen = (NS.frame and NS.frame:IsShown()) and true or false
	db.shown = not isOpen
	if db.shown and db.docked and not (NS.HasVisiblePvPAnchor and NS:HasVisiblePvPAnchor()) then
		db.docked = false
	end
	if NS.UpdateDockLayout then NS:UpdateDockLayout() end
	if isOpen and NS.RefreshUI then NS:RefreshUI() end
end

local function OpenOverviewTab()
	local db = NS:EnsureDB()
	local wasShown = (NS.frame and NS.frame:IsShown()) and true or false
	db.activeTab = "overview"
	db.collapsed = false
	db.shown = true
	if db.docked and not (NS.HasVisiblePvPAnchor and NS:HasVisiblePvPAnchor()) then
		db.docked = false
	end
	if NS.UpdateDockLayout then NS:UpdateDockLayout() end
	if wasShown and NS.RefreshUI then NS:RefreshUI() end
end

local function OpenHistoryTab()
	local db = NS:EnsureDB()
	local wasShown = (NS.frame and NS.frame:IsShown()) and true or false
	db.activeTab = "history"
	db.collapsed = false
	db.shown = true
	if db.docked and not (NS.HasVisiblePvPAnchor and NS:HasVisiblePvPAnchor()) then
		db.docked = false
	end
	if NS.UpdateDockLayout then NS:UpdateDockLayout() end
	if wasShown and NS.RefreshUI then NS:RefreshUI() end
end

local function EnsureEmbedWidgets(host, ref)
	local UI = NS.UI
	local L = NS.L
	local theme = NS:GetTheme()
	local ac, fc = theme.accent, theme.factionColor

	if not embedRoot then
		embedRoot = CreateFrame("Frame", "WarlordRankPvPEmbed", host)
		embedRoot:EnableMouse(false)
		embedRoot:SetScript("OnHide", function()
			lastEmbedState = nil
			lastEmbedStatusVal = nil
			lastEmbedSessionKey = nil
			if emb.rDotPulse and emb.rDotPulse.IsPlaying and emb.rDotPulse:IsPlaying() then
				emb.rDotPulse:Stop()
			end
			if emb.barCap and emb.barCap.questPreviewPulse and emb.barCap.questPreviewPulse.IsPlaying and emb.barCap.questPreviewPulse:IsPlaying() then
				emb.barCap.questPreviewPulse:Stop()
			end
		end)
		NS.embedFrame = embedRoot

		-- Tarjeta izquierda (debajo de "Puntos de rango"): Siguiente Rango, Cap Semanal y Meta R14 + HK Totales + telemetria
		local left = CreateFrame("Frame", nil, embedRoot)
		left:SetHeight(104)
		left:EnableMouse(true)
		UI.ApplyCardBackdrop(left, LEATHER_TOP, LEATHER_BOT, GOLD_BD, 0.78)
		if UI.AddCornerAccents then UI.AddCornerAccents(left, 0.88, 0.70, 0.30, 0.85, 6) end
		local leftTopTrim = left:CreateTexture(nil, "ARTWORK", nil, 2)
		leftTopTrim:SetPoint("TOPLEFT", 1, -1)
		leftTopTrim:SetPoint("TOPRIGHT", -1, -1)
		leftTopTrim:SetHeight(2)
		UI.ApplyGradient(leftTopTrim, "HORIZONTAL", ac[1], ac[2], ac[3], 0.85, 0.96, 0.78, 0.28, 0.85)

		local leftBotTrim = left:CreateTexture(nil, "ARTWORK", nil, 2)
		leftBotTrim:SetPoint("BOTTOMLEFT", 1, 1)
		leftBotTrim:SetPoint("BOTTOMRIGHT", -1, 1)
		leftBotTrim:SetHeight(1)
		UI.ApplyGradient(leftBotTrim, "HORIZONTAL", 0.96, 0.78, 0.28, 0.50, ac[1], ac[2], ac[3], 0.50)

		local lTitleBtn = CreateFrame("Button", nil, left)
		lTitleBtn:SetPoint("TOPLEFT", 5, -2)
		lTitleBtn:SetSize(136, 14)
		if UI.AttachHoverHighlight then UI.AttachHoverHighlight(lTitleBtn, 1.0, 0.88, 0.35, 0.14) end
		lTitleBtn:SetScript("OnEnter", function(b)
			if UI.ShowRankRoadmapTooltip then UI.ShowRankRoadmapTooltip(b, "ANCHOR_TOP") end
		end)
		lTitleBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		lTitleBtn:SetScript("OnClick", function()
			if IsShiftKeyDown and IsShiftKeyDown() then
				if NS.PrintRankTable then NS:PrintRankTable() end
				return
			end
			OpenOverviewTab()
		end)

		local lDotBg = lTitleBtn:CreateTexture(nil, "OVERLAY", nil, 1)
		lDotBg:SetSize(8, 8)
		lDotBg:SetPoint("LEFT", 2, 0)
		UI.SetSolidColor(lDotBg, 0, 0, 0, 0.78)

		local lDot = lTitleBtn:CreateTexture(nil, "OVERLAY", nil, 2)
		lDot:SetSize(6, 6)
		lDot:SetPoint("CENTER", lDotBg, "CENTER", 0, 0)
		UI.SetSolidColor(lDot, ac[1], ac[2], ac[3], 1)

		local lTitle = UI.MakeText(lTitleBtn, "GameFontHighlightSmall", "LEFT")
		lTitle:SetPoint("LEFT", lDotBg, "RIGHT", 4, 0)
		lTitle:SetText("|cff" .. theme.classHex .. "Warlord|r|cffffcc33Rank|r |cff55ccffForever|r")

		local lCompactBtn = UI.MakeFlatButton(left, 62, 15, L.PANEL_OPEN, theme, true)
		lCompactBtn:SetPoint("TOPRIGHT", -7, -2)
		lCompactBtn.text:SetTextColor(1.0, 0.86, 0.34)
		lCompactBtn:SetScript("OnClick", ToggleDashboard)
		lCompactBtn:SetScript("OnEnter", function(btn)
			if not GameTooltip then return end
			local Lc = NS.L
			GameTooltip:SetOwner(btn, "ANCHOR_TOP")
			GameTooltip:SetText(Lc.TT_PANEL_TITLE)
			GameTooltip:AddLine(Lc.TT_PANEL_DESC, 0.85, 0.85, 0.85)
			GameTooltip:Show()
		end)
		lCompactBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		lCompactBtn:Hide()

		local lReset = UI.MakeText(left, "GameFontHighlightSmall", "RIGHT")
		lReset:SetPoint("TOPRIGHT", -8, -4)
		lReset:SetPoint("LEFT", lTitleBtn, "RIGHT", 4, 0)
		lReset:SetTextColor(0.70, 0.74, 0.82)

		local barRank = UI.MakeProgressBar(left, -16, L.NEXT_RANK, 0.92, 0.66, 0.16, theme, false, true)
		barRank:EnableMouse(true)
		barRank:SetScript("OnEnter", function(bh) if UI.ShowProgressTooltip then UI.ShowProgressTooltip(bh, "rank") end end)
		barRank:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		barRank:SetScript("OnMouseUp", function()
			if IsShiftKeyDown and IsShiftKeyDown() and NS.PrintRankTable then
				NS:PrintRankTable()
			else
				OpenOverviewTab()
			end
		end)
		if UI.AttachHoverHighlight then UI.AttachHoverHighlight(barRank, 1.0, 0.92, 0.65, 0.06) end

		local barCap = UI.MakeProgressBar(left, -37, L.WEEKLY_CAP, ac[1], ac[2], ac[3], theme, false, true)
		barCap:EnableMouse(true)
		barCap:SetScript("OnEnter", function(bh) if UI.ShowProgressTooltip then UI.ShowProgressTooltip(bh, "cap") end end)
		barCap:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		barCap:SetScript("OnMouseUp", OpenOverviewTab)
		if UI.AttachHoverHighlight then UI.AttachHoverHighlight(barCap, 1.0, 0.92, 0.65, 0.06) end

		local barR14 = UI.MakeProgressBar(left, -58, L.R14_GOAL, fc[1], fc[2], fc[3], theme, false, true)
		barR14:EnableMouse(true)
		barR14:SetScript("OnEnter", function(bh) if UI.ShowProgressTooltip then UI.ShowProgressTooltip(bh, "r14") end end)
		barR14:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		barR14:SetScript("OnMouseUp", OpenOverviewTab)
		if UI.AttachHoverHighlight then UI.AttachHoverHighlight(barR14, 1.0, 0.92, 0.65, 0.06) end

		local lStatsBtn = CreateFrame("Button", nil, left)
		lStatsBtn:SetPoint("BOTTOMLEFT", 8, 15)
		lStatsBtn:SetSize(196, 12)
		local lStats = UI.MakeText(lStatsBtn, "GameFontHighlightSmall", "LEFT")
		lStats:SetAllPoints()
		lStats:SetTextColor(0.84, 0.86, 0.92)
		lStatsBtn:SetScript("OnEnter", function(b)
			if not GameTooltip then return end
			local Lc = NS.L
			local stCur = NS:ComputeStats()
			local ptsUnit = Lc.PTS_UNIT or "pts"
			GameTooltip:SetOwner(b, "ANCHOR_TOP")
			GameTooltip:ClearLines()
			GameTooltip:AddLine(Lc.TT_PERF_TITLE, theme.glow[1], theme.glow[2], theme.glow[3])
			GameTooltip:AddDoubleLine(Lc.WINRATE .. ":", string.format("%.0f%% (%d%s-%d%s)", stCur.wrPct, stCur.wins, Lc.W_SHORT, stCur.losses, Lc.L_SHORT), 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddDoubleLine(Lc.KPI_QUEUE_BG, string.format("%s / %s", NS.FormatMin(stCur.queueMin), NS.FormatMin(stCur.matchMin)), 0.8, 0.8, 0.8, 0.85, 0.92, 1.0)
			GameTooltip:AddDoubleLine(Lc.TT_AVG_BG, string.format("%.1f %s (%.0f %s/h)", stCur.avgPts, ptsUnit, stCur.ptsPerHour, ptsUnit), 0.8, 0.8, 0.8, 0.45, 0.92, 0.60)
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(Lc.TT_CLICK_SETTINGS, 0.55, 0.82, 1.0)
			GameTooltip:Show()
		end)
		lStatsBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		lStatsBtn:SetScript("OnClick", function()
			local dbCur = NS:EnsureDB()
			dbCur.activeTab = "settings"
			dbCur.collapsed = false
			dbCur.shown = true
			if dbCur.docked and not (NS.HasVisiblePvPAnchor and NS:HasVisiblePvPAnchor()) then dbCur.docked = false end
			if NS.UpdateDockLayout then NS:UpdateDockLayout() end
			if NS.RefreshUI then NS:RefreshUI() end
		end)
		if UI.AttachHoverHighlight then UI.AttachHoverHighlight(lStatsBtn, 1.0, 0.92, 0.65, 0.12) end

		local wBtn = CreateFrame("Button", nil, left)
		wBtn:SetPoint("BOTTOMRIGHT", -8, 15)
		wBtn:SetPoint("LEFT", lStatsBtn, "RIGHT", 4, 0)
		wBtn:SetHeight(12)
		local lWeekly = UI.MakeText(wBtn, "GameFontHighlightSmall", "RIGHT")
		lWeekly:SetAllPoints()
		wBtn:SetScript("OnEnter", function(b) if UI.ShowWeeklyTooltip then UI.ShowWeeklyTooltip(b) end end)
		wBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		wBtn:SetScript("OnClick", function()
			if NS.ScanWeeklyPvPQuests then
				NS:ScanWeeklyPvPQuests()
			elseif NS.RefreshUI then
				NS:RefreshUI()
			end
		end)
		if UI.AttachHoverHighlight then UI.AttachHoverHighlight(wBtn, 1.0, 0.88, 0.38, 0.14) end

		local lHKBtn = CreateFrame("Button", nil, left)
		lHKBtn:SetPoint("BOTTOMLEFT", 8, 3)
		lHKBtn:SetPoint("BOTTOMRIGHT", -8, 3)
		lHKBtn:SetHeight(12)
		lHKBtn:SetScript("OnEnter", function(b) if UI.ShowHKTooltip then UI.ShowHKTooltip(b, "ANCHOR_TOP") end end)
		lHKBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		lHKBtn:SetScript("OnClick", OpenHistoryTab)
		if UI.AttachHoverHighlight then UI.AttachHoverHighlight(lHKBtn, 1.0, 0.86, 0.34, 0.12) end

		local lMeta = UI.MakeText(lHKBtn, "GameFontHighlightSmall", "RIGHT")
		lMeta:SetPoint("RIGHT", 0, 0)
		lMeta:SetWidth(76)
		lMeta:SetTextColor(1.0, 0.86, 0.34)

		local lHK = UI.MakeText(lHKBtn, "GameFontHighlightSmall", "LEFT")
		lHK:SetPoint("LEFT", 0, 0)
		lHK:SetPoint("RIGHT", lMeta, "LEFT", -4, 0)
		lHK:SetTextColor(0.90, 0.92, 0.96)

		-- Tarjeta derecha (debajo de recompensas): cola en vivo, sesion, HK Totales, Ayer/Sem, max rango y botones rapidos
		local right = CreateFrame("Frame", nil, embedRoot)
		right:SetHeight(104)
		right:EnableMouse(true)
		UI.ApplyCardBackdrop(right, LEATHER_TOP, LEATHER_BOT, GOLD_BD, 0.78)
		if UI.AddCornerAccents then UI.AddCornerAccents(right, 0.88, 0.70, 0.30, 0.85, 6) end
		local rightTopTrim = right:CreateTexture(nil, "ARTWORK", nil, 2)
		rightTopTrim:SetPoint("TOPLEFT", 1, -1)
		rightTopTrim:SetPoint("TOPRIGHT", -1, -1)
		rightTopTrim:SetHeight(2)
		UI.ApplyGradient(rightTopTrim, "HORIZONTAL", 0.96, 0.78, 0.28, 0.85, ac[1], ac[2], ac[3], 0.85)

		local rightBotTrim = right:CreateTexture(nil, "ARTWORK", nil, 2)
		rightBotTrim:SetPoint("BOTTOMLEFT", 1, 1)
		rightBotTrim:SetPoint("BOTTOMRIGHT", -1, 1)
		rightBotTrim:SetHeight(1)
		UI.ApplyGradient(rightBotTrim, "HORIZONTAL", ac[1], ac[2], ac[3], 0.50, 0.96, 0.78, 0.28, 0.50)

		local rStatusBtn = CreateFrame("Button", nil, right)
		rStatusBtn:SetPoint("TOPLEFT", 6, -3)
		rStatusBtn:SetPoint("TOPRIGHT", -6, -3)
		rStatusBtn:SetHeight(30)
		rStatusBtn:SetScript("OnEnter", function(b) if UI.ShowStatusTooltip then UI.ShowStatusTooltip(b) end end)
		rStatusBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		rStatusBtn:SetScript("OnClick", ToggleDashboard)
		if UI.AttachHoverHighlight then UI.AttachHoverHighlight(rStatusBtn, theme.glow[1], theme.glow[2], theme.glow[3], 0.10) end

		local rDotBg = right:CreateTexture(nil, "OVERLAY", nil, 1)
		rDotBg:SetSize(8, 8)
		rDotBg:SetPoint("TOPLEFT", 7, -6)
		UI.SetSolidColor(rDotBg, 0, 0, 0, 0.80)

		local rDot = right:CreateTexture(nil, "OVERLAY", nil, 2)
		rDot:SetSize(6, 6)
		rDot:SetPoint("CENTER", rDotBg, "CENTER", 0, 0)
		UI.SetSolidColor(rDot, 0.42, 0.45, 0.50, 1)
		local rDotPulse = UI.MakePulseAnim and UI.MakePulseAnim(rDot, 0.25, 1.0, 0.85) or nil

		local rStatus = UI.MakeText(right, "GameFontHighlightSmall", "LEFT")
		rStatus:SetPoint("LEFT", rDot, "RIGHT", 5, 0)
		rStatus:SetPoint("RIGHT", -8, 0)

		local rSession = UI.MakeText(right, "GameFontHighlightSmall", "LEFT")
		rSession:SetPoint("TOPLEFT", 8, -21)
		rSession:SetWidth(104)
		rSession:SetTextColor(0.88, 0.90, 0.95)

		local rRate = UI.MakeText(right, "GameFontHighlightSmall", "RIGHT")
		rRate:SetPoint("TOPRIGHT", -8, -21)
		rRate:SetPoint("LEFT", rSession, "RIGHT", 4, 0)
		rRate:SetTextColor(0.45, 0.90, 0.62)

		local rHKBtn = CreateFrame("Button", nil, right)
		rHKBtn:SetPoint("TOPLEFT", 8, -35)
		rHKBtn:SetPoint("TOPRIGHT", -8, -35)
		rHKBtn:SetHeight(12)
		rHKBtn:SetScript("OnEnter", function(b) if UI.ShowHKTooltip then UI.ShowHKTooltip(b, "ANCHOR_TOP") end end)
		rHKBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		rHKBtn:SetScript("OnClick", OpenHistoryTab)
		if UI.AttachHoverHighlight then UI.AttachHoverHighlight(rHKBtn, 1.0, 0.86, 0.34, 0.12) end

		local rHKToday = UI.MakeText(rHKBtn, "GameFontHighlightSmall", "RIGHT")
		rHKToday:SetPoint("RIGHT", 0, 0)
		rHKToday:SetWidth(72)
		rHKToday:SetTextColor(0.45, 0.90, 1.0)

		local rHKTotal = UI.MakeText(rHKBtn, "GameFontHighlightSmall", "LEFT")
		rHKTotal:SetPoint("LEFT", 0, 0)
		rHKTotal:SetPoint("RIGHT", rHKToday, "LEFT", -4, 0)
		rHKTotal:SetTextColor(1.0, 0.86, 0.30)

		local rHKSub = UI.MakeText(right, "GameFontHighlightSmall", "LEFT")
		rHKSub:SetPoint("TOPLEFT", 8, -49)
		rHKSub:SetPoint("TOPRIGHT", -8, -49)
		rHKSub:SetTextColor(0.76, 0.82, 0.90)

		local rCapInc = UI.MakeText(right, "GameFontHighlightSmall", "LEFT")
		rCapInc:SetPoint("TOPLEFT", 8, -63)
		rCapInc:SetPoint("TOPRIGHT", -8, -63)
		rCapInc:SetTextColor(0.76, 0.80, 0.88)

		local modeBtn = UI.MakeFlatButton(right, 48, 18, L.MODE_NORMAL_SHORT, theme)
		modeBtn:SetPoint("BOTTOMLEFT", 7, 6)
		modeBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		modeBtn:SetScript("OnClick", function(_, mouseBtn)
			if mouseBtn == "RightButton" then
				NS:RestoreAutoMode()
				NS.Print(NS.L.AUTO_OK)
			else
				local db = NS:EnsureDB()
				db.autoMode = false
				db.bonusMode = not db.bonusMode
				if NS.RefreshUI then NS:RefreshUI() end
			end
		end)
		modeBtn:SetScript("OnEnter", function(btn)
			if not GameTooltip then return end
			local db = NS:EnsureDB()
			local Lc = NS.L
			GameTooltip:SetOwner(btn, "ANCHOR_TOP")
			GameTooltip:ClearLines()
			GameTooltip:SetText(Lc.TT_CUR_MODE .. " " .. (db.bonusMode and Lc.MODE_BONUS or Lc.MODE_NORMAL))
			local bonusBG = NS.GetActiveBonusBGName and NS:GetActiveBonusBGName() or nil
			if bonusBG and bonusBG ~= "" then
				GameTooltip:AddDoubleLine(Lc.TT_BONUS_BG_LABEL, bonusBG, 0.8, 0.8, 0.8, 1.0, 0.84, 0.28)
			end
			GameTooltip:AddLine(Lc.TT_MODE_CLICK or Lc.TT_MODE_TOGGLE, 0.55, 0.85, 1.0, true)
			GameTooltip:Show()
		end)
		modeBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

		local panelBtn = UI.MakeFlatButton(right, 62, 18, L.PANEL_OPEN, theme, true)
		panelBtn:SetPoint("LEFT", modeBtn, "RIGHT", 4, 0)
		panelBtn.text:SetTextColor(1.0, 0.86, 0.34)
		panelBtn:SetScript("OnClick", ToggleDashboard)
		panelBtn:SetScript("OnEnter", function(btn)
			if not GameTooltip then return end
			local Lc = NS.L
			GameTooltip:SetOwner(btn, "ANCHOR_TOP")
			GameTooltip:SetText(Lc.TT_PANEL_TITLE)
			GameTooltip:AddLine(Lc.TT_PANEL_DESC, 0.85, 0.85, 0.85)
			GameTooltip:Show()
		end)
		panelBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

		local syncBtn = UI.MakeFlatButton(right, 42, 18, L.SYNC_BTN, theme)
		syncBtn:SetPoint("LEFT", panelBtn, "RIGHT", 4, 0)
		syncBtn:SetScript("OnClick", function()
			if NS.RunFullSync then NS:RunFullSync(true, true) end
		end)
		syncBtn:SetScript("OnEnter", function(btn)
			if not GameTooltip then return end
			local Lc = NS.L
			GameTooltip:SetOwner(btn, "ANCHOR_TOP")
			GameTooltip:SetText(Lc.TT_SYNC_TIP)
			GameTooltip:AddLine(Lc.TT_SYNC_DESC, 0.85, 0.85, 0.85)
			GameTooltip:Show()
		end)
		syncBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

		emb.left = left
		emb.lTitleBtn = lTitleBtn
		emb.lCompactBtn = lCompactBtn
		emb.lReset = lReset
		emb.barRank = barRank
		emb.barCap = barCap
		emb.barR14 = barR14
		emb.lStats = lStats
		emb.lStatsBtn = lStatsBtn
		emb.wBtn = wBtn
		emb.lWeekly = lWeekly
		emb.lHKBtn = lHKBtn
		emb.lHK = lHK
		emb.lMeta = lMeta
		emb.right = right
		emb.rStatusBtn = rStatusBtn
		emb.rDot = rDot
		emb.rDotPulse = rDotPulse
		emb.rStatus = rStatus
		emb.rSession = rSession
		emb.rRate = rRate
		emb.rHKBtn = rHKBtn
		emb.rHKTotal = rHKTotal
		emb.rHKToday = rHKToday
		emb.rHKSub = rHKSub
		emb.rCapInc = rCapInc
		emb.modeBtn = modeBtn
		emb.panelBtn = panelBtn
		emb.syncBtn = syncBtn
		emb.buttons = { lTitleBtn, lCompactBtn, wBtn, lHKBtn, lStatsBtn, rStatusBtn, rHKBtn, modeBtn, panelBtn, syncBtn }
	end

	if embedHost ~= host and not (_G.InCombatLockdown and _G.InCombatLockdown()) then
		embedHost = host
		lastEmbedBaseLvl = nil
		embedRoot:SetParent(host)
	end
	HookEmbedSize(host)
	HookEmbedSize(ref)
	HookEmbedSize(_G.CharacterFrame)
	if host and host.GetParent then
		local p = host:GetParent()
		if p and p ~= _G.UIParent then
			HookEmbedSize(p)
		end
	end
	RaiseEmbedLevels(host, ref)
end

function NS:ApplyEmbedLocale()
	if not embedRoot then return end
	local L = self.L
	lastEmbedLocale = self.activeLocale
	lastEmbedStatusVal = nil
	lastEmbedSessionKey = nil
	if emb.barRank and emb.barRank.label then emb.barRank.label:SetText(L.NEXT_RANK) end
	if emb.barCap and emb.barCap.label   then emb.barCap.label:SetText(L.WEEKLY_CAP) end
	if emb.barR14 and emb.barR14.label   then emb.barR14.label:SetText(L.R14_GOAL) end
	if emb.syncBtn and emb.syncBtn.text then emb.syncBtn.text:SetText(L.SYNC_BTN) end
end

function NS:IsEmbedShown()
	return embedRoot ~= nil and embedRoot:IsShown() == true
end

function NS:TriggerEmbedCapCelebration()
	if embedRoot and embedRoot:IsShown() and emb.barCap and emb.barCap.flashTex and NS.UI and NS.UI.TriggerFlash then
		NS.UI.TriggerFlash(emb.barCap.flashTex, emb.barCap.flashAnim)
	end
end

function NS:CheckEmbedLayout()
	local db = self:EnsureDB()
	if db.embedPvP == false then return end
	local host, ref = ResolveEmbedFrames()
	if not host then return end
	local refW = SafeWidth(ref) or 590
	local wideMode = (refW >= 510)
	local rightShown = (emb.right and emb.right:IsShown()) and true or false
	if (not embedRoot or not embedRoot:IsShown())
		or embedRef ~= ref
		or math.abs((lastEmbedRefW or 0) - refW) >= 2
		or lastEmbedWide ~= wideMode
		or (wideMode ~= rightShown) then
		self:RefreshPvPEmbed()
	end
end

-- Actualiza solo la linea de estado en vivo (cero asignaciones para el ticker de 1s)
function NS:UpdatePvPEmbedStatus()
	if not (embedRoot and embedRoot:IsShown() and emb.right and emb.right:IsShown()) then return end
	local UI = NS.UI
	local L = NS.L
	local state, mapName, elapsed, queuedCount = "idle", "", 0, 0
	if self.GetLivePrimaryStatus then
		state, mapName, elapsed, queuedCount = self:GetLivePrimaryStatus()
	end

	local textVal, dr, dg, dbCol, tr, tg, tb
	if state == "active" then
		dr, dg, dbCol = 0.96, 0.30, 0.24
		tr, tg, tb = 0.98, 0.42, 0.34
		textVal = string.format(L.EMB_ACTIVE, mapName, NS.FormatMMSS(elapsed))
	elseif state == "confirm" then
		dr, dg, dbCol = 1.0, 0.82, 0.18
		tr, tg, tb = 1.0, 0.84, 0.22
		textVal = string.format(L.EMB_POP, mapName, NS.FormatMMSS(elapsed))
	elseif state == "queued" then
		dr, dg, dbCol = 0.25, 0.80, 1.0
		tr, tg, tb = 0.40, 0.85, 1.0
		if (queuedCount or 1) > 1 then
			textVal = string.format(L.EMB_QUEUED_MULTI, queuedCount, mapName, NS.FormatMMSS(elapsed))
		else
			textVal = string.format(L.EMB_QUEUED, mapName, NS.FormatMMSS(elapsed))
		end
	else
		dr, dg, dbCol = 0.42, 0.45, 0.50
		tr, tg, tb = 0.68, 0.70, 0.75
		textVal = L.IDLE_STATUS
	end

	if lastEmbedState ~= state or lastEmbedStatusVal ~= textVal then
		lastEmbedStatusVal = textVal
		UI.SetSolidColor(emb.rDot, dr, dg, dbCol, 1)
		emb.rStatus:SetTextColor(tr, tg, tb)
		emb.rStatus:SetText(textVal)
	end

	if lastEmbedState ~= state then
		lastEmbedState = state
		if emb.rDotPulse then
			if state == "confirm" then
				if UI.SetPulseSpeed then UI.SetPulseSpeed(emb.rDotPulse, 0.42) end
				emb.rDotPulse:Play()
			elseif state == "active" then
				if UI.SetPulseSpeed then UI.SetPulseSpeed(emb.rDotPulse, 0.75) end
				emb.rDotPulse:Play()
			elseif state == "queued" then
				if UI.SetPulseSpeed then UI.SetPulseSpeed(emb.rDotPulse, 1.15) end
				emb.rDotPulse:Play()
			else
				emb.rDotPulse:Stop()
				emb.rDot:SetAlpha(1)
			end
		end
	end

	local ses = self.session or { wins = 0, losses = 0, pts = 0 }
	local sWins, sLosses, sPts = ses.wins or 0, ses.losses or 0, ses.pts or 0
	local tSum = self.lastTodaySummary
	local useToday = (sWins == 0 and sLosses == 0 and sPts == 0 and tSum and ((tSum.wins or 0) + (tSum.losses or 0)) > 0) and true or false
	local tWins = useToday and (tSum.wins or 0) or 0
	local tLosses = useToday and (tSum.losses or 0) or 0
	local sesKey = useToday
		and string.format("T:%d:%d", tWins, tLosses)
		or string.format("%d:%d:%d", sWins, sLosses, sPts)
	if lastEmbedSessionKey ~= sesKey then
		lastEmbedSessionKey = sesKey
		if useToday then
			emb.rSession:SetText(string.format("|cff72cfff%s|r %d%s-%d%s", L.TODAY_SHORT, tWins, L.W_SHORT, tLosses, L.L_SHORT))
		else
			local ptsStr = NS.FormatNumber(sPts)
			local ptsText = (sPts > 0) and string.format("|cffffcc33+%s%s|r", ptsStr, L.PTS_SHORT or "p") or string.format("+%s%s", ptsStr, L.PTS_SHORT or "p")
			emb.rSession:SetText(string.format("%d%s-%d%s (%s)", sWins, L.W_SHORT, sLosses, L.L_SHORT, ptsText))
		end
	end
end

function NS:RefreshPvPEmbed(precomputedStats)
	local db = self:EnsureDB()
	local L = self.L
	local host, ref = ResolveEmbedFrames()
	if not host or db.embedPvP == false then
		if wasEmbedShown then
			wasEmbedShown = false
			if self.ResetAutoScanFlag then self:ResetAutoScanFlag() end
		end
		if embedRoot then embedRoot:Hide() end
		return
	end

	if not wasEmbedShown then
		wasEmbedShown = true
		if self.HookPvPFrame then
			self:HookPvPFrame(host)
			if ref and ref ~= host then self:HookPvPFrame(ref) end
		end
		if self.ResetAutoScanFlag then self:ResetAutoScanFlag() end
		if self.ScheduleScan then self:ScheduleScan(0.15, true) end
		ScheduleDeferredEmbedCheck()
	end

	EnsureEmbedWidgets(host, ref)
	local UI = NS.UI
	local st = precomputedStats or self:ComputeStats()
	local theme = self:GetTheme()
	local w = st.weekly

	local refW = SafeWidth(ref) or 590
	local wideMode = (refW >= 510)

	local layoutDirty = (embedRef ~= ref or lastEmbedRefW ~= refW or lastEmbedWide ~= wideMode or (wideMode and not rightPositioned))
	if embedRef ~= ref then
		embedRef = ref
		lastEmbedBaseLvl = nil
		embedRoot:ClearAllPoints()
		embedRoot:SetAllPoints(ref)
		RaiseEmbedLevels(host, ref)
	end
	embedRoot:Show()

	local leftW = math.floor(self.Clamp(wideMode and (refW * 0.58) or (refW - 28), 268, 354))
	if layoutDirty then
		emb.left:ClearAllPoints()
		emb.left:SetPoint("BOTTOMLEFT", ref, "BOTTOMLEFT", 14, 8)
		emb.left:SetWidth(leftW)
		if emb.lStatsBtn then emb.lStatsBtn:SetWidth(math.floor(leftW * 0.62)) end
		emb.barRank.fixedWidth = leftW - 16
		emb.barCap.fixedWidth = leftW - 16
		emb.barR14.fixedWidth = leftW - 16
	end

	emb.lCompactBtn:SetShown(not wideMode)
	emb.lReset:SetShown(wideMode)
	if st.seasonWeek and st.seasonWeeksTotal then
		local wkTag = string.format(L.SEASON_WEEK_FMT, st.seasonWeek, st.seasonWeeksTotal)
		emb.lReset:SetText(string.format("|cffffcc33%s|r · %s %s", wkTag, L.RESET_SHORT, NS.FormatResetCountdown(w.secUntilReset)))
	else
		emb.lReset:SetText(L.RESET_SHORT .. " " .. NS.FormatResetCountdown(w.secUntilReset))
	end

	-- Barras del embed (Siguiente Rango, Cap Semanal y Meta R14)
	if (db.rankNumber or 0) >= 14 or st.isR14 then
		emb.barRank.value:SetText("|cff44ee66MAX|r")
		UI.SetBarTarget(emb.barRank, 1, 1, false)
		UI.SetBarFillGradient(emb.barRank, 1.0, 0.82, 0.22)
	else
		local rankPct = self.Clamp(st.rankCur / math.max(1, st.rankMax), 0, 1) * 100
		local rankEta = st.nextRank.net > 0 and string.format("~%d %s", st.nextRank.bgs, L.BG_SHORT) or "|cff44ee66OK|r"
		emb.barRank.value:SetText(string.format("%s/%s (%.1f%%) · %s", NS.FormatNumber(st.rankCur), NS.FormatNumber(st.rankMax), rankPct, rankEta))
		UI.SetBarTarget(emb.barRank, st.rankCur, st.rankMax, false)
		UI.SetBarFillGradient(emb.barRank, 0.92, 0.66, 0.16)
	end

	local capPct = self.Clamp(st.totalPts / math.max(1, st.weeklyCap), 0, 1) * 100
	local capEta = st.cap.net > 0 and string.format("~%d %s", st.cap.bgs, L.BG_SHORT) or "|cff44ee66OK|r"
	emb.barCap.value:SetText(string.format("%s/%s (%.1f%%) · %s", NS.FormatNumber(st.totalPts), NS.FormatNumber(st.weeklyCap), capPct, capEta))
	UI.SetBarTarget(emb.barCap, st.totalPts, st.weeklyCap, false)
	if UI.SetBarQuestPreview then UI.SetBarQuestPreview(emb.barCap, st.totalPts, st.questBonus, st.weeklyCap) end
	if st.isCapped then
		UI.SetBarFillGradient(emb.barCap, 0.22, 0.84, 0.48)
		if UI.SetBarBorderColor then UI.SetBarBorderColor(emb.barCap, 0.26, 0.92, 0.54, 0.95) end
	else
		UI.SetBarFillGradient(emb.barCap, theme.accent[1], theme.accent[2], theme.accent[3])
		if UI.SetBarBorderColor then UI.SetBarBorderColor(emb.barCap, theme.border[1], theme.border[2], theme.border[3], 0.80) end
	end

	local r14Pct = self.Clamp(st.totalPts / math.max(1, st.r14Target), 0, 1) * 100
	local r14Eta = st.r14.net > 0 and string.format("~%d %s", st.r14.bgs, L.BG_SHORT) or "|cff44ee66R14|r"
	emb.barR14.value:SetText(string.format("%s/%s (%.1f%%) · %s", NS.FormatNumber(st.totalPts), NS.FormatNumber(st.r14Target), r14Pct, r14Eta))
	UI.SetBarTarget(emb.barR14, st.totalPts, st.r14Target, false)
	if st.isR14 then
		UI.SetBarFillGradient(emb.barR14, 1.0, 0.82, 0.22)
		if UI.SetBarBorderColor then
			UI.SetBarBorderColor(emb.barR14, 1.0, 0.84, 0.28, 0.96)
			UI.SetBarBorderColor(emb.barRank, 1.0, 0.84, 0.28, 0.96)
		end
	else
		UI.SetBarFillGradient(emb.barR14, theme.factionColor[1], theme.factionColor[2], theme.factionColor[3])
		if UI.SetBarBorderColor then
			UI.SetBarBorderColor(emb.barR14, theme.border[1], theme.border[2], theme.border[3], 0.80)
			UI.SetBarBorderColor(emb.barRank, theme.border[1], theme.border[2], theme.border[3], 0.80)
		end
	end

	emb.lStats:SetText(string.format("WR %.0f%% · %s/%s %s/%s", st.wrPct, L.QUEUE, L.BG_SHORT, NS.FormatMin(st.queueMin), NS.FormatMin(st.matchMin)))
	if not db.autoQuests then
		emb.lWeekly:SetTextColor(0.45, 0.85, 1.0)
		local qb = st.questBonus or 0
		if qb > 0 then
			emb.lWeekly:SetText(string.format(L.EMB_WEEKLY_PROG, qb))
		else
			emb.lWeekly:SetText(string.gsub(string.format(L.EMB_WEEKLY_PROG, 0), "%-0", "0"))
		end
	elseif w.ready > 0 then
		emb.lWeekly:SetTextColor(1.0, 0.88, 0.28)
		emb.lWeekly:SetText(string.format(L.EMB_WEEKLY_READY, w.readyPts or 0))
	elseif w.unpicked > 0 then
		emb.lWeekly:SetTextColor(1.0, 0.65, 0.22)
		emb.lWeekly:SetText(L.EMB_WEEKLY_MISSING)
	elseif w.inProgress > 0 then
		emb.lWeekly:SetTextColor(theme.glow[1], theme.glow[2], theme.glow[3])
		emb.lWeekly:SetText(string.format(L.EMB_WEEKLY_PROG, w.totalPendingPts or 0))
	else
		emb.lWeekly:SetTextColor(0.40, 0.92, 0.56)
		emb.lWeekly:SetText(string.format(L.EMB_WEEKLY_DONE, w.completed, w.target))
	end

	emb.lHK:SetText(string.format("%s: |cffffcc33%s|r %s · %s %s · %s %s",
		L.HK_SHORT, NS.FormatCompact(st.hkLifetime), L.TOTAL_SHORT,
		NS.FormatNumber(st.hkToday), L.TODAY_SHORT,
		NS.FormatNumber(st.hkWeek), L.WEEK_SHORT))
	if (st.highestRankNumber or 0) > 0 then
		emb.lMeta:SetText(string.format(L.MAX_RANK_SHORT, st.highestRankNumber))
	else
		emb.lMeta:SetText(string.format("%d%s-%d%s", st.wins, L.W_SHORT, st.losses, L.L_SHORT))
	end

	if wideMode then
		if layoutDirty then
			local rightW = math.floor(self.Clamp(refW * 0.315, 168, 196))
			emb.right:ClearAllPoints()
			emb.right:SetPoint("BOTTOMRIGHT", ref, "BOTTOMRIGHT", -14, 8)
			emb.right:SetWidth(rightW)

			local innerW = rightW - 14 - 8
			local wMode = math.floor(innerW * 0.29)
			local wPanel = math.floor(innerW * 0.42)
			local wSync = math.max(36, innerW - wMode - wPanel)
			emb.modeBtn:SetWidth(wMode)
			emb.panelBtn:SetWidth(wPanel)
			emb.syncBtn:SetWidth(wSync)
			rightPositioned = true
		end
		emb.right:Show()

		emb.rRate:SetText(string.format("%.0f/h", st.ptsPerHour))
		emb.rHKTotal:SetText(string.format("%s %s: %s", L.HK_SHORT, L.TOTAL_SHORT, NS.FormatNumber(st.hkLifetime)))
		emb.rHKToday:SetText(string.format("%s: %s", L.TODAY_SHORT, NS.FormatNumber(st.hkToday)))
		emb.rHKSub:SetText(string.format("%s: %s · %s: %s", L.YESTERDAY_SHORT, NS.FormatNumber(st.hkYesterday), L.WEEK_SHORT, NS.FormatNumber(st.hkWeek)))

		local maxRStr = (st.highestRankNumber or 0) > 0 and string.format(L.MAX_RANK_SHORT, st.highestRankNumber) or string.format("%s: %s", L.WEEK_SHORT, NS.FormatNumber(st.hkWeek))
		if st.capInc > 0 then
			emb.rCapInc:SetText(string.format("%s · %s", string.format(L.CAP_INC_SHORT, NS.FormatNumber(st.capInc)), maxRStr))
		else
			emb.rCapInc:SetText(string.format("%s: %s · %s", L.YESTERDAY_SHORT, NS.FormatNumber(st.hkYesterday), maxRStr))
		end

		emb.modeBtn.text:SetText(db.bonusMode and L.MODE_BONUS_SHORT or L.MODE_NORMAL_SHORT)
		emb.modeBtn.text:SetTextColor(db.bonusMode and 1.0 or 0.92, db.bonusMode and 0.82 or 0.92, db.bonusMode and 0.25 or 0.94)
		local panelOpen = (NS.frame and NS.frame:IsShown()) and true or false
		emb.panelBtn.text:SetText(panelOpen and L.PANEL_CLOSE or L.PANEL_OPEN)
		emb.lCompactBtn.text:SetText(panelOpen and L.PANEL_CLOSE or L.PANEL_OPEN)
		if lastEmbedLocale ~= self.activeLocale then self:ApplyEmbedLocale() end
		self:UpdatePvPEmbedStatus()
	else
		emb.right:Hide()
		local panelOpen = (NS.frame and NS.frame:IsShown()) and true or false
		emb.lCompactBtn.text:SetText(panelOpen and L.PANEL_CLOSE or L.PANEL_OPEN)
		if lastEmbedLocale ~= self.activeLocale then self:ApplyEmbedLocale() end
	end
	if layoutDirty then
		lastEmbedRefW = refW
		lastEmbedWide = wideMode
	end
end
