-- WarlordRank / BattlegroundTracker.lua
-- Author: Deathztalker (John Matias Ortiz Peñailillo) | Character: Augustø Pynøchet
-- Cronometro en tiempo real de colas, BGs, muestras de cola al instante y tiempo activo PvP
local NS = _G.WarlordRank
if not NS then return end

local trackerFrame = CreateFrame("Frame")
local tickerFrame = CreateFrame("Frame")
local uiTickAccum = 0
local recalcAccum = 0

local queues = {}
local pendingQueueByMap = {}
local lastRecordedMatchAt = 0
local lastRecordedMatchMap = nil

local function IsAlteracValley(mapName)
	if type(mapName) ~= "string" then return false end
	local low = string.lower(mapName)
	return string.find(low, "alterac", 1, true) ~= nil
		or string.find(low, "альтерак", 1, true) ~= nil
		or string.find(mapName, "奥特兰克", 1, true) ~= nil
end

local function PlayerWonBattlefield(winner)
	if not NS.IsPlain(winner) or (winner ~= 0 and winner ~= 1) then return nil end
	if type(GetBattlefieldArenaFaction) == "function" then
		local okF, myTeam = pcall(GetBattlefieldArenaFaction)
		if okF and NS.IsPlain(myTeam) and (myTeam == 0 or myTeam == 1) then
			return winner == myTeam
		end
	end
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	if winner == 0 then
		return faction == "Horde"
	elseif winner == 1 then
		return faction == "Alliance"
	end
	return nil
end

local function GetQueueLimit()
	if type(GetMaxBattlefieldID) == "function" then
		local ok, n = pcall(GetMaxBattlefieldID)
		if ok and NS.IsPlain(n) and type(n) == "number" and n > 0 then
			return n
		end
	end
	if type(_G.MAX_BATTLEFIELD_QUEUES) == "number" and _G.MAX_BATTLEFIELD_QUEUES > 0 then
		return _G.MAX_BATTLEFIELD_QUEUES
	end
	return 3
end

local function SafeBattlefieldStatus(idx)
	if type(GetBattlefieldStatus) ~= "function" then return "none", nil end
	local ok, status, mapName = pcall(GetBattlefieldStatus, idx)
	if not ok then return "none", nil end
	if not NS.IsPlain(status) then status = "none" end
	if not NS.IsPlain(mapName) or type(mapName) ~= "string" then mapName = nil end
	return status or "none", mapName
end

local function SafeBattlefieldWinner(eventWinner)
	if eventWinner ~= nil and NS.IsPlain(eventWinner) and (eventWinner == 0 or eventWinner == 1) then
		return eventWinner
	end
	if type(GetBattlefieldWinner) == "function" then
		local ok, w = pcall(GetBattlefieldWinner)
		if ok and NS.IsPlain(w) and (w == 0 or w == 1) then return w end
	end
	if _G.C_PvP then
		local complete = false
		if type(_G.C_PvP.IsMatchComplete) == "function" then
			local okC, isDone = pcall(_G.C_PvP.IsMatchComplete)
			if okC and NS.IsPlain(isDone) and isDone == true then
				complete = true
			end
		elseif type(_G.C_PvP.GetActiveMatchState) == "function" and _G.Enum and _G.Enum.PvPMatchState then
			local okS, st = pcall(_G.C_PvP.GetActiveMatchState)
			if okS and NS.IsPlain(st) and st == _G.Enum.PvPMatchState.Complete then
				complete = true
			end
		end
		if complete and type(_G.C_PvP.GetActiveMatchWinner) == "function" then
			local okW, w = pcall(_G.C_PvP.GetActiveMatchWinner)
			if okW and NS.IsPlain(w) and (w == 0 or w == 1) then return w end
		end
	end
	return nil
end

local function SafeTimeWaitedSec(idx)
	if type(GetBattlefieldTimeWaited) ~= "function" then return 0 end
	local ok, ms = pcall(GetBattlefieldTimeWaited, idx)
	if ok and NS.IsPlain(ms) and type(ms) == "number" and ms > 0 and ms < 7200000 then
		return ms / 1000
	end
	return 0
end

local function SafeInstanceRunSec()
	if type(GetBattlefieldInstanceRunTime) ~= "function" then return 0 end
	local ok, ms = pcall(GetBattlefieldInstanceRunTime)
	if ok and NS.IsPlain(ms) and type(ms) == "number" and ms > 0 and ms < 14400000 then
		return ms / 1000
	end
	return 0
end

local function FinishActiveMatch(qState, winner, now)
	if not qState or qState.recorded then return false end
	qState.recorded = true

	local mapName = qState.mapName or NS.L.UNKNOWN_MAP
	local matchSec = (qState.matchStart and now >= qState.matchStart) and (now - qState.matchStart) or 0
	qState.finalMatchSec = matchSec
	local queueSec = qState.queueSec or 0
	if queueSec < 5 and mapName and pendingQueueByMap[mapName] then
		local cached = pendingQueueByMap[mapName]
		if (now - (cached.at or 0)) <= 1800 and (cached.sec or 0) >= 5 then
			queueSec = cached.sec
			qState.queueSec = queueSec
		end
		pendingQueueByMap[mapName] = nil
	end

	if IsAlteracValley(mapName) then
		local db = NS:EnsureDB()
		db.avIgnored = (db.avIgnored or 0) + 1
		NS:Debug(string.format("AV ignorado (%s) - 0 puntos de rango (Cola: %s, BG: %s)",
			mapName, NS.FormatMMSS(queueSec), NS.FormatMMSS(matchSec)))
		if NS.RefreshUI then NS:RefreshUI() end
		return false
	end

	if lastRecordedMatchMap == mapName and (now - (lastRecordedMatchAt or 0)) < 60 then
		NS:Debug(string.format("Duplicado de BG ignorado (<60s): %s", mapName))
		return false
	end

	local isWin = PlayerWonBattlefield(winner)
	if isWin == nil then
		NS:Debug(string.format("BG finalizada sin ganador claro (%s): %s", tostring(winner), mapName))
		return false
	end

	lastRecordedMatchAt = now
	lastRecordedMatchMap = mapName
	if NS.DetectHolidayBonusBG then NS:DetectHolidayBonusBG() end
	local mfActive = false
	if NS.TrySyncFromMajorFactionAPI then
		local _, active = NS:TrySyncFromMajorFactionAPI(true)
		mfActive = active and true or false
	end
	if not mfActive and NS.TrySyncFromCurrencyAPI then
		NS:TrySyncFromCurrencyAPI(true)
	end
	local entry = NS:RecordMatch(mapName, isWin, queueSec, matchSec)
	local db = NS:EnsureDB()
	local L = NS.L
	local resWord = isWin and ("|cff44ee66" .. L.VICTORY .. "|r") or ("|cffff6655" .. L.DEFEAT .. "|r")
	NS.Print(string.format(L.MATCH_PRINT_FMT,
		resWord, mapName, entry.pts, NS.FormatMMSS(matchSec), db.totalPoints or 0, db.weeklyCap or 8400))

	if NS.ResetAutoScanFlag then NS:ResetAutoScanFlag() end
	if NS.SyncCharacterPvPStats then NS:SyncCharacterPvPStats() end
	if NS.ScanWeeklyPvPQuests then NS:ScanWeeklyPvPQuests() end
	if NS.ScheduleScan then NS:ScheduleScan(0.8, true) end
	return true
end

local function UpdateTickerNeed()
	local active = false
	for _, q in pairs(queues) do
		if q.status == "queued" or q.status == "confirm" or q.status == "active" then
			active = true
			break
		end
	end
	if active then
		tickerFrame:Show()
	else
		tickerFrame:Hide()
		uiTickAccum = 0
		recalcAccum = 0
	end
end

local function HasNonAVActiveOrQueued()
	for _, q in pairs(queues) do
		if not IsAlteracValley(q.mapName) then
			if q.status == "queued" or q.status == "confirm" or (q.status == "active" and not q.recorded) then
				return true
			end
		end
	end
	return false
end

local function HasUnrecordedActiveMatch()
	for _, q in pairs(queues) do
		if q.status == "active" and not q.recorded then
			return true
		end
	end
	return false
end

function NS:ProcessBattlefieldState(eventName, eventWinner)
	self:CheckWeeklyRollover()
	local now = GetTime()
	local maxQ = GetQueueLimit()
	local winner = SafeBattlefieldWinner(eventWinner)
	local anyChanged = false
	local recordedThisPass = false

	for i = 1, maxQ do
		local status, mapName = SafeBattlefieldStatus(i)
		local q = queues[i]
		if not q then
			q = { status = "none" }
			queues[i] = q
		end

		local prev = q.status
		if mapName and mapName ~= "" then
			q.mapName = mapName
		end

		if status == "queued" then
			if prev ~= "queued" then
				local waited = SafeTimeWaitedSec(i)
				q.queueStart = now - waited
				q.queueSec = waited
				q.queueSampled = false
				q.matchStart = nil
				q.finalMatchSec = nil
				q.recorded = false
				anyChanged = true
				self:Debug(string.format("[%s] Cola #%d iniciada: %s (%s)", tostring(eventName), i, tostring(q.mapName or "?"), NS.FormatMMSS(waited)))
			end
			if q.mapName and q.queueStart then
				local curWait = math.max(q.queueSec or 0, SafeTimeWaitedSec(i), now - q.queueStart)
				if curWait >= 5 then
					pendingQueueByMap[q.mapName] = { sec = curWait, at = now }
				end
			end
		elseif status == "confirm" then
			if prev ~= "confirm" then
				local waited = SafeTimeWaitedSec(i)
				if waited > 0 then
					q.queueSec = waited
				elseif q.queueStart and (not q.queueSec or q.queueSec <= 0) then
					q.queueSec = math.max(0, now - q.queueStart)
				end
				q.confirmAt = now
				if q.mapName and (q.queueSec or 0) >= 5 then
					pendingQueueByMap[q.mapName] = { sec = q.queueSec, at = now }
				end
				if not q.queueSampled and (q.queueSec or 0) > 0 then
					q.queueSampled = true
					self:AddQueueSample(q.queueSec, q.mapName)
				end
				anyChanged = true
				if self.OnQueuePop then self:OnQueuePop(q.mapName) end
				self:Debug(string.format("[%s] Cola #%d lista (%s): %s", tostring(eventName), i, NS.FormatMMSS(q.queueSec), tostring(q.mapName or "?")))
			end
		elseif status == "active" then
			if prev ~= "active" then
				if q.queueStart and (not q.queueSec or q.queueSec <= 0) then
					q.queueSec = math.max(0, (q.confirmAt or now) - q.queueStart)
				end
				if (q.queueSec or 0) < 5 and q.mapName and pendingQueueByMap[q.mapName] then
					local cached = pendingQueueByMap[q.mapName]
					if (now - (cached.at or 0)) <= 300 and (cached.sec or 0) >= 5 then
						q.queueSec = cached.sec
						q.queueSampled = true
					end
					pendingQueueByMap[q.mapName] = nil
				end
				if not q.queueSampled and (q.queueSec or 0) > 0 then
					q.queueSampled = true
					self:AddQueueSample(q.queueSec, q.mapName)
				end
				local runSec = (prev ~= "confirm") and SafeInstanceRunSec() or 0
				q.matchStart = now - runSec
				q.finalMatchSec = nil
				q.recorded = false
				anyChanged = true
				self:Debug(string.format("[%s] BG #%d iniciada: %s (cola %s)", tostring(eventName), i, tostring(q.mapName or "?"), NS.FormatMMSS(q.queueSec)))
			end
			if winner ~= nil and not q.recorded then
				if FinishActiveMatch(q, winner, now) then
					recordedThisPass = true
				end
				anyChanged = true
			end
		else
			if prev == "active" and not q.recorded and winner ~= nil then
				if FinishActiveMatch(q, winner, now) then
					recordedThisPass = true
				end
			end
			if prev ~= "none" then
				q.queueStart = nil
				q.confirmAt = nil
				q.matchStart = nil
				q.queueSec = 0
				q.queueSampled = false
				q.finalMatchSec = nil
				q.recorded = false
				anyChanged = true
			end
		end

		q.status = status
	end

	if eventName == "PVP_MATCH_COMPLETE" and winner ~= nil and not recordedThisPass then
		for i = 1, maxQ do
			local q = queues[i]
			if q and q.matchStart and not q.recorded then
				if FinishActiveMatch(q, winner, now) then
					recordedThisPass = true
					anyChanged = true
				end
				break
			end
		end
		if not recordedThisPass and type(GetInstanceInfo) == "function" then
			local okI, instName, instType = pcall(GetInstanceInfo)
			if okI and NS.IsPlain(instName) and NS.IsPlain(instType) and instType == "pvp" and type(instName) == "string" and instName ~= "" then
				local fallback = {
					mapName = instName,
					matchStart = now - SafeInstanceRunSec(),
					queueSec = 0,
					recorded = false,
				}
				if FinishActiveMatch(fallback, winner, now) then
					anyChanged = true
				end
			end
		end
	end

	UpdateTickerNeed()
	if anyChanged then
		local mainShown = self.frame and self.frame:IsShown()
		local embShown = self.IsEmbedShown and self:IsEmbedShown()
		if mainShown and self.RefreshUI then
			self:RefreshUI()
		elseif embShown and self.RefreshPvPEmbed then
			self:RefreshPvPEmbed()
			if self.UpdateMinimapBadge then self:UpdateMinimapBadge() end
		elseif self.UpdateMinimapBadge then
			self:UpdateMinimapBadge()
		end
	end
end

-- Cero asignaciones de tablas para el ticker de 1s y el badge del minimapa
function NS:GetLivePrimaryStatus()
	local now = GetTime()
	local maxQ = GetQueueLimit()
	local queuedCount = 0
	local aMap, aElapsed = nil, 0
	local cMap, cElapsed = nil, 0
	local qMap, qElapsed = nil, 0

	for i = 1, maxQ do
		local q = queues[i]
		if q then
			if q.status == "active" and not aMap then
				aMap = q.mapName or self.L.UNKNOWN_MAP
				aElapsed = (q.recorded and q.finalMatchSec) or math.max(0, now - (q.matchStart or now))
			elseif q.status == "confirm" and not cMap then
				cMap = q.mapName or self.L.UNKNOWN_MAP
				cElapsed = q.queueSec or 0
			elseif q.status == "queued" then
				queuedCount = queuedCount + 1
				if not qMap then
					qMap = q.mapName or self.L.UNKNOWN_MAP
					qElapsed = math.max(0, now - (q.queueStart or now))
				end
			end
		end
	end

	if aMap then
		return "active", aMap, aElapsed, queuedCount
	elseif cMap then
		return "confirm", cMap, cElapsed, queuedCount
	elseif qMap then
		return "queued", qMap, qElapsed, queuedCount
	end
	return "idle", "", 0, 0
end

function NS:GetLiveTimerInfo()
	local now = GetTime()
	local maxQ = GetQueueLimit()
	local queuedCount = 0
	local queuesList = {}
	local activeEntry, confirmEntry, firstQueued = nil, nil, nil

	for i = 1, maxQ do
		local q = queues[i]
		if q then
			if q.status == "active" then
				local e = { state = "active", mapName = q.mapName or self.L.UNKNOWN_MAP, elapsed = (q.recorded and q.finalMatchSec) or math.max(0, now - (q.matchStart or now)) }
				table.insert(queuesList, e)
				if not activeEntry then activeEntry = e end
			elseif q.status == "confirm" then
				local e = { state = "confirm", mapName = q.mapName or self.L.UNKNOWN_MAP, elapsed = q.queueSec or 0 }
				table.insert(queuesList, e)
				if not confirmEntry then confirmEntry = e end
			elseif q.status == "queued" then
				queuedCount = queuedCount + 1
				local e = { state = "queued", mapName = q.mapName or self.L.UNKNOWN_MAP, elapsed = math.max(0, now - (q.queueStart or now)) }
				table.insert(queuesList, e)
				if not firstQueued then firstQueued = e end
			end
		end
	end

	local primary = activeEntry or confirmEntry or firstQueued
	if primary then
		return {
			state = primary.state,
			mapName = primary.mapName,
			elapsed = primary.elapsed,
			queuedCount = queuedCount,
			queuesList = queuesList,
		}
	end
	return { state = "idle", mapName = "", elapsed = 0, queuedCount = 0, queuesList = queuesList }
end

function NS:InitTracker()
	if self.trackerInitialized then return end
	self.trackerInitialized = true

	trackerFrame:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
	trackerFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
	pcall(trackerFrame.RegisterEvent, trackerFrame, "PVP_MATCH_COMPLETE")
	trackerFrame:SetScript("OnEvent", function(_, event, arg1)
		local evWinner = (event == "PVP_MATCH_COMPLETE") and arg1 or nil
		NS:ProcessBattlefieldState(event, evWinner)
		if event == "PLAYER_ENTERING_WORLD" then
			if NS.SyncCharacterPvPStats then NS:SyncCharacterPvPStats() end
			if NS.ScanWeeklyPvPQuests then NS:ScanWeeklyPvPQuests() end
		end
	end)

	tickerFrame:Hide()
	tickerFrame:SetScript("OnUpdate", function(_, elapsed)
		uiTickAccum = uiTickAccum + elapsed
		if uiTickAccum >= 1.0 then
			local stepSec = math.floor(uiTickAccum)
			uiTickAccum = uiTickAccum - stepSec
			recalcAccum = recalcAccum + stepSec

			if HasNonAVActiveOrQueued() then
				NS:AddActivePlayTime(stepSec)
			end

			if HasUnrecordedActiveMatch() and SafeBattlefieldWinner() ~= nil then
				NS:ProcessBattlefieldState("TICKER_WINNER")
			else
				local mainShown = NS.frame and NS.frame:IsShown()
				local embShown = NS.IsEmbedShown and NS:IsEmbedShown()
				if mainShown or embShown then
					if recalcAccum >= 10 then
						recalcAccum = 0
						if mainShown and NS.RefreshUI then
							NS:RefreshUI()
						elseif embShown and NS.RefreshPvPEmbed then
							NS:RefreshPvPEmbed()
						end
					else
						if mainShown and NS.UpdateLiveStatusLine then
							NS:UpdateLiveStatusLine()
						end
						if embShown and NS.UpdatePvPEmbedStatus then
							NS:UpdatePvPEmbedStatus()
						end
					end
				elseif recalcAccum >= 10 then
					recalcAccum = 0
				end
			end
		end
	end)

	self:ProcessBattlefieldState("INIT")
end
