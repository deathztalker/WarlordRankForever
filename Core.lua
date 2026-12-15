-- WarlordRank / Core.lua
-- Author: Deathztalker (John Matias Ortiz Peñailillo) | BattleTag: Deathztalker#1444 | Character: Augustø Pynøchet
-- Copyright (c) 2026 John Matias Ortiz Peñailillo (MIT License)
local ADDON_NAME = "WarlordRank"
local NS = _G[ADDON_NAME] or {}
_G[ADDON_NAME] = NS

NS.NAME = ADDON_NAME
NS.DISPLAY_NAME = "WarlordRank Forever"
NS.VERSION = "5.6.0"
NS.AUTHOR = "Deathztalker (John Matias Ortiz Peñailillo)"
NS.BATTLETAG = "Deathztalker#1444"
NS.CHARACTER_CREDIT = "Augustø Pynøchet"
NS.GITHUB_URL = "https://github.com/deathztalker/WarlordRank"
NS.BRAND_ICON = "Interface\\AddOns\\WarlordRank\\Media\\Icon"

local cachedTheme = nil
local dbInitialized = false
local cachedWeekly = nil
local cachedWeeklyKey = nil
local weeklyDirty = true
local dayKeyPruned = nil
local todaySummaryCache = { wins = 0, losses = 0, pts = 0 }

-- Reglas de negocio WoW Forever (tabla exacta de 14 rangos sumando 24,750 pts)
NS.R14_TARGET = 24750
NS.RANK_FACTION_ID = 2800
NS.PTS_NORMAL_WIN = 100
NS.PTS_NORMAL_LOSS = 25
NS.PTS_BONUS_WIN = 150
NS.PTS_BONUS_LOSS = 35
NS.PTS_BONUS_WIN_EXTRA = 50
NS.PTS_BONUS_LOSS_EXTRA = 10
NS.QUEST_PTS = 500
NS.MAX_HISTORY = 500
NS.MAX_QUEUE_SAMPLES = 200

NS.RANK_TABLE = {
	{ rank = 1,  req = 750,  cum = 750,   week = 1 },
	{ rank = 2,  req = 900,  cum = 1650,  week = 1 },
	{ rank = 3,  req = 1050, cum = 2700,  week = 1 },
	{ rank = 4,  req = 1200, cum = 3900,  week = 2 },
	{ rank = 5,  req = 1350, cum = 5250,  week = 2 },
	{ rank = 6,  req = 1500, cum = 6750,  week = 3 },
	{ rank = 7,  req = 1650, cum = 8400,  week = 4 },
	{ rank = 8,  req = 1800, cum = 10200, week = 5 },
	{ rank = 9,  req = 1950, cum = 12150, week = 6 },
	{ rank = 10, req = 2100, cum = 14250, week = 7 },
	{ rank = 11, req = 2350, cum = 16600, week = 7 },
	{ rank = 12, req = 2500, cum = 19100, week = 8 },
	{ rank = 13, req = 2650, cum = 21750, week = 9 },
	{ rank = 14, req = 3000, cum = 24750, week = 10 },
}
NS.SEASON_CAPS = { 2700, 5250, 6750, 8400, 10200, 12150, 16600, 19100, 21750, 24750 }
NS.SEASON_CAP_BY_INC = {
	[2550] = 5250,
	[1500] = 6750,
	[1650] = 8400,
	[1800] = 10200,
	[1950] = 12150,
	[4450] = 16600,
	[2500] = 19100,
	[2650] = 21750,
	[3000] = 24750,
}
local SINGLE_RANK_REQ = {}
for _, rRow in ipairs(NS.RANK_TABLE) do
	SINGLE_RANK_REQ[rRow.req] = true
end

function NS:GetSeasonWeekForCap(capVal)
	capVal = tonumber(capVal) or 0
	local caps = self.SEASON_CAPS or {}
	local wkIdx, prevCap, nextCap = 1, 0, nil
	for i = 1, #caps do
		if caps[i] >= capVal then
			wkIdx = i
			prevCap = (i > 1) and caps[i - 1] or 0
			nextCap = caps[i + 1]
			break
		end
		if i == #caps then
			wkIdx = #caps
			prevCap = (#caps > 1) and caps[#caps - 1] or 0
			nextCap = nil
		end
	end
	local weekInc = (wkIdx > 1) and (caps[wkIdx] - caps[wkIdx - 1]) or (caps[1] or 2700)
	local maxRank, cum = 0, 0
	for i = 1, #(self.RANK_TABLE or {}) do
		cum = cum + (self.RANK_TABLE[i].req or 0)
		if cum <= capVal then
			maxRank = i
		else
			break
		end
	end
	return wkIdx, prevCap, nextCap, weekInc, maxRank
end

function NS:GetSeasonCapFromIncrease(inc)
	inc = tonumber(inc) or 0
	return self.SEASON_CAP_BY_INC and self.SEASON_CAP_BY_INC[inc] or nil
end

function NS:IsValidWeeklyCapCandidate(capVal, totalPts, rankMax)
	capVal = tonumber(capVal)
	if not capVal or capVal <= 0 then return false end
	capVal = math.floor(capVal + 0.5)
	local r14 = math.max(self.R14_TARGET or 24750, (self.db and tonumber(self.db.r14Target)) or 24750)
	local maxAllowed = math.max(30000, r14)
	if capVal < 2700 or capVal > maxAllowed then return false end
	if capVal < math.max(0, tonumber(totalPts) or 0) then return false end
	if SINGLE_RANK_REQ[capVal] then return false end
	local rMax = tonumber(rankMax) or 0
	if rMax > 0 and capVal == rMax and capVal ~= 2700 then return false end
	return true
end

function NS:SanitizeWeeklyCap(db, sourceTag)
	db = db or self.db
	if type(db) ~= "table" then return false, 0, 0 end
	local tot = math.max(0, tonumber(db.totalPoints) or 0)
	local curCap = tonumber(db.weeklyCap) or 0
	local rMax = tonumber(db.rankMax) or 0
	local inc = tonumber(db.weeklyCapIncrease) or 0
	local r14 = math.max(self.R14_TARGET or 24750, tonumber(db.r14Target) or 24750)
	local incCap = self:GetSeasonCapFromIncrease(inc)
	local capInvalid = not self:IsValidWeeklyCapCandidate(curCap, tot, rMax)
	local behindInc = (incCap and incCap >= tot and curCap < incCap) and true or false
	if capInvalid or behindInc then
		local bestCap = nil
		if incCap and incCap >= tot and incCap <= math.max(30000, r14) then
			bestCap = incCap
		else
			local needMin = math.max(2700, tot)
			for i = 1, #(self.SEASON_CAPS or {}) do
				if self.SEASON_CAPS[i] >= needMin then
					bestCap = self.SEASON_CAPS[i]
					break
				end
			end
			if not bestCap then
				bestCap = math.max(2700, math.min(math.max(30000, r14), tot))
			end
		end
		if bestCap and bestCap ~= curCap then
			local oldCap = curCap
			db.weeklyCap = bestCap
			self:Debug(string.format("Cap auto-validado (%s): %d -> %d (Total %d, Inc %d)",
				tostring(sourceTag or "?"), oldCap, bestCap, tot, inc))
			return true, oldCap, bestCap
		end
	end
	if inc <= 0 and curCap >= 5250 then
		local wkIdx, _, _, wkInc = self:GetSeasonWeekForCap(curCap)
		if self.SEASON_CAPS and self.SEASON_CAPS[wkIdx] == curCap and wkInc and wkInc > 0 then
			db.weeklyCapIncrease = wkInc
		end
	end
	return false, curCap, curCap
end

function NS:SetValidatedWeeklyCap(capVal, totalPts, sourceTag)
	local db = self:EnsureDB()
	local tot = math.max(tonumber(totalPts) or 0, tonumber(db.totalPoints) or 0)
	if not self:IsValidWeeklyCapCandidate(capVal, tot, db.rankMax) then
		return false
	end
	capVal = math.floor(tonumber(capVal) + 0.5)
	local incCap = self:GetSeasonCapFromIncrease(db.weeklyCapIncrease)
	if incCap and incCap > capVal and sourceTag ~= "ui" and sourceTag ~= "cmd" then
		return false
	end
	if db.weeklyCap ~= capVal then
		db.weeklyCap = capVal
		return true
	end
	return false
end

-- Epoca del reset semanal de WoW Forever (martes 08:00 UTC)
local WEEKLY_RESET_EPOCH = 1793692800
local WEEK_SEC = 7 * 86400

-- Paletas visuales por clase (compatibles con todas las clases)
local CLASS_PALETTES = {
	SHAMAN      = { r = 0.00, g = 0.52, b = 0.92, glow = { 0.25, 0.78, 1.00 }, hdr = { 0.03, 0.09, 0.18 } },
	WARRIOR     = { r = 0.78, g = 0.61, b = 0.43, glow = { 0.94, 0.76, 0.54 }, hdr = { 0.14, 0.10, 0.06 } },
	PALADIN     = { r = 0.96, g = 0.55, b = 0.73, glow = { 1.00, 0.72, 0.86 }, hdr = { 0.17, 0.07, 0.12 } },
	HUNTER      = { r = 0.67, g = 0.83, b = 0.45, glow = { 0.78, 0.95, 0.54 }, hdr = { 0.09, 0.14, 0.05 } },
	ROGUE       = { r = 1.00, g = 0.88, b = 0.28, glow = { 1.00, 0.96, 0.48 }, hdr = { 0.16, 0.14, 0.04 } },
	PRIEST      = { r = 0.90, g = 0.93, b = 0.98, glow = { 1.00, 1.00, 1.00 }, hdr = { 0.11, 0.12, 0.15 } },
	DEATHKNIGHT = { r = 0.82, g = 0.18, b = 0.28, glow = { 0.96, 0.32, 0.40 }, hdr = { 0.16, 0.04, 0.06 } },
	MAGE        = { r = 0.25, g = 0.78, b = 0.94, glow = { 0.48, 0.90, 1.00 }, hdr = { 0.04, 0.12, 0.17 } },
	WARLOCK     = { r = 0.58, g = 0.51, b = 0.94, glow = { 0.76, 0.68, 1.00 }, hdr = { 0.10, 0.07, 0.17 } },
	DRUID       = { r = 1.00, g = 0.52, b = 0.08, glow = { 1.00, 0.68, 0.28 }, hdr = { 0.17, 0.08, 0.03 } },
}

-- Estadisticas en memoria de sesion
NS.session = { wins = 0, losses = 0, pts = 0, playSec = 0, streak = 0 }
NS.lastChatPointsAt = 0
NS.lastAutoMatchPtsAt = 0
NS.lastAutoMatchPts = 0
NS.lastWeeklyTurnInAt = 0
NS.lastWeeklyTurnInId = nil
NS.lastTurnedInQuest = nil
NS.lastConfirmedServerTotal = nil
NS.lastServerPtsGain = 0
NS.lastServerPtsGainAt = 0
NS.lastServerPtsGainUsed = true
NS.lastChatMatchPts = 0
NS.lastChatMatchPtsAt = 0
NS.lastChatMatchPtsUsed = true
NS.lastBonusDetectedAt = 0
NS.lastServerPtsRemaining = 0
NS.lastChatBonusExtra = 0
NS.lastChatBonusExtraAt = 0
NS.lastChatBonusExtraUsed = true
NS.milestonesArmed = false
NS.baselineRank = nil
NS.baselineCappedWeek = nil

-- Defaults persistentes por personaje
local DEFAULTS = {
	totalPoints = 0,
	weeklyCap = 8400,
	weeklyCapIncrease = 0,
	rankNumber = 0,
	rankName = "",
	rankCurrent = 0,
	rankMax = 750,
	rankMaxRank = 0,
	rankMaxVerified = false,
	rankMaxByRank = {},
	rankProgressPct = 0,
	hkToday = 0,
	hkYesterday = 0,
	hkYesterdayTracked = 0,
	hkWeek = 0,
	hkLastWeek = 0,
	hkLastWeekTracked = 0,
	hkDayResetAt = 0,
	hkLifetime = 0,
	highestRankNumber = 0,
	highestRankName = "",
	language = "auto",
	autoMode = true,
	bonusMode = false,
	useRealStats = true,
	autoWR = true,
	autoQueue = true,
	autoMatch = true,
	settingsSchemaVer = 0,
	autoQuests = true,
	expectedWeeklies = 1,
	detectedQuests = 0,
	pendingQuests = 0,
	manualQuestPts = 500,
	weekKey = 0,
	weekResetAt = 0,
	knownWeeklyQuests = {},
	oneTimeCompletedQuests = {},
	prevWeekCompletedIDs = {},
	weeklySchemaVer = 0,
	historySchemaVer = 0,
	weeklyCompleted = {},
	weeklyChatCompleted = 0,
	weeklyChatCompletedPts = 0,
	activeWeeklyList = {},
	autoHours = true,
	hoursPerDay = 8,
	manualWinrate = 50,
	manualQueueMin = 9,
	manualMatchMin = 14,
	dailyPlaySec = {},
	queueSamples = {},
	docked = true,
	embedPvP = true,
	soundAlerts = true,
	uiScale = 1.0,
	shown = true,
	collapsed = false,
	activeTab = "overview",
	manualOpen = false,
	debug = false,
	pos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 0 },
	cachedPvPFrame = nil,
	lastScanAt = 0,
	lastRankScanAt = 0,
	r14Target = 24750,
	avIgnored = 0,
	rankCurrencyID = nil,
	observedMapBonus = {},
	holidayBonusMap = nil,
	holidayBonusAt = 0,
	minimap = { hide = false, angle = 220 },
	history = {},
}

-- Tabla de localizacion (poblada dinamicamente por Locale.lua)
NS.L = NS.L or {}

-- Helpers generales (seguros frente a secret values)
function NS.IsPlain(v)
	if v == nil then return true end
	if issecretvalue and issecretvalue(v) then return false end
	return true
end

function NS.StripColors(str)
	if type(str) ~= "string" then return "" end
	str = string.gsub(str, "|[cC][nN][^:]+:", "")
	str = string.gsub(str, "|[cC]%x%x%x%x%x%x%x%x", "")
	str = string.gsub(str, "|[rR]", "")
	str = string.gsub(str, "|T.-|t", "")
	str = string.gsub(str, "|A.-|a", "")
	str = string.gsub(str, "|K.-|k", "")
	str = string.gsub(str, "|H.-|h(.-)|h", "%1")
	return str
end

function NS.ParseNumber(str)
	if type(str) == "number" then
		if str ~= str or str == math.huge or str == -math.huge then return nil end
		return str
	end
	if type(str) ~= "string" then return nil end
	local clean = string.gsub(str, "\194\160", "")
	clean = string.gsub(clean, "\226\128\175", "")
	clean = string.gsub(clean, "[%s%.,]", "")
	local num = tonumber(clean)
	if not num or num ~= num or num == math.huge or num == -math.huge then return nil end
	return num
end

function NS.Print(msg)
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		local t = NS:GetTheme()
		local hex = NS.RGBToHex(t.classColor[1], t.classColor[2], t.classColor[3])
		DEFAULT_CHAT_FRAME:AddMessage("|cff" .. hex .. "[Warlord|r|cffffcc33Rank|r |cff55ccffForever|r|cff" .. hex .. "]|r " .. tostring(msg))
	end
end

function NS.Debug(msg)
	if NS.db and NS.db.debug then
		NS.Print("|cffaaaaaa[Debug]|r " .. tostring(msg))
	end
end

function NS.Clamp(val, minV, maxV)
	if type(val) ~= "number" or val ~= val then return minV end
	if val < minV then return minV end
	if val > maxV then return maxV end
	return val
end

function NS.RGBToHex(r, g, b)
	return string.format("%02x%02x%02x",
		math.floor(NS.Clamp(r or 1, 0, 1) * 255 + 0.5),
		math.floor(NS.Clamp(g or 1, 0, 1) * 255 + 0.5),
		math.floor(NS.Clamp(b or 1, 0, 1) * 255 + 0.5))
end

function NS.FormatMMSS(sec)
	sec = math.max(0, math.floor((tonumber(sec) or 0) + 0.5))
	local m = math.floor(sec / 60)
	local s = sec % 60
	return string.format("%02d:%02d", m, s)
end

function NS.FormatHours(h)
	h = math.max(0, tonumber(h) or 0)
	if h <= 0 then
		return "0m"
	elseif h < 1 then
		return string.format("%.0fm", math.max(1, math.floor(h * 60 + 0.5)))
	elseif h >= 100 then
		return string.format("%.0fh", h)
	end
	return string.format("%.1fh", h)
end

function NS.FormatDays(d)
	d = math.max(0, tonumber(d) or 0)
	local dUnit = (NS.L and NS.L.DAY_SHORT) or "d"
	if d >= 100 then
		return string.format("%.0f%s", d, dUnit)
	end
	return string.format("%.1f%s", d, dUnit)
end

function NS.FormatMin(m)
	m = math.max(0, tonumber(m) or 0)
	if math.abs(m - math.floor(m + 0.5)) < 0.05 then
		return string.format("%.0fm", m)
	end
	return string.format("%.1fm", m)
end

function NS.FormatResetCountdown(sec)
	sec = math.max(0, math.floor((tonumber(sec) or 0) + 0.5))
	local d = math.floor(sec / 86400)
	local h = math.floor((sec % 86400) / 3600)
	local m = math.floor((sec % 3600) / 60)
	if d > 0 then
		local dUnit = (NS.L and NS.L.DAY_SHORT) or "d"
		return string.format("%d%s %dh", d, dUnit, h)
	end
	if h == 0 then
		return string.format("%dm", m)
	end
	return string.format("%dh %dm", h, m)
end

function NS.FormatShortDate(ts)
	ts = tonumber(ts)
	if not ts or ts <= 0 or type(date) ~= "function" then return "" end
	local okToday, todayKey = pcall(date, "%Y-%m-%d")
	local okKey, tsKey = pcall(date, "%Y-%m-%d", ts)
	if okToday and okKey and todayKey == tsKey then
		local okHm, hm = pcall(date, "%H:%M", ts)
		if okHm and type(hm) == "string" then return hm end
	end
	local okDm, dm = pcall(date, "%d/%m", ts)
	return (okDm and type(dm) == "string") and dm or ""
end

function NS.FormatFullDateTime(ts)
	ts = tonumber(ts)
	if not ts or ts <= 0 or type(date) ~= "function" then return "-" end
	local ok, s = pcall(date, "%d/%m/%Y %H:%M", ts)
	return (ok and type(s) == "string") and s or "-"
end

function NS.FormatNumber(n)
	n = tonumber(n)
	if not n or n ~= n or n == math.huge or n == -math.huge then return "0" end
	n = math.floor(n + 0.5)
	if n < 0 then
		return "-" .. NS.FormatNumber(-n)
	end
	local s = tostring(n)
	local rev = string.reverse(s)
	rev = string.gsub(rev, "(%d%d%d)", "%1,")
	s = string.reverse(rev)
	if string.sub(s, 1, 1) == "," then
		s = string.sub(s, 2)
	end
	return s
end

function NS.FormatCompact(n)
	n = tonumber(n)
	if not n or n ~= n or n == math.huge or n == -math.huge then return "0" end
	n = math.floor(n + 0.5)
	if n >= 1000000 then
		return string.format("%.1fM", n / 1000000)
	elseif n >= 10000 then
		return string.format("%.1fk", n / 1000)
	end
	return NS.FormatNumber(n)
end

-- Paleta dinamica por clase del jugador + acento de faccion (en cache, cero asignaciones por frame)
function NS:GetTheme()
	if cachedTheme then
		return cachedTheme
	end

	local className, classFile
	if type(UnitClass) == "function" then
		className, classFile = UnitClass("player")
	end
	local pal = classFile and CLASS_PALETTES[classFile] or nil
	local r, g, b
	if pal then
		r, g, b = pal.r, pal.g, pal.b
	elseif classFile and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[classFile] then
		local rc = _G.RAID_CLASS_COLORS[classFile]
		r, g, b = rc.r or 0.85, rc.g or 0.25, rc.b or 0.25
	else
		r, g, b = 0.88, 0.22, 0.22
	end

	local glow = pal and pal.glow or { math.min(1, r + 0.2), math.min(1, g + 0.2), math.min(1, b + 0.2) }
	local hdr = pal and pal.hdr or { r * 0.16, g * 0.16, b * 0.16 }
	local border = { math.max(0.18, r * 0.72), math.max(0.18, g * 0.72), math.max(0.18, b * 0.72) }

	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local isAlliance = (faction == "Alliance")

	local theme = {
		classFile = classFile or "WARRIOR",
		className = className or (classFile or "PvP"),
		classColor = { r, g, b },
		classHex = NS.RGBToHex(r, g, b),
		accent = { r, g, b },
		glow = glow,
		border = border,
		header = hdr,
		faction = isAlliance and "Alliance" or "Horde",
		factionColor = isAlliance and { 0.22, 0.56, 0.96 } or { 0.88, 0.18, 0.18 },
		crest = isAlliance and "Interface\\PVPFrame\\PVP-Currency-Alliance" or "Interface\\PVPFrame\\PVP-Currency-Horde",
		crestFallback = isAlliance and "Interface\\Icons\\INV_BannerPVP_02" or "Interface\\Icons\\INV_BannerPVP_01",
	}

	if classFile then
		cachedTheme = theme
	end
	return theme
end

function NS:GetFactionTheme()
	return self:GetTheme()
end

function NS:GetRankIconPath(rankNum)
	rankNum = tonumber(rankNum) or 0
	if rankNum >= 1 and rankNum <= 15 then
		return string.format("Interface\\PvPRankBadges\\PvPRank%02d", rankNum)
	end
	return nil
end

-- Reloj diario: prioriza reloj oficial del servidor si existe, con respaldo 08:00 UTC
function NS:GetDailyResetInfo()
	local DAY_SEC = 86400
	local now = (time and time()) or WEEKLY_RESET_EPOCH
	local srvSec = nil
	if _G.C_DateAndTime and type(_G.C_DateAndTime.GetSecondsUntilDailyReset) == "function" then
		local ok, sec = pcall(_G.C_DateAndTime.GetSecondsUntilDailyReset)
		if ok and self.IsPlain(sec) and type(sec) == "number" and sec >= 60 and sec <= DAY_SEC + 3600 then
			srvSec = sec
		end
	end
	if srvSec then
		return srvSec, (now + srvSec)
	end
	local dayIdx = math.floor((now - WEEKLY_RESET_EPOCH) / DAY_SEC) + 1
	local nextDaily = WEEKLY_RESET_EPOCH + dayIdx * DAY_SEC
	return math.max(0, nextDaily - now), nextDaily
end

-- Reloj semanal: ambas ramas alineadas al mismo weekKey (evita rebotes en recargas)
function NS:GetWeeklyResetInfo()
	local now = (time and time()) or WEEKLY_RESET_EPOCH
	local srvSec = nil
	if _G.C_DateAndTime and type(_G.C_DateAndTime.GetSecondsUntilWeeklyReset) == "function" then
		local ok, sec = pcall(_G.C_DateAndTime.GetSecondsUntilWeeklyReset)
		if ok and self.IsPlain(sec) and type(sec) == "number" and sec >= 60 and sec <= WEEK_SEC + 3600 then
			srvSec = sec
		end
	end
	if srvSec then
		local nextReset = now + srvSec
		local weekKey = math.floor(((nextReset - WEEKLY_RESET_EPOCH) + 10800) / WEEK_SEC)
		return weekKey, srvSec, nextReset
	end
	local weekKey = math.floor((now - WEEKLY_RESET_EPOCH) / WEEK_SEC) + 1
	local nextReset = WEEKLY_RESET_EPOCH + weekKey * WEEK_SEC
	local secUntil = math.max(0, nextReset - now)
	return weekKey, secUntil, nextReset
end

-- Detecta titulos de misiones unicas de temporada / catch-up (ej. Field of Honor: Week 1..10)
function NS.IsOneTimeSeasonalQuestTitle(title)
	if type(title) ~= "string" or title == "" then return false end
	local low = string.lower(NS.FoldLatin and NS.FoldLatin(title) or title)
	if string.find(low, "week%s*%d+")
		or string.find(low, "semana%s*%d+")
		or string.find(low, "woche%s*%d+")
		or string.find(low, "semaine%s*%d+")
		or string.find(low, "settimana%s*%d+")
		or string.find(low, "недел[^%d]*%d+")
		or string.find(title, "%d+%s*주차")
		or string.find(title, "第%s*%d+%s*周")
		or string.find(title, "第%s*%d+%s*週") then
		return true
	end
	if string.find(low, "field of honor", 1, true)
		or string.find(low, "campo de honor", 1, true)
		or string.find(low, "campo de honra", 1, true)
		or string.find(low, "schlachtfeld der ehre", 1, true)
		or string.find(low, "champ d'honneur", 1, true)
		or string.find(low, "campo d'onore", 1, true)
		or string.find(low, "поле чести", 1, true)
		or string.find(title, "명예의 전장", 1, true)
		or string.find(title, "荣誉之地", 1, true)
		or string.find(title, "榮譽之地", 1, true) then
		return true
	end
	return false
end

-- Lector y escritor retrocompatibles para metadatos de misiones semanales/PvP
function NS.GetKnownQuestMeta(entry, fallbackTitle)
	local defPts = NS.QUEST_PTS or 500
	if type(entry) == "table" then
		local t = (type(entry.title) == "string" and entry.title ~= "" and entry.title) or fallbackTitle or ""
		local p = (type(entry.pts) == "number" and entry.pts > 0) and entry.pts or defPts
		return t, p, (entry.verified and true or false), (entry.oneTime and true or false)
	elseif type(entry) == "string" then
		local t = (entry ~= "" and entry) or fallbackTitle or ""
		return t, defPts, false, NS.IsOneTimeSeasonalQuestTitle(t)
	end
	return fallbackTitle or "", defPts, false, NS.IsOneTimeSeasonalQuestTitle(fallbackTitle)
end

function NS:MarkWeeklyDirty()
	weeklyDirty = true
end

function NS:CheckDailyHKRollover(liveLife, liveToday, liveYesterday)
	local db = self:EnsureDB()
	local _, nextDaily = self:GetDailyResetInfo()
	local now = (time and time()) or WEEKLY_RESET_EPOCH

	local curLife = math.max(0, tonumber(liveLife) or tonumber(db.hkLifetime) or 0)
	if not liveLife and type(GetPVPLifetimeStats) == "function" then
		local okL, v1 = pcall(GetPVPLifetimeStats)
		if okL and self.IsPlain(v1) and type(v1) == "number" and v1 > curLife then
			curLife = v1
		end
	end

	local curToday = tonumber(liveToday)
	if curToday == nil and type(GetPVPSessionStats) == "function" then
		local okS, hk = pcall(GetPVPSessionStats)
		if okS and self.IsPlain(hk) and type(hk) == "number" then
			curToday = hk
		end
	end
	curToday = math.max(0, tonumber(curToday) or tonumber(db.hkToday) or 0)

	local curYest = tonumber(liveYesterday)
	if curYest == nil and type(GetPVPYesterdayStats) == "function" then
		local okY, hk = pcall(GetPVPYesterdayStats)
		if okY and self.IsPlain(hk) and type(hk) == "number" then
			curYest = hk
		end
	end
	curYest = math.max(0, tonumber(curYest) or 0)

	if (db.hkDayResetAt or 0) <= 0 then
		db.hkDayResetAt = nextDaily
		if curLife > 0 and (type(db.hkDayStartLifetime) ~= "number" or db.hkDayStartLifetime < 0 or db.hkDayStartLifetime > curLife) then
			db.hkDayStartLifetime = math.max(0, curLife - curToday)
		end
		if curYest > (tonumber(db.hkYesterdayTracked) or 0) then
			db.hkYesterdayTracked = curYest
		end
		return false
	end

	local passedDay = (now >= (db.hkDayResetAt - 120))
	local serverJumped = (nextDaily > (db.hkDayResetAt + 21600))
	if passedDay or serverJumped then
		local daysElapsed = math.max(1, math.floor(((nextDaily - db.hkDayResetAt) + 21600) / 86400))
		local preResetLife = math.max(0, curLife - curToday)
		if daysElapsed == 1 then
			local prevDayHK = tonumber(db.hkToday) or 0
			if type(db.hkDayStartLifetime) == "number" and preResetLife >= db.hkDayStartLifetime then
				prevDayHK = math.max(prevDayHK, preResetLife - db.hkDayStartLifetime)
			end
			db.hkYesterdayTracked = math.max(curYest, prevDayHK)
		else
			db.hkYesterdayTracked = curYest
		end
		db.hkDayStartLifetime = preResetLife
		db.hkDayResetAt = nextDaily
		db.hkToday = curToday
		db.hkYesterday = math.max(curYest, db.hkYesterdayTracked or 0)
		return true
	end

	if math.abs(nextDaily - db.hkDayResetAt) <= 7200 then
		db.hkDayResetAt = nextDaily
	end
	return false
end

function NS:CheckWeeklyRollover()
	local db = self:EnsureDB()
	local wk, _, nextReset = self:GetWeeklyResetInfo()
	local now = (time and time()) or WEEKLY_RESET_EPOCH

	if (db.weekResetAt or 0) <= 0 then
		db.weekResetAt = nextReset
		db.weekKey = wk
		return
	end

	local passedReset = (now >= (db.weekResetAt - 120))
	local serverJumped = (nextReset > (db.weekResetAt + 43200))
	if passedReset or serverJumped then
		self:Debug("Nuevo ciclo semanal detectado (" .. tostring(wk) .. "): transfiriendo HK semanales y reiniciando semanales.")

		local curLife = math.max(0, tonumber(db.hkLifetime) or 0)
		if type(GetPVPLifetimeStats) == "function" then
			local okL, v1 = pcall(GetPVPLifetimeStats)
			if okL and self.IsPlain(v1) and type(v1) == "number" and v1 > curLife then
				curLife = v1
			end
		end
		local curToday = tonumber(db.hkToday) or 0
		if type(GetPVPSessionStats) == "function" then
			local okS, hk = pcall(GetPVPSessionStats)
			if okS and self.IsPlain(hk) and type(hk) == "number" then
				curToday = math.max(0, hk)
			end
		end

		local weeksElapsed = math.max(1, math.floor(((nextReset - db.weekResetAt) + 43200) / WEEK_SEC))
		local preResetLife = math.max(0, curLife - curToday)
		if weeksElapsed == 1 then
			local prevWeekHK = tonumber(db.hkWeek) or 0
			if type(db.hkWeekStartLifetime) == "number" and preResetLife >= db.hkWeekStartLifetime then
				prevWeekHK = math.max(prevWeekHK, preResetLife - db.hkWeekStartLifetime)
			end
			db.hkLastWeekTracked = prevWeekHK
			db.hkLastWeek = prevWeekHK
		else
			db.hkLastWeekTracked = 0
			db.hkLastWeek = 0
		end
		db.hkWeekStartLifetime = preResetLife
		db.hkWeek = curToday
		if self.ResetAutoScanFlag then self:ResetAutoScanFlag() end

		db.prevWeekCompletedIDs = db.prevWeekCompletedIDs or {}
		db.oneTimeCompletedQuests = db.oneTimeCompletedQuests or {}
		for qid, info in pairs(db.weeklyCompleted or {}) do
			local kTitle, kPts, _, kOneTime = NS.GetKnownQuestMeta(db.knownWeeklyQuests and db.knownWeeklyQuests[qid])
			local qTitle = (type(info) == "table" and type(info.title) == "string" and info.title ~= "" and info.title)
				or (kTitle ~= "" and kTitle)
				or ("#" .. tostring(qid))
			local qPts = (type(info) == "table" and type(info.pts) == "number" and info.pts > 0 and info.pts)
				or kPts
				or self.QUEST_PTS
			local isOT = (type(info) == "table" and info.oneTime) or kOneTime or NS.IsOneTimeSeasonalQuestTitle(qTitle)
			if isOT then
				db.oneTimeCompletedQuests[qid] = { title = qTitle, pts = qPts, weekKey = db.weekKey }
				if db.knownWeeklyQuests then db.knownWeeklyQuests[qid] = nil end
			else
				db.prevWeekCompletedIDs[qid] = { title = qTitle, pts = qPts, weekKey = db.weekKey }
			end
		end

		db.weekKey = wk
		db.weekResetAt = nextReset
		db.weeklyCompleted = {}
		db.weeklyChatCompleted = 0
		db.weeklyChatCompletedPts = 0
		db.activeWeeklyList = {}
		db.observedMapBonus = {}
		db.holidayBonusMap = nil
		db.holidayBonusAt = 0
		self.baselineCappedWeek = nil
		self:SanitizeWeeklyCap(db, "pre-rollover")
		if self.SEASON_CAPS and #self.SEASON_CAPS > 0 then
			local curWk = self:GetSeasonWeekForCap(db.weeklyCap or 2700)
			local nextWk = self.Clamp(curWk + weeksElapsed, 1, #self.SEASON_CAPS)
			local steppedCap = self.SEASON_CAPS[nextWk]
			if steppedCap and steppedCap > (tonumber(db.weeklyCap) or 0) then
				db.weeklyCap = steppedCap
				db.weeklyCapIncrease = (nextWk > 1) and (self.SEASON_CAPS[nextWk] - self.SEASON_CAPS[nextWk - 1]) or self.SEASON_CAPS[1]
			end
		end
		self:SanitizeWeeklyCap(db, "rollover")
		self:MarkWeeklyDirty()
	else
		db.weekKey = wk
		if math.abs(nextReset - db.weekResetAt) <= 7200 then
			db.weekResetAt = nextReset
		end
	end
end

local function CopyDefaults(src, dst)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then
				dst[k] = {}
			end
			CopyDefaults(v, dst[k])
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
end

local function FiniteNum(v, fallback)
	v = tonumber(v)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

function NS:ValidateDB(db)
	db = db or self.db
	if type(db) ~= "table" then return end

	db.r14Target = math.floor(self.Clamp(FiniteNum(db.r14Target, self.R14_TARGET), self.R14_TARGET, 100000) + 0.5)
	db.totalPoints = math.floor(self.Clamp(FiniteNum(db.totalPoints, 0), 0, 200000) + 0.5)
	db.weeklyCapIncrease = math.floor(self.Clamp(FiniteNum(db.weeklyCapIncrease, 0), 0, 25000) + 0.5)
	db.rankNumber = math.floor(self.Clamp(FiniteNum(db.rankNumber, 0), 0, 14) + 0.5)
	db.highestRankNumber = math.floor(self.Clamp(FiniteNum(db.highestRankNumber, 0), db.rankNumber, 14) + 0.5)
	if type(db.rankName) ~= "string" then db.rankName = "" end
	if type(db.highestRankName) ~= "string" then db.highestRankName = "" end

	if db.rankNumber >= 14 then
		db.rankCurrent = 0
		db.rankMax = 0
	else
		local rIdx = db.rankNumber
		local tRow = self.RANK_TABLE and self.RANK_TABLE[rIdx + 1]
		local expMax = (type(db.rankMaxByRank) == "table" and type(db.rankMaxByRank[rIdx]) == "number" and db.rankMaxByRank[rIdx] > 0 and db.rankMaxByRank[rIdx])
			or (tRow and tRow.req)
			or (750 + rIdx * 150)
		local rawMax = FiniteNum(db.rankMax, expMax)
		db.rankMax = math.max(1, math.floor(((rawMax >= 200 and rawMax <= 10000) and rawMax or expMax) + 0.5))
		db.rankCurrent = math.floor(self.Clamp(FiniteNum(db.rankCurrent, 0), 0, db.rankMax) + 0.5)
	end

	db.hkToday = math.max(0, math.floor(FiniteNum(db.hkToday, 0) + 0.5))
	db.hkYesterday = math.max(0, math.floor(FiniteNum(db.hkYesterday, 0) + 0.5))
	db.hkYesterdayTracked = math.max(0, math.floor(FiniteNum(db.hkYesterdayTracked, 0) + 0.5))
	db.hkWeek = math.max(0, math.floor(FiniteNum(db.hkWeek, 0) + 0.5))
	db.hkLastWeek = math.max(0, math.floor(FiniteNum(db.hkLastWeek, 0) + 0.5))
	db.hkLastWeekTracked = math.max(0, math.floor(FiniteNum(db.hkLastWeekTracked, 0) + 0.5))
	db.hkLifetime = math.max(db.hkToday, db.hkWeek, math.floor(FiniteNum(db.hkLifetime, 0) + 0.5))

	db.manualWinrate = math.floor(self.Clamp(FiniteNum(db.manualWinrate, 50), 0, 100) + 0.5)
	db.manualQueueMin = math.floor(self.Clamp(FiniteNum(db.manualQueueMin, 9), 0, 60) * 2 + 0.5) / 2
	db.manualMatchMin = math.floor(self.Clamp(FiniteNum(db.manualMatchMin, 14), 1, 60) + 0.5)
	db.hoursPerDay = math.floor(self.Clamp(FiniteNum(db.hoursPerDay, 8), 0.5, 24) * 2 + 0.5) / 2
	db.pendingQuests = math.floor(self.Clamp(FiniteNum(db.pendingQuests, 0), 0, 10) + 0.5)
	db.expectedWeeklies = math.floor(self.Clamp(FiniteNum(db.expectedWeeklies, 1), 1, 10) + 0.5)
	db.manualQuestPts = math.floor(self.Clamp(FiniteNum(db.manualQuestPts, self.QUEST_PTS), 100, 3000) + 0.5)
	db.uiScale = math.floor(self.Clamp(FiniteNum(db.uiScale, 1.0), 0.75, 1.35) * 100 + 0.5) / 100
	db.avIgnored = math.max(0, math.floor(FiniteNum(db.avIgnored, 0) + 0.5))

	if db.activeTab ~= "overview" and db.activeTab ~= "history" and db.activeTab ~= "settings" then
		db.activeTab = "overview"
	end
	if type(db.pos) ~= "table" then
		db.pos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 0 }
	else
		if type(db.pos.point) ~= "string" then db.pos.point = "CENTER" end
		if type(db.pos.relPoint) ~= "string" then db.pos.relPoint = "CENTER" end
		db.pos.x = math.floor(self.Clamp(FiniteNum(db.pos.x, 0), -4000, 4000) + 0.5)
		db.pos.y = math.floor(self.Clamp(FiniteNum(db.pos.y, 0), -4000, 4000) + 0.5)
	end
	if type(db.minimap) ~= "table" then
		db.minimap = { hide = false, angle = 220 }
	else
		db.minimap.hide = db.minimap.hide and true or false
		db.minimap.angle = FiniteNum(db.minimap.angle, 220)
	end

	if type(db.history) ~= "table" then db.history = {} end
	if type(db.queueSamples) ~= "table" then db.queueSamples = {} end
	if type(db.dailyPlaySec) ~= "table" then db.dailyPlaySec = {} end
	if type(db.knownWeeklyQuests) ~= "table" then db.knownWeeklyQuests = {} end
	if type(db.oneTimeCompletedQuests) ~= "table" then db.oneTimeCompletedQuests = {} end
	if type(db.prevWeekCompletedIDs) ~= "table" then db.prevWeekCompletedIDs = {} end
	if type(db.weeklyCompleted) ~= "table" then db.weeklyCompleted = {} end
	if type(db.activeWeeklyList) ~= "table" then db.activeWeeklyList = {} end
	if type(db.observedMapBonus) ~= "table" then db.observedMapBonus = {} end
	if type(db.rankMaxByRank) ~= "table" then db.rankMaxByRank = {} end

	local cleanSamples = {}
	local maxSamples = self.MAX_QUEUE_SAMPLES or 200
	for i = 1, #db.queueSamples do
		local v = FiniteNum(db.queueSamples[i], nil)
		if v and v >= 5 and v <= 7200 then
			table.insert(cleanSamples, math.floor(v + 0.5))
		end
	end
	if #cleanSamples > maxSamples then
		local trimmedSamples = {}
		for i = #cleanSamples - maxSamples + 1, #cleanSamples do
			table.insert(trimmedSamples, cleanSamples[i])
		end
		db.queueSamples = trimmedSamples
	else
		db.queueSamples = cleanSamples
	end

	local badPlayKeys = {}
	for k, v in pairs(db.dailyPlaySec) do
		local n = (type(k) == "string") and FiniteNum(v, nil) or nil
		if n and n > 0 then
			db.dailyPlaySec[k] = math.min(86400, math.floor(n + 0.5))
		else
			table.insert(badPlayKeys, k)
		end
	end
	for i = 1, #badPlayKeys do
		db.dailyPlaySec[badPlayKeys[i]] = nil
	end

	local cleanHist = {}
	local maxHist = self.MAX_HISTORY or 500
	for i = 1, #db.history do
		local h = db.history[i]
		if type(h) == "table" then
			h.win = h.win and true or false
			h.bonus = h.bonus and true or false
			h.pts = math.floor(self.Clamp(FiniteNum(h.pts, h.win and self.PTS_NORMAL_WIN or self.PTS_NORMAL_LOSS), 0, 5000) + 0.5)
			h.queueSec = math.floor(self.Clamp(FiniteNum(h.queueSec, 0), 0, 14400) + 0.5)
			h.matchSec = math.floor(self.Clamp(FiniteNum(h.matchSec, 0), 0, 14400) + 0.5)
			h.time = math.max(0, math.floor(FiniteNum(h.time, 0) + 0.5))
			if type(h.map) ~= "string" then h.map = "" end
			table.insert(cleanHist, h)
		end
	end
	if #cleanHist > maxHist then
		local trimmedHist = {}
		for i = #cleanHist - maxHist + 1, #cleanHist do
			table.insert(trimmedHist, cleanHist[i])
		end
		db.history = trimmedHist
	else
		db.history = cleanHist
	end

	local badBonusKeys = {}
	for k, rec in pairs(db.observedMapBonus) do
		if type(k) == "string" and type(rec) == "table" then
			rec.bonus = rec.bonus and true or false
			rec.at = math.max(0, math.floor(FiniteNum(rec.at, 0) + 0.5))
			rec.weekKey = math.max(0, math.floor(FiniteNum(rec.weekKey, 0) + 0.5))
		else
			table.insert(badBonusKeys, k)
		end
	end
	for i = 1, #badBonusKeys do
		db.observedMapBonus[badBonusKeys[i]] = nil
	end

	self:SanitizeWeeklyCap(db, "validate")
end

function NS:EnsureDB()
	if self.db and self.db == _G.WarlordRankDB and dbInitialized then
		return self.db
	end
	if type(_G.WarlordRankDB) ~= "table" then
		_G.WarlordRankDB = {}
	end
	CopyDefaults(DEFAULTS, _G.WarlordRankDB)
	self.db = _G.WarlordRankDB
	if (self.db.rankNumber or 0) > 14 or (self.db.rankNumber or 0) < 0 then
		self.db.rankNumber = 0
	end
	if (self.db.highestRankNumber or 0) > 14 or (self.db.highestRankNumber or 0) < 0 then
		self.db.highestRankNumber = math.min(14, math.max(0, self.db.rankNumber or 0))
		self.db.highestRankName = (type(self.db.rankName) == "string" and self.db.rankName) or ""
	end
	local prevSchemaVer = self.db.weeklySchemaVer or 0
	if prevSchemaVer < 3 then
		self.db.weeklySchemaVer = 3
		self.db.oneTimeCompletedQuests = self.db.oneTimeCompletedQuests or {}
		self.db.prevWeekCompletedIDs = self.db.prevWeekCompletedIDs or {}
		local activeSet = {}
		for i = 1, #(self.db.activeWeeklyList or {}) do
			local q = self.db.activeWeeklyList[i]
			if type(q) == "table" and q.id then
				activeSet[q.id] = true
				self.db.oneTimeCompletedQuests[q.id] = nil
			end
		end
		local toMove = {}
		for qid, entry in pairs(self.db.knownWeeklyQuests or {}) do
			if not activeSet[qid] then
				local kTitle, kPts, _, kOneTime = NS.GetKnownQuestMeta(entry, "#" .. tostring(qid))
				if kOneTime or NS.IsOneTimeSeasonalQuestTitle(kTitle) then
					table.insert(toMove, { id = qid, title = kTitle, pts = kPts })
				end
			end
		end
		for i = 1, #toMove do
			local m = toMove[i]
			self.db.oneTimeCompletedQuests[m.id] = { title = m.title, pts = m.pts, weekKey = self.db.weekKey or 0 }
			if self.db.knownWeeklyQuests then self.db.knownWeeklyQuests[m.id] = nil end
			if prevSchemaVer < 2 and self.db.weeklyCompleted and self.db.weeklyCompleted[m.id] and (self.db.weeklyChatCompleted or 0) == 0 then
				self.db.weeklyCompleted[m.id] = nil
			end
		end
		if (self.db.expectedWeeklies or 1) > 1 and #(self.db.activeWeeklyList or {}) <= 1 then
			self.db.expectedWeeklies = 1
		end
		self:MarkWeeklyDirty()
	end
	if (self.db.historySchemaVer or 0) < 2 then
		self.db.historySchemaVer = 2
		local cleanHist = {}
		local lastKeptMap, lastKeptTime = nil, 0
		for i = 1, #(self.db.history or {}) do
			local h = self.db.history[i]
			if type(h) == "table" then
				local mSec = tonumber(h.matchSec) or 0
				local tStamp = tonumber(h.time) or 0
				local mapName = tostring(h.map or "")
				local isDup = (lastKeptMap == mapName and tStamp > 0 and lastKeptTime > 0 and math.abs(tStamp - lastKeptTime) < 60)
				if mSec >= 120 and not isDup then
					table.insert(cleanHist, h)
					lastKeptMap = mapName
					lastKeptTime = tStamp
				end
			end
		end
		self.db.history = cleanHist

		local cleanSamples = {}
		for i = 1, #(self.db.queueSamples or {}) do
			local s = tonumber(self.db.queueSamples[i])
			if s and s >= 5 and s <= 7200 then
				table.insert(cleanSamples, s)
			end
		end
		self.db.queueSamples = cleanSamples
	end
	if (self.db.settingsSchemaVer or 0) < 1 then
		self.db.settingsSchemaVer = 1
		if self.db.useRealStats == false then
			self.db.autoWR = false
			self.db.autoQueue = false
			self.db.autoMatch = false
		else
			self.db.autoWR = (self.db.autoWR ~= false)
			self.db.autoQueue = (self.db.autoQueue ~= false)
			self.db.autoMatch = (self.db.autoMatch ~= false)
		end
	end
	self.db.useRealStats = (self.db.autoWR ~= false) and (self.db.autoQueue ~= false) and (self.db.autoMatch ~= false)
	dbInitialized = true
	self:ValidateDB(self.db)
	return self.db
end

function NS:SyncRealStatsFlag()
	local db = self:EnsureDB()
	db.useRealStats = (db.autoWR ~= false) and (db.autoQueue ~= false) and (db.autoMatch ~= false)
	return db.useRealStats
end

local function IsAVName(mapName)
	if type(mapName) ~= "string" then return false end
	local low = string.lower(mapName)
	return string.find(low, "alterac", 1, true) ~= nil
		or string.find(low, "альтерак", 1, true) ~= nil
		or string.find(mapName, "알터랙", 1, true) ~= nil
		or string.find(mapName, "奥特兰克", 1, true) ~= nil
		or string.find(mapName, "奧特蘭克", 1, true) ~= nil
end

function NS:AddQueueSample(sec, mapName)
	sec = tonumber(sec)
	if not sec or sec < 5 or sec > 7200 then return end
	if IsAVName(mapName) then return end
	local db = self:EnsureDB()
	table.insert(db.queueSamples, math.floor(sec + 0.5))
	while #db.queueSamples > self.MAX_QUEUE_SAMPLES do
		table.remove(db.queueSamples, 1)
	end
	self:Debug(string.format("Muestra de cola guardada: %s (%s)", self.FormatMMSS(sec), tostring(mapName or "?")))
	if self.RefreshUI then self:RefreshUI() end
end

function NS:AddActivePlayTime(sec)
	sec = tonumber(sec) or 0
	if sec <= 0 then return end
	local db = self:EnsureDB()
	local dayKey = (date and date("%Y-%m-%d")) or "today"
	local isNewDay = (db.dailyPlaySec[dayKey] == nil)
	db.dailyPlaySec[dayKey] = (db.dailyPlaySec[dayKey] or 0) + sec
	self.session.playSec = (self.session.playSec or 0) + sec

	if isNewDay or dayKeyPruned ~= dayKey then
		dayKeyPruned = dayKey
		local keys = {}
		for k in pairs(db.dailyPlaySec) do table.insert(keys, k) end
		if #keys > 30 then
			table.sort(keys)
			for i = 1, (#keys - 30) do
				db.dailyPlaySec[keys[i]] = nil
			end
		end
	end
end

local function IsBGRewardPts(pts)
	return pts == NS.PTS_NORMAL_WIN or pts == NS.PTS_NORMAL_LOSS
		or pts == NS.PTS_BONUS_WIN or pts == NS.PTS_BONUS_LOSS
end

local function IsBGBonusExtraPts(pts)
	return pts == NS.PTS_BONUS_WIN_EXTRA or pts == NS.PTS_BONUS_LOSS_EXTRA
end

local function MatchesOutcomePts(pts, isWin)
	if isWin then
		return pts == NS.PTS_BONUS_WIN or pts == NS.PTS_NORMAL_WIN
	end
	return pts == NS.PTS_BONUS_LOSS or pts == NS.PTS_NORMAL_LOSS
end

function NS.NormalizeMapKey(mapName)
	if type(mapName) ~= "string" then return "" end
	local s = NS.FoldLatin and NS.FoldLatin(mapName) or mapName
	s = string.lower(s)
	s = string.gsub(s, "^%s+", "")
	s = string.gsub(s, "%s+$", "")
	s = string.gsub(s, "%s+", " ")
	return s
end

function NS:RecordObservedMapBonus(mapName, isBonus)
	local key = NS.NormalizeMapKey(mapName)
	if key == "" then return end
	local db = self:EnsureDB()
	db.observedMapBonus = db.observedMapBonus or {}
	db.observedMapBonus[key] = {
		bonus = isBonus and true or false,
		at = (time and time()) or 0,
		weekKey = db.weekKey or 0,
		name = mapName,
	}
end

function NS:IsMapBonusBG(mapName)
	local key = NS.NormalizeMapKey(mapName)
	if key == "" then return nil end
	local db = self:EnsureDB()
	local nowSec = (time and time()) or 0
	if type(db.holidayBonusMap) == "string" and db.holidayBonusMap ~= "" and (nowSec - (db.holidayBonusAt or 0)) <= 86400 then
		if NS.NormalizeMapKey(db.holidayBonusMap) == key then
			return true
		end
	end
	local rec = db.observedMapBonus and db.observedMapBonus[key]
	if type(rec) == "table" and (rec.weekKey or 0) == (db.weekKey or 0) and (nowSec - (rec.at or 0)) <= 345600 then
		return rec.bonus and true or false
	end
	return nil
end

function NS:GetActiveBonusBGName()
	local db = self:EnsureDB()
	local nowSec = (time and time()) or 0
	if type(db.holidayBonusMap) == "string" and db.holidayBonusMap ~= "" and (nowSec - (db.holidayBonusAt or 0)) <= 86400 then
		return db.holidayBonusMap
	end
	local bestName, bestAt = nil, 0
	for _, rec in pairs(db.observedMapBonus or {}) do
		if type(rec) == "table" and rec.bonus == true and (rec.weekKey or 0) == (db.weekKey or 0) and (nowSec - (rec.at or 0)) <= 345600 then
			if (rec.at or 0) >= bestAt and type(rec.name) == "string" and rec.name ~= "" then
				bestAt = rec.at or 0
				bestName = rec.name
			end
		end
	end
	return bestName
end

function NS:AutoDetectBonusFromPoints(pts)
	local db = self:EnsureDB()
	local now = (GetTime and GetTime()) or 0
	if pts == self.PTS_BONUS_WIN or pts == self.PTS_BONUS_LOSS then
		self.lastBonusDetectedAt = now
		if db.autoMode and not db.bonusMode then
			db.bonusMode = true
			self:Debug("Modo Bono Semanal (150/35) detectado automáticamente: +" .. pts)
		end
	elseif pts == self.PTS_NORMAL_WIN or pts == self.PTS_NORMAL_LOSS then
		if db.autoMode and db.bonusMode and (now - (self.lastBonusDetectedAt or 0)) > 8 then
			db.bonusMode = false
			self:Debug("Modo Normal (100/25) detectado automáticamente: +" .. pts)
		end
	end
end

function NS:ReconcileRecentMatchPoints(pts, sourceTag)
	if not IsBGRewardPts(pts) then return false, 0 end
	local db = self:EnsureDB()
	local hist = db.history
	local lastEntry = hist and hist[#hist]
	local nowSec = (time and time()) or 0
	if type(lastEntry) == "table" and not lastEntry.verifiedPts
		and math.abs(nowSec - (tonumber(lastEntry.time) or 0)) <= 25
		and MatchesOutcomePts(pts, lastEntry.win) then
		local oldPts = tonumber(lastEntry.pts) or 0
		local isBonus = (pts == self.PTS_BONUS_WIN or pts == self.PTS_BONUS_LOSS)
		lastEntry.pts = pts
		lastEntry.bonus = isBonus
		lastEntry.verifiedPts = true
		self:RecordObservedMapBonus(lastEntry.map, isBonus)
		if oldPts ~= pts and lastEntry.sessionCredited ~= false then
			self.session.pts = math.max(0, (self.session.pts or 0) + (pts - oldPts))
		end
		self:Debug(string.format("Historial reconciliado (%s): %s +%d -> +%dp (%s)",
			tostring(sourceTag or "?"), tostring(lastEntry.map or "?"), oldPts, pts, isBonus and "Bono" or "Norm"))
		return true, oldPts
	end
	return false, 0
end

function NS:TryUpgradeRecentMatchBonus(extraPts, sourceTag)
	if not IsBGBonusExtraPts(extraPts) then return false, 0 end
	local db = self:EnsureDB()
	local hist = db.history
	local lastEntry = hist and hist[#hist]
	local nowSec = (time and time()) or 0
	if type(lastEntry) == "table" and not lastEntry.bonus
		and math.abs(nowSec - (tonumber(lastEntry.time) or 0)) <= 25 then
		local newPts = nil
		if extraPts == self.PTS_BONUS_WIN_EXTRA and lastEntry.win and (tonumber(lastEntry.pts) or 0) == self.PTS_NORMAL_WIN then
			newPts = self.PTS_BONUS_WIN
		elseif extraPts == self.PTS_BONUS_LOSS_EXTRA and (not lastEntry.win) and (tonumber(lastEntry.pts) or 0) == self.PTS_NORMAL_LOSS then
			newPts = self.PTS_BONUS_LOSS
		end
		if newPts then
			lastEntry.pts = newPts
			lastEntry.bonus = true
			lastEntry.verifiedPts = true
			self:RecordObservedMapBonus(lastEntry.map, true)
			self:AutoDetectBonusFromPoints(newPts)
			self:Debug(string.format("Bono dividido detectado (%s +%d): %s -> +%dp (Bono)",
				tostring(sourceTag or "?"), extraPts, tostring(lastEntry.map or "?"), newPts))
			return true, newPts
		end
	end
	return false, 0
end

function NS:OnServerPointsGain(delta, sourceTag)
	delta = tonumber(delta) or 0
	if delta <= 0 then return false end
	local now = (GetTime and GetTime()) or 0
	if IsBGRewardPts(delta) then
		local alreadyChat = ((now - (self.lastChatPointsAt or 0)) <= 10 and self.lastChatMatchPts == delta)
		self:AutoDetectBonusFromPoints(delta)
		local reconciled = self:ReconcileRecentMatchPoints(delta, sourceTag)
		if reconciled then
			self.lastAutoMatchPtsAt = 0
			self.lastAutoMatchPts = 0
			self.lastServerPtsGain = delta
			self.lastServerPtsGainAt = now
			self.lastServerPtsGainUsed = true
			self.lastServerPtsRemaining = alreadyChat and 0 or delta
			return true
		end
		self.lastServerPtsGain = delta
		self.lastServerPtsGainAt = now
		self.lastServerPtsGainUsed = false
		self.lastServerPtsRemaining = alreadyChat and 0 or delta
		return false
	elseif IsBGBonusExtraPts(delta) then
		local upgraded, newPts = self:TryUpgradeRecentMatchBonus(delta, sourceTag)
		if upgraded then
			local alreadyExtraChat = ((now - (self.lastChatBonusExtraAt or 0)) <= 5 and self.lastChatBonusExtra == delta)
			if not alreadyExtraChat then
				self.session.pts = math.max(0, (self.session.pts or 0) + delta)
			end
			local prevRem = ((now - (self.lastServerPtsGainAt or 0)) <= 10) and (self.lastServerPtsRemaining or 0) or 0
			self.lastServerPtsGain = newPts
			self.lastServerPtsGainAt = now
			self.lastServerPtsGainUsed = true
			self.lastServerPtsRemaining = alreadyExtraChat and 0 or (prevRem + delta)
			return true
		elseif not self.lastChatMatchPtsUsed and (now - (self.lastChatMatchPtsAt or 0)) <= 8
			and ((self.lastChatMatchPts == self.PTS_NORMAL_WIN and delta == self.PTS_BONUS_WIN_EXTRA)
				or (self.lastChatMatchPts == self.PTS_NORMAL_LOSS and delta == self.PTS_BONUS_LOSS_EXTRA)) then
			local combined = self.lastChatMatchPts + delta
			self.lastChatMatchPts = combined
			self.lastChatMatchPtsAt = now
			self.session.pts = math.max(0, (self.session.pts or 0) + delta)
			self.lastServerPtsGain = combined
			self.lastServerPtsGainAt = now
			self.lastServerPtsGainUsed = true
			self.lastServerPtsRemaining = delta
			self:AutoDetectBonusFromPoints(combined)
			return true
		elseif not self.lastServerPtsGainUsed and (now - (self.lastServerPtsGainAt or 0)) <= 8
			and ((self.lastServerPtsGain == self.PTS_NORMAL_WIN and delta == self.PTS_BONUS_WIN_EXTRA)
				or (self.lastServerPtsGain == self.PTS_NORMAL_LOSS and delta == self.PTS_BONUS_LOSS_EXTRA)) then
			local combined = self.lastServerPtsGain + delta
			self.lastServerPtsGain = combined
			self.lastServerPtsGainAt = now
			self.lastServerPtsRemaining = (self.lastServerPtsRemaining or 0) + delta
			self:AutoDetectBonusFromPoints(combined)
			return false
		end
	end
	return false
end

function NS:RecordConfirmedServerTotal(newTotal, sourceTag)
	newTotal = tonumber(newTotal)
	if not newTotal or newTotal <= 0 then return false end
	if self.lastConfirmedServerTotal == nil then
		self.lastConfirmedServerTotal = newTotal
		return false
	end
	if newTotal > self.lastConfirmedServerTotal then
		local delta = newTotal - self.lastConfirmedServerTotal
		self.lastConfirmedServerTotal = newTotal
		local gainRes = self:OnServerPointsGain(delta, sourceTag)
		if self.CheckMilestones then self:CheckMilestones() end
		return gainRes
	elseif newTotal < self.lastConfirmedServerTotal then
		self.lastConfirmedServerTotal = newTotal
	end
	return false
end

-- Metadatos de misiones semanales/PvP (retrocompatible, separando unicas vs repetibles)
function NS:SetKnownQuestMeta(qid, title, pts, verified, isOneTime)
	qid = tonumber(qid)
	if not qid or qid <= 0 then return end
	local db = self:EnsureDB()
	db.knownWeeklyQuests = db.knownWeeklyQuests or {}

	local oldTitle, oldPts, oldVer, oldOneTime = NS.GetKnownQuestMeta(db.knownWeeklyQuests[qid])
	local finalTitle = (type(title) == "string" and title ~= "" and title)
		or (oldTitle ~= "" and oldTitle)
		or ("#" .. tostring(qid))

	local finalPts, finalVer
	local numPts = tonumber(pts)
	if verified and numPts and numPts > 0 then
		finalPts, finalVer = numPts, true
	elseif oldVer and oldPts > 0 then
		finalPts, finalVer = oldPts, true
	elseif numPts and numPts > 0 then
		finalPts, finalVer = numPts, false
	else
		finalPts, finalVer = oldPts or self.QUEST_PTS, false
	end

	local finalOneTime = (isOneTime == true) or oldOneTime or NS.IsOneTimeSeasonalQuestTitle(finalTitle)
	db.knownWeeklyQuests[qid] = { title = finalTitle, pts = finalPts, verified = finalVer, oneTime = finalOneTime }
end

-- Registra entrega de una mision PvP y aprende su titulo + puntos reales en knownWeeklyQuests
function NS:RecordWeeklyQuestTurnIn(questID, title, pts, verified, silent)
	self:CheckWeeklyRollover()
	local db = self:EnsureDB()
	local now = (GetTime and GetTime()) or 0

	if questID and questID > 0 then
		local existingTitle, existingPts, _, existingOneTime = NS.GetKnownQuestMeta(db.knownWeeklyQuests and db.knownWeeklyQuests[questID])
		local defTitle = (self.L and self.L.WEEKLY_DEFAULT_TITLE) or "PvP Weekly"
		local qTitle = (type(title) == "string" and title ~= "" and title)
			or (existingTitle ~= "" and existingTitle)
			or (defTitle .. " #" .. tostring(questID))
		local qPts = (tonumber(pts) and tonumber(pts) > 0) and tonumber(pts) or existingPts
		local isOneTime = existingOneTime or NS.IsOneTimeSeasonalQuestTitle(qTitle)
		self:SetKnownQuestMeta(questID, qTitle, qPts, verified, isOneTime)

		local kTitle, kPts, _, kOneTime = NS.GetKnownQuestMeta(db.knownWeeklyQuests[questID], qTitle)
		if db.oneTimeCompletedQuests then
			db.oneTimeCompletedQuests[questID] = nil
		end
		if not db.weeklyCompleted[questID] then
			db.weeklyCompleted[questID] = { title = kTitle, pts = kPts, at = (time and time()) or 0, oneTime = kOneTime }
			self:Debug(string.format("Semanal completada y aprendida: [%s] %s (+%dp%s)", tostring(questID), kTitle, kPts, kOneTime and ", catch-up/unica" or ""))
		elseif verified and tonumber(pts) and tonumber(pts) > 0 then
			db.weeklyCompleted[questID].pts = tonumber(pts)
			if kTitle ~= "" then db.weeklyCompleted[questID].title = kTitle end
			if kOneTime then db.weeklyCompleted[questID].oneTime = true end
		end
		self.lastWeeklyTurnInId = questID
	else
		local addPts = (tonumber(pts) and tonumber(pts) > 0) and tonumber(pts) or self.QUEST_PTS
		db.weeklyChatCompleted = (db.weeklyChatCompleted or 0) + 1
		db.weeklyChatCompletedPts = (db.weeklyChatCompletedPts or 0) + addPts
	end
	self.lastWeeklyTurnInAt = now
	self:MarkWeeklyDirty()
	if not silent and self.RefreshUI then self:RefreshUI() end
end

-- Detecta recompensas de mision PvP por chat (250p, 500p, 750p, 1000p, 1500p, etc.) sin duplicar
function NS:RecordWeeklyChatReward(pts, silent)
	pts = tonumber(pts)
	if not pts or pts <= 0 then return end
	self:CheckWeeklyRollover()
	local db = self:EnsureDB()
	local now = (GetTime and GetTime()) or 0

	if self.lastTurnedInQuest and (now - (self.lastTurnedInQuest.at or 0)) <= 5 and (self.lastTurnedInQuest.id or 0) > 0 then
		local qid = self.lastTurnedInQuest.id
		local knownTitle = NS.GetKnownQuestMeta(db.knownWeeklyQuests and db.knownWeeklyQuests[qid])
		local defTitle = (self.L and self.L.WEEKLY_DEFAULT_TITLE) or "PvP Weekly"
		local title = (knownTitle ~= "" and knownTitle) or self.lastTurnedInQuest.title or (defTitle .. " #" .. tostring(qid))
		self:RecordWeeklyQuestTurnIn(qid, title, pts, true, silent)
		self.lastTurnedInQuest = nil
		return
	end

	if (now - (self.lastWeeklyTurnInAt or 0)) <= 5 then
		local lid = self.lastWeeklyTurnInId
		if lid and lid > 0 then
			self:SetKnownQuestMeta(lid, nil, pts, true)
			if db.weeklyCompleted and db.weeklyCompleted[lid] then
				db.weeklyCompleted[lid].pts = pts
			end
			self:MarkWeeklyDirty()
			if not silent and self.RefreshUI then self:RefreshUI() end
		end
		return
	end

	if pts == self.PTS_NORMAL_WIN or pts == self.PTS_NORMAL_LOSS
		or pts == self.PTS_BONUS_WIN or pts == self.PTS_BONUS_LOSS then
		return
	end
	if (now - (self.lastAutoMatchPtsAt or 0)) <= 8 then
		return
	end
	if pts < 200 then
		return
	end

	db.weeklyChatCompleted = (db.weeklyChatCompleted or 0) + 1
	db.weeklyChatCompletedPts = (db.weeklyChatCompletedPts or 0) + pts
	self.lastWeeklyTurnInAt = now
	self:MarkWeeklyDirty()
	self:Debug(string.format("Recompensa +%dp detectada por chat -> semanal completada (%d)", pts, db.weeklyChatCompleted))
	if not silent and self.RefreshUI then self:RefreshUI() end
end

-- Resumen automatico del estado semanal (en cache, invalidado via MarkWeeklyDirty)
function NS:GetWeeklySummary()
	self:CheckWeeklyRollover()
	local db = self:EnsureDB()
	local weekKey, secUntilReset = self:GetWeeklyResetInfo()

	if not weeklyDirty and cachedWeekly and cachedWeeklyKey == weekKey then
		cachedWeekly.secUntilReset = secUntilReset
		return cachedWeekly
	end

	local completedList = {}
	local completedSet = {}
	local completedByID = 0
	local completedPtsByID = 0
	for qid, info in pairs(db.weeklyCompleted or {}) do
		completedByID = completedByID + 1
		completedSet[qid] = true
		local knownTitle, knownPts = NS.GetKnownQuestMeta(db.knownWeeklyQuests and db.knownWeeklyQuests[qid])
		local cTitle = (type(info) == "table" and type(info.title) == "string" and info.title ~= "" and info.title)
			or (knownTitle ~= "" and knownTitle)
			or ("#" .. tostring(qid))
		local cPts = (type(info) == "table" and type(info.pts) == "number" and info.pts > 0 and info.pts)
			or knownPts
			or self.QUEST_PTS
		completedPtsByID = completedPtsByID + cPts
		table.insert(completedList, { id = qid, title = cTitle, pts = cPts })
	end
	local completed = math.max(completedByID, db.weeklyChatCompleted or 0)
	local completedPts = math.max(completedPtsByID, db.weeklyChatCompletedPts or 0)

	local activeList = db.activeWeeklyList or {}
	local activeSet = {}
	local ready, inProgress = 0, 0
	local readyPts, inProgressPts = 0, 0
	for i = 1, #activeList do
		local q = activeList[i]
		if q.id then activeSet[q.id] = true end
		local _, knownPts = NS.GetKnownQuestMeta(q.id and db.knownWeeklyQuests and db.knownWeeklyQuests[q.id])
		local qPts = (type(q.pts) == "number" and q.pts > 0 and q.pts) or knownPts or self.QUEST_PTS
		if q.ready then
			ready = ready + 1
			readyPts = readyPts + qPts
		else
			inProgress = inProgress + 1
			inProgressPts = inProgressPts + qPts
		end
	end

	local unpickedTitles = {}
	local unpickedList = {}
	local knownCount = 0
	local knownUnpickedPts = 0
	for qid, entry in pairs(db.knownWeeklyQuests or {}) do
		local kTitle, kPts, kVer, kOneTime = NS.GetKnownQuestMeta(entry, "#" .. tostring(qid))
		local isOneTime = kOneTime or (db.oneTimeCompletedQuests and db.oneTimeCompletedQuests[qid]) or NS.IsOneTimeSeasonalQuestTitle(kTitle)
		if not isOneTime then
			knownCount = knownCount + 1
			if not completedSet[qid] and not activeSet[qid] then
				table.insert(unpickedTitles, kTitle)
				table.insert(unpickedList, { id = qid, title = kTitle, pts = kPts, verified = kVer })
				knownUnpickedPts = knownUnpickedPts + kPts
			end
		end
	end

	local oneTimeList = {}
	local oneTimeCount = 0
	for qid, info in pairs(db.oneTimeCompletedQuests or {}) do
		if not completedSet[qid] and not activeSet[qid] then
			oneTimeCount = oneTimeCount + 1
			local oTitle = (type(info) == "table" and type(info.title) == "string" and info.title ~= "" and info.title) or ("#" .. tostring(qid))
			local oPts = (type(info) == "table" and type(info.pts) == "number" and info.pts > 0 and info.pts) or self.QUEST_PTS
			table.insert(oneTimeList, { id = qid, title = oTitle, pts = oPts })
		end
	end

	local target = math.max(tonumber(db.expectedWeeklies) or 1, knownCount, completed + ready + inProgress)
	local unpicked = math.max(0, target - (completed + ready + inProgress))
	local totalPending = self.Clamp(ready + inProgress + unpicked, 0, 10)
	local extraUnpicked = math.max(0, unpicked - #unpickedList)
	local unpickedPts = knownUnpickedPts + (extraUnpicked * self.QUEST_PTS)
	local totalPendingPts = readyPts + inProgressPts + unpickedPts

	cachedWeekly = {
		completed = completed,
		completedPts = completedPts,
		ready = ready,
		readyPts = readyPts,
		inProgress = inProgress,
		inProgressPts = inProgressPts,
		unpicked = unpicked,
		unpickedPts = unpickedPts,
		totalPending = totalPending,
		totalPendingPts = totalPendingPts,
		target = target,
		activeList = activeList,
		completedList = completedList,
		unpickedTitles = unpickedTitles,
		unpickedList = unpickedList,
		oneTimeCount = oneTimeCount,
		oneTimeList = oneTimeList,
		secUntilReset = secUntilReset,
	}
	cachedWeeklyKey = weekKey
	weeklyDirty = false
	return cachedWeekly
end

function NS:GetExpectedRankMax(rankNum, dbOverride)
	local db = dbOverride or self:EnsureDB()
	local r = math.max(0, math.floor(tonumber(rankNum) or 0))
	if r >= 14 then
		return 0, true
	end
	if db.rankMaxByRank and type(db.rankMaxByRank[r]) == "number" and db.rankMaxByRank[r] > 0 then
		return db.rankMaxByRank[r], true
	end
	local row = self.RANK_TABLE and self.RANK_TABLE[r + 1]
	if row then
		return row.req, false
	end
	return 750 + (r * 150), false
end

function NS:GetRankCumStart(rankNum)
	local r = math.max(0, math.min(14, math.floor(tonumber(rankNum) or 0)))
	local cum = 0
	for i = 0, r - 1 do
		cum = cum + self:GetExpectedRankMax(i)
	end
	return cum
end

function NS:GetRankByRequiredPoints(reqPts)
	reqPts = tonumber(reqPts)
	if not reqPts or reqPts <= 0 then return nil, nil end
	for r = 0, 13 do
		if self:GetExpectedRankMax(r) == reqPts then
			return r, self:GetRankCumStart(r)
		end
	end
	return nil, nil
end

function NS:GetMajorFactionRankInfo()
	local fid = self.RANK_FACTION_ID or 2800
	if not _G.C_MajorFactions then return nil end
	local info = nil
	if type(_G.C_MajorFactions.GetMajorFactionProgressionInfo) == "function" then
		local ok, res = pcall(_G.C_MajorFactions.GetMajorFactionProgressionInfo, fid)
		if ok and self.IsPlain(res) and type(res) == "table" then
			info = res
		end
	end
	if (not info or not self.IsPlain(info.renownLevel) or tonumber(info.renownLevel) == nil)
		and type(_G.C_MajorFactions.GetMajorFactionData) == "function" then
		local ok, res = pcall(_G.C_MajorFactions.GetMajorFactionData, fid)
		if ok and self.IsPlain(res) and type(res) == "table" then
			info = res
		end
	end
	if not info then return nil end
	local rawLevel = self.IsPlain(info.renownLevel) and info.renownLevel or nil
	local level = tonumber(rawLevel)
	if not level then return nil end
	local earned = tonumber(self.IsPlain(info.renownReputationEarned) and info.renownReputationEarned or nil) or 0
	local need = tonumber(self.IsPlain(info.renownLevelThreshold) and info.renownLevelThreshold or nil) or 0
	return level, earned, need
end

function NS:GetLocalizedRankTitle(level)
	level = tonumber(level) or 0
	if level <= 0 then
		return (type(_G.PVP_RANK_0_NAME) == "string" and _G.PVP_RANK_0_NAME ~= "" and _G.PVP_RANK_0_NAME) or nil
	end
	local base = _G.Enum and _G.Enum.PvPRanks and tonumber(_G.Enum.PvPRanks.Rank_1)
	if base and type(_G.GetText) == "function" then
		local okS, sex = pcall(UnitSex, "player")
		local okF, faction = pcall(UnitFactionGroup, "player")
		local isAlliance = (okF and self.IsPlain(faction) and faction == "Alliance")
		local key = "PVP_RANK_" .. tostring(base + level - 1) .. "_" .. (isAlliance and 1 or 0)
		local ok, text = pcall(_G.GetText, key, (okS and self.IsPlain(sex) and sex) or 2)
		if ok and self.IsPlain(text) and type(text) == "string" and text ~= "" and text ~= key then
			return text
		end
	end
	if type(_G.GetPVPRankInfo) == "function" then
		local okI, rName = pcall(_G.GetPVPRankInfo, level + 4, "player")
		if okI and self.IsPlain(rName) and type(rName) == "string" and rName ~= "" then
			return rName
		end
	end
	return nil
end

function NS:DecodePvPRankID(rankID)
	rankID = tonumber(rankID)
	if not rankID or rankID <= 0 then return nil end
	local base = _G.Enum and _G.Enum.PvPRanks and tonumber(_G.Enum.PvPRanks.Rank_1)
	if base and rankID >= base and rankID <= (base + 13) then
		return (rankID - base) + 1
	end
	if rankID >= 5 and rankID <= 18 then
		return rankID - 4
	end
	return nil
end

function NS:GetOfficialRankNumber()
	local mfLevel = self:GetMajorFactionRankInfo()
	if mfLevel ~= nil then
		return mfLevel
	end
	if type(_G.UnitPVPRank) ~= "function" then return nil end
	local okR, rankID = pcall(_G.UnitPVPRank, "player")
	if not okR or not self.IsPlain(rankID) or type(rankID) ~= "number" or rankID <= 0 then
		return nil
	end
	local rNum = self:DecodePvPRankID(rankID)
	if type(_G.GetPVPRankInfo) == "function" then
		local okI, _, apiNum = pcall(_G.GetPVPRankInfo, rankID, "player")
		if okI and self.IsPlain(apiNum) and type(apiNum) == "number" and apiNum >= 1 and apiNum <= 14 then
			rNum = apiNum
		end
	end
	if rNum and rNum >= 1 and rNum <= 14 then
		return rNum
	end
	return nil
end

function NS:GetRankFromTotalPoints(totalPts)
	local pts = math.max(0, math.floor(tonumber(totalPts) or 0))
	local cumStart = 0
	for r = 0, 13 do
		local req = self:GetExpectedRankMax(r)
		local cumEnd = cumStart + req
		if pts < cumEnd then
			local row = self.RANK_TABLE and self.RANK_TABLE[r + 1]
			return r, (pts - cumStart), req, cumStart, cumEnd, (row and row.week or 1)
		end
		cumStart = cumEnd
	end
	return 14, 0, 0, cumStart, cumStart, 10
end

function NS:SyncRankFromTotalPoints(force)
	local db = self:EnsureDB()
	local tot = math.max(0, tonumber(db.totalPoints) or 0)
	if tot <= 0 and not force then
		return false
	end
	local nowSec = (time and time()) or 0
	if not force and (nowSec - (db.lastRankScanAt or 0)) <= 2 then
		return false
	end

	local officialRank = not force and self:GetOfficialRankNumber() or nil
	local changed = false
	local oldRank = db.rankNumber or 0

	if officialRank and officialRank > 0 then
		local floorPts = self:GetRankCumStart(officialRank)
		if tot < floorPts then
			local expMax, verified = self:GetExpectedRankMax(officialRank)
			local cur = math.max(0, tonumber(db.rankCurrent) or 0)
			if officialRank >= 14 then
				expMax = 0
				cur = 0
			elseif expMax > 0 then
				if (db.rankNumber or 0) ~= officialRank or cur >= expMax then
					if type(_G.GetPVPRankProgress) == "function" then
						local okP, pct = pcall(_G.GetPVPRankProgress)
						if okP and self.IsPlain(pct) and type(pct) == "number" and pct >= 0 and pct <= 1 then
							cur = math.floor(pct * expMax + 0.5)
						else
							cur = cur % expMax
						end
					else
						cur = cur % expMax
					end
				end
			end
			if db.rankNumber ~= officialRank or db.rankCurrent ~= cur or db.rankMax ~= expMax or db.rankMaxRank ~= officialRank or db.totalPoints ~= (floorPts + cur) then
				db.rankNumber = officialRank
				db.rankCurrent = cur
				db.rankMax = expMax
				db.rankMaxRank = officialRank
				db.rankMaxVerified = verified
				db.totalPoints = floorPts + cur
				changed = true
			end
			if officialRank > (db.highestRankNumber or 0) then
				db.highestRankNumber = officialRank
				changed = true
			end
			return changed
		end
	end

	local rNum, rCur, rMax = self:GetRankFromTotalPoints(tot)

	if db.rankNumber ~= rNum then
		db.rankNumber = rNum
		changed = true
	end
	if rNum >= 14 then
		if (db.rankCurrent or 0) ~= 0 or (db.rankMax or 0) ~= 0 or db.rankMaxRank ~= 14 then
			db.rankCurrent = 0
			db.rankMax = 0
			db.rankMaxRank = 14
			changed = true
		end
	else
		if db.rankCurrent ~= rCur or db.rankMax ~= rMax or db.rankMaxRank ~= rNum then
			db.rankCurrent = rCur
			db.rankMax = rMax
			db.rankMaxRank = rNum
			changed = true
		end
	end

	if rNum > (db.highestRankNumber or 0) then
		db.highestRankNumber = rNum
		changed = true
	end

	if rNum ~= oldRank then
		if self.ResetAutoScanFlag then self:ResetAutoScanFlag() end
		if self.ScheduleScan then self:ScheduleScan(0.35, true) end
	end
	return changed
end

function NS:AdvanceRankPoints(delta)
	delta = tonumber(delta) or 0
	if delta == 0 then return end
	local db = self:EnsureDB()
	if (db.totalPoints or 0) > 0 then
		if self:SyncRankFromTotalPoints(false) then
			return
		end
	end
	db.rankCurrent = math.max(0, (db.rankCurrent or 0) + delta)

	local curRank = math.max(0, tonumber(db.rankNumber) or 0)
	if curRank < 14 then
		local guard = 0
		while (db.rankMax or 0) > 0 and db.rankCurrent >= db.rankMax and curRank < 14 and guard < 14 do
			guard = guard + 1
			db.rankCurrent = db.rankCurrent - db.rankMax
			curRank = curRank + 1
			db.rankNumber = curRank
			if curRank > (db.highestRankNumber or 0) then
				db.highestRankNumber = curRank
			end
			local nextMax, verified = self:GetExpectedRankMax(curRank)
			if nextMax > 0 then
				db.rankMax = nextMax
				db.rankMaxRank = curRank
				db.rankMaxVerified = verified
			end
			if self.ResetAutoScanFlag then self:ResetAutoScanFlag() end
			if self.ScheduleScan then self:ScheduleScan(0.35, true) end
		end
		if guard > 0 and self.CheckMilestones then
			self:CheckMilestones()
		end
	end
end

function NS:PlayAlertSound(kind, forcePlay)
	local db = self:EnsureDB()
	if (not forcePlay and db.soundAlerts == false) or type(_G.PlaySound) ~= "function" then return end
	local sk = _G.SOUNDKIT
	local sid
	if kind == "rank" then
		sid = (sk and (sk.UI_PVP_HONOR_PRESTIGE_OPEN_WINDOW or sk.ACHIEVEMENT_MENU_OPEN)) or 8959
	elseif kind == "cap" then
		sid = (sk and (sk.ACHIEVEMENT_MENU_OPEN or sk.IG_QUEST_LIST_COMPLETE)) or 12891
	else
		sid = (sk and (sk.READY_CHECK or sk.PVP_THROUGH_QUEUE)) or 8960
	end
	if sid then
		pcall(_G.PlaySound, sid, "Master")
	end
end

function NS:PreviewMilestoneAlert()
	local db = self:EnsureDB()
	local curRank = math.max(0, tonumber(db.rankNumber) or 0)
	local previewRank = curRank > 0 and curRank or 14
	local rName = (self.GetLocalizedRankTitle and self:GetLocalizedRankTitle(previewRank))
		or (type(db.rankName) == "string" and db.rankName ~= "" and db.rankName)
		or "High Warlord"
	self:PlayAlertSound("rank", true)
	if self.TriggerRankCelebration then
		self:TriggerRankCelebration(previewRank, rName, true)
	end
end

function NS:InitMilestoneBaseline()
	local db = self:EnsureDB()
	self.baselineRank = math.max(0, tonumber(db.rankNumber) or 0)
	local tot = tonumber(db.totalPoints) or 0
	local cap = math.max(1, tonumber(db.weeklyCap) or 8400)
	self.baselineCappedWeek = (tot >= cap) and (db.weekKey or 0) or nil
	self.milestonesArmed = true
end

function NS:CheckMilestones()
	if not self.milestonesArmed then return end
	local db = self:EnsureDB()
	local L = self.L or {}
	if self.SanitizeWeeklyCap then self:SanitizeWeeklyCap(db, "milestone") end
	local curRank = math.max(0, tonumber(db.rankNumber) or 0)
	if self.baselineRank ~= nil and curRank > self.baselineRank then
		self.baselineRank = curRank
		local rName = (self.GetLocalizedRankTitle and self:GetLocalizedRankTitle(curRank))
			or (type(db.rankName) == "string" and db.rankName ~= "" and db.rankName) or ""
		if L.MILESTONE_RANK_UP_FMT then
			NS.Print("|cffffd100" .. string.format(L.MILESTONE_RANK_UP_FMT, curRank, rName) .. "|r")
		end
		self:PlayAlertSound("rank")
		if self.TriggerRankCelebration then self:TriggerRankCelebration(curRank, rName) end
	end

	local tot = tonumber(db.totalPoints) or 0
	local cap = math.max(1, tonumber(db.weeklyCap) or 8400)
	if tot >= cap and self.baselineCappedWeek ~= (db.weekKey or 0) then
		self.baselineCappedWeek = db.weekKey or 0
		if L.MILESTONE_CAP_FMT then
			NS.Print("|cff44ee66" .. string.format(L.MILESTONE_CAP_FMT, NS.FormatNumber(tot), NS.FormatNumber(cap)) .. "|r")
		end
		self:PlayAlertSound("cap")
		if self.TriggerCapCelebration then self:TriggerCapCelebration(tot, cap) end
		if self.TriggerEmbedCapCelebration then self:TriggerEmbedCapCelebration() end
	end
end

function NS:AddChatPoints(pts)
	pts = tonumber(pts)
	if not pts or pts <= 0 then return end
	local db = self:EnsureDB()
	local now = (GetTime and GetTime()) or 0

	local coveredByServer = ((now - (self.lastServerPtsGainAt or 0)) <= 10 and (self.lastServerPtsRemaining or 0) >= pts)
	if coveredByServer then
		self.lastServerPtsRemaining = self.lastServerPtsRemaining - pts
	end

	self:RecordWeeklyChatReward(pts, true)

	local delta, sessionDelta = pts, pts
	if IsBGBonusExtraPts(pts) then
		self.lastChatBonusExtra = pts
		self.lastChatBonusExtraAt = now
		self.lastChatBonusExtraUsed = true
		local upgraded, newPts = self:TryUpgradeRecentMatchBonus(pts, "chat")
		if upgraded then
			self.lastChatMatchPts = newPts
			self.lastChatMatchPtsAt = now
			self.lastChatMatchPtsUsed = true
		elseif not self.lastChatMatchPtsUsed and (now - (self.lastChatMatchPtsAt or 0)) <= 8
			and ((self.lastChatMatchPts == self.PTS_NORMAL_WIN and pts == self.PTS_BONUS_WIN_EXTRA)
				or (self.lastChatMatchPts == self.PTS_NORMAL_LOSS and pts == self.PTS_BONUS_LOSS_EXTRA)) then
			local combined = self.lastChatMatchPts + pts
			self.lastChatMatchPts = combined
			self.lastChatMatchPtsAt = now
			self:AutoDetectBonusFromPoints(combined)
		else
			self.lastChatBonusExtraUsed = false
		end
		delta = coveredByServer and 0 or pts
		sessionDelta = coveredByServer and 0 or pts
	else
		local effectivePts = pts
		if (pts == self.PTS_NORMAL_WIN or pts == self.PTS_NORMAL_LOSS)
			and not self.lastChatBonusExtraUsed and (now - (self.lastChatBonusExtraAt or 0)) <= 8 then
			if (pts == self.PTS_NORMAL_WIN and self.lastChatBonusExtra == self.PTS_BONUS_WIN_EXTRA)
				or (pts == self.PTS_NORMAL_LOSS and self.lastChatBonusExtra == self.PTS_BONUS_LOSS_EXTRA) then
				self.lastChatBonusExtraUsed = true
				effectivePts = pts + self.lastChatBonusExtra
			end
		end

		self:AutoDetectBonusFromPoints(effectivePts)

		local isBG = IsBGRewardPts(effectivePts)
		local reconciled, oldPts = false, 0
		if isBG then
			reconciled, oldPts = self:ReconcileRecentMatchPoints(effectivePts, "chat")
		end

		if reconciled then
			self.lastChatMatchPts = effectivePts
			self.lastChatMatchPtsAt = now
			self.lastChatMatchPtsUsed = true
			if coveredByServer then
				delta = 0
			elseif (now - (self.lastAutoMatchPtsAt or 0)) <= 20 and (self.lastAutoMatchPts or 0) > 0 then
				delta = effectivePts - self.lastAutoMatchPts
				self.lastAutoMatchPtsAt = 0
				self.lastAutoMatchPts = 0
			else
				delta = effectivePts - oldPts
			end
			sessionDelta = 0
		else
			if isBG then
				self.lastChatMatchPts = effectivePts
				self.lastChatMatchPtsAt = now
				self.lastChatMatchPtsUsed = false
			end
			if coveredByServer then
				delta = 0
				sessionDelta = 0
			elseif (now - (self.lastAutoMatchPtsAt or 0)) <= 20 and (self.lastAutoMatchPts or 0) > 0 then
				delta = pts - self.lastAutoMatchPts
				sessionDelta = delta
				self.lastAutoMatchPtsAt = 0
				self.lastAutoMatchPts = 0
			else
				delta = pts
				sessionDelta = pts
			end
		end
	end

	if delta ~= 0 then
		db.totalPoints = math.max(0, (db.totalPoints or 0) + delta)
		if self.lastConfirmedServerTotal ~= nil and db.totalPoints > self.lastConfirmedServerTotal then
			self.lastConfirmedServerTotal = db.totalPoints
		end
		self:AdvanceRankPoints(delta)
		if delta > 0 and self.CheckMilestones then
			self:CheckMilestones()
		end
	end
	if sessionDelta ~= 0 then
		self.session.pts = math.max(0, (self.session.pts or 0) + sessionDelta)
	end

	self.lastChatPointsAt = now
	self:Debug(string.format("Puntos por chat +%d (delta %d -> Total: %d)", pts, delta, db.totalPoints))
	if self.RefreshUI then self:RefreshUI() end
end

function NS:RecordMatch(mapName, isWin, queueSec, matchSec, customTime)
	local db = self:EnsureDB()
	local now = (GetTime and GetTime()) or 0

	local pts, isBonus, verifiedPts = nil, false, false
	local alreadyCreditedTotal, alreadyCreditedSession = false, false

	if not self.lastChatMatchPtsUsed and (now - (self.lastChatMatchPtsAt or 0)) <= 12 and MatchesOutcomePts(self.lastChatMatchPts, isWin) then
		pts = self.lastChatMatchPts
		isBonus = (pts == self.PTS_BONUS_WIN or pts == self.PTS_BONUS_LOSS)
		verifiedPts = true
		alreadyCreditedTotal = true
		alreadyCreditedSession = true
		self.lastChatMatchPtsUsed = true
	elseif not self.lastServerPtsGainUsed and (now - (self.lastServerPtsGainAt or 0)) <= 12 and MatchesOutcomePts(self.lastServerPtsGain, isWin) then
		pts = self.lastServerPtsGain
		isBonus = (pts == self.PTS_BONUS_WIN or pts == self.PTS_BONUS_LOSS)
		verifiedPts = true
		alreadyCreditedTotal = true
		alreadyCreditedSession = false
		self.lastServerPtsGainUsed = true
	else
		local mapBonus = self:IsMapBonusBG(mapName)
		if mapBonus ~= nil then
			isBonus = mapBonus
		else
			isBonus = db.bonusMode and true or false
		end
		pts = isWin and (isBonus and self.PTS_BONUS_WIN or self.PTS_NORMAL_WIN)
			or (isBonus and self.PTS_BONUS_LOSS or self.PTS_NORMAL_LOSS)
		verifiedPts = false
		alreadyCreditedTotal = ((now - (self.lastChatPointsAt or 0)) <= 8)
		alreadyCreditedSession = alreadyCreditedTotal
	end

	if verifiedPts then
		self:RecordObservedMapBonus(mapName, isBonus)
	end

	local entry = {
		time = customTime or (time and time()) or 0,
		map = mapName or self.L.UNKNOWN_MAP,
		win = isWin and true or false,
		queueSec = math.max(0, tonumber(queueSec) or 0),
		matchSec = math.max(0, tonumber(matchSec) or 0),
		pts = pts,
		bonus = isBonus,
		verifiedPts = verifiedPts,
		sessionCredited = true,
	}
	table.insert(db.history, entry)
	while #db.history > self.MAX_HISTORY do
		table.remove(db.history, 1)
	end

	if isWin then
		self.session.wins = self.session.wins + 1
		self.session.streak = (self.session.streak or 0) > 0 and (self.session.streak + 1) or 1
	else
		self.session.losses = self.session.losses + 1
		self.session.streak = (self.session.streak or 0) < 0 and (self.session.streak - 1) or -1
	end

	local earnedSessionPts = pts
	if not alreadyCreditedTotal then
		local prevTot = math.max(0, tonumber(db.totalPoints) or 0)
		local curCap = tonumber(db.weeklyCap) or 0
		local r14 = math.max(self.R14_TARGET or 24750, tonumber(db.r14Target) or 24750)
		local addPts = pts
		if curCap >= 2700 and prevTot <= curCap then
			addPts = math.min(pts, math.max(0, math.min(r14, curCap) - prevTot))
		end
		earnedSessionPts = addPts
		if addPts > 0 then
			db.totalPoints = prevTot + addPts
			self:AdvanceRankPoints(addPts)
			self.lastAutoMatchPtsAt = now
			self.lastAutoMatchPts = addPts
			if self.CheckMilestones then self:CheckMilestones() end
		end
	end
	entry.sessionCredited = (alreadyCreditedSession or earnedSessionPts > 0) and true or false
	if not alreadyCreditedSession and earnedSessionPts > 0 then
		self.session.pts = (self.session.pts or 0) + earnedSessionPts
	end

	if self.RefreshUI then self:RefreshUI() end
	return entry
end

function NS:ClearHistory()
	local db = self:EnsureDB()
	db.history = {}
	db.queueSamples = {}
	db.dailyPlaySec = {}
	db.avIgnored = 0
	self.session = { wins = 0, losses = 0, pts = 0, playSec = 0, streak = 0 }
	if self.RefreshUI then self:RefreshUI() end
end

function NS:RemoveMatchAt(idx)
	local db = self:EnsureDB()
	local history = db.history
	if type(history) ~= "table" then return nil end
	idx = tonumber(idx)
	if not idx or idx < 1 or idx > #history then return nil end
	local removed = table.remove(history, idx)
	if self.RefreshUI then self:RefreshUI() end
	return removed
end

function NS:ToggleMatchBonusAt(idx)
	local db = self:EnsureDB()
	local history = db.history
	if type(history) ~= "table" then return nil end
	idx = tonumber(idx)
	local h = idx and history[idx]
	if type(h) ~= "table" then return nil end
	h.bonus = not (h.bonus and true or false)
	h.pts = h.win and (h.bonus and self.PTS_BONUS_WIN or self.PTS_NORMAL_WIN)
		or (h.bonus and self.PTS_BONUS_LOSS or self.PTS_NORMAL_LOSS)
	h.verifiedPts = true
	self:RecordObservedMapBonus(h.map, h.bonus)
	if self.RefreshUI then self:RefreshUI() end
	return h
end

function NS:RestoreAutoMode()
	local db = self:EnsureDB()
	db.useRealStats = true
	db.autoWR = true
	db.autoQueue = true
	db.autoMatch = true
	db.autoMode = true
	db.autoQuests = true
	db.autoHours = true
	if self.DetectHolidayBonusBG then self:DetectHolidayBonusBG() end
	db.bonusMode = (self:GetActiveBonusBGName() ~= nil)
	if self.SyncCharacterPvPStats then self:SyncCharacterPvPStats(true) end
	if self.ScanWeeklyPvPQuests then self:ScanWeeklyPvPQuests(true) end
	if self.RefreshUI then self:RefreshUI() end
end

local function CalcGoal(rawRemaining, subtractQuests, questBonus, avgPts, cycleMin, hoursPerDay)
	local raw = math.max(0, rawRemaining)
	local net = subtractQuests and math.max(0, raw - questBonus) or raw
	local bgs = (net > 0 and avgPts > 0) and math.ceil(net / avgPts) or 0
	local hours = (bgs > 0 and cycleMin > 0) and ((bgs * cycleMin) / 60) or 0
	local days = (hours > 0 and hoursPerDay > 0) and (hours / hoursPerDay) or 0
	return { raw = raw, net = net, bgs = bgs, hours = hours, days = days }
end

function NS:ComputeStats()
	local db = self:EnsureDB()
	local history = db.history or {}
	local qSamples = db.queueSamples or {}
	local weekly = self:GetWeeklySummary()

	local totalMatches = #history
	local wins, losses = 0, 0
	local qSum, qCount = 0, 0
	local mSum, mCount = 0, 0
	local byMap = {}

	local nowTs = (time and time()) or WEEKLY_RESET_EPOCH
	local todayStartTs = math.max(0, nowTs - 86400)
	if type(date) == "function" then
		local okDt, dt = pcall(date, "*t", nowTs)
		if okDt and type(dt) == "table" then
			todayStartTs = nowTs - ((dt.hour or 0) * 3600 + (dt.min or 0) * 60 + (dt.sec or 0))
		end
	end
	local weekStartTs = ((tonumber(db.weekResetAt) or 0) > WEEK_SEC) and (db.weekResetAt - WEEK_SEC)
		or math.max(0, nowTs + (weekly.secUntilReset or WEEK_SEC) - WEEK_SEC)
	local todayKey = (type(date) == "function" and date("%Y-%m-%d", nowTs)) or "today"
	local todayPlaySec = (type(db.dailyPlaySec) == "table" and tonumber(db.dailyPlaySec[todayKey])) or 0
	local todayWins, todayLosses, todayPts = 0, 0, 0
	local weekWins, weekLosses, weekPts = 0, 0, 0

	for i = 1, totalMatches do
		local h = history[i]
		if type(h) == "table" then
			local mName = h.map or self.L.UNKNOWN_MAP
			local mStat = byMap[mName]
			if not mStat then
				mStat = { wins = 0, losses = 0, total = 0, bonusCnt = 0, matchSum = 0, matchCnt = 0, queueSum = 0, queueCnt = 0, ptsSum = 0 }
				byMap[mName] = mStat
			end
			local hPts = tonumber(h.pts) or 0
			mStat.total = mStat.total + 1
			mStat.ptsSum = mStat.ptsSum + hPts
			if h.bonus then
				mStat.bonusCnt = mStat.bonusCnt + 1
			end

			local hTs = tonumber(h.time) or 0
			if hTs >= todayStartTs then
				if h.win then todayWins = todayWins + 1 else todayLosses = todayLosses + 1 end
				todayPts = todayPts + hPts
			end
			if hTs >= weekStartTs then
				if h.win then weekWins = weekWins + 1 else weekLosses = weekLosses + 1 end
				weekPts = weekPts + hPts
			end

			if h.win then
				wins = wins + 1
				mStat.wins = mStat.wins + 1
			else
				losses = losses + 1
				mStat.losses = mStat.losses + 1
			end
			if type(h.queueSec) == "number" and h.queueSec > 0 then
				qSum = qSum + h.queueSec
				qCount = qCount + 1
				if h.queueSec >= 5 then
					mStat.queueSum = mStat.queueSum + h.queueSec
					mStat.queueCnt = mStat.queueCnt + 1
				end
			end
			if type(h.matchSec) == "number" and h.matchSec > 0 then
				mSum = mSum + h.matchSec
				mCount = mCount + 1
				mStat.matchSum = mStat.matchSum + h.matchSec
				mStat.matchCnt = mStat.matchCnt + 1
			end
		end
	end

	for _, ms in pairs(byMap) do
		ms.avgMatchSec = (ms.matchCnt > 0) and (ms.matchSum / ms.matchCnt) or 0
		ms.avgQueueSec = (ms.queueCnt > 0) and (ms.queueSum / ms.queueCnt) or 0
		ms.avgPts = (ms.total > 0) and (ms.ptsSum / ms.total) or 0
	end

	local qsSum, qsCount = 0, #qSamples
	for i = 1, qsCount do qsSum = qsSum + (tonumber(qSamples[i]) or 0) end

	local realWR = (totalMatches > 0) and (wins / totalMatches) or nil
	local realQueueMin = (qsCount > 0) and ((qsSum / qsCount) / 60) or ((qCount > 0) and ((qSum / qCount) / 60) or nil)
	local realMatchMin = (mCount > 0) and ((mSum / mCount) / 60) or nil

	local totalPlaySec, activeDays = 0, 0
	local meaningfulSec, meaningfulDays = 0, 0
	for _, sec in pairs(db.dailyPlaySec or {}) do
		if type(sec) == "number" and sec > 0 then
			totalPlaySec = totalPlaySec + sec
			activeDays = activeDays + 1
			if sec >= 900 then
				meaningfulSec = meaningfulSec + sec
				meaningfulDays = meaningfulDays + 1
			end
		end
	end
	local paceSec = (meaningfulDays > 0) and meaningfulSec or totalPlaySec
	local paceDays = (meaningfulDays > 0) and meaningfulDays or activeDays
	local realHoursPerDay = (paceDays > 0 and paceSec >= 1800) and self.Clamp((paceSec / paceDays) / 3600, 0.5, 24) or nil
	local usingAutoHours = (db.autoHours ~= false and realHoursPerDay ~= nil)
	local hoursPerDay = usingAutoHours and realHoursPerDay or self.Clamp(tonumber(db.hoursPerDay) or 8, 0.5, 24)

	local autoWR = (db.autoWR ~= false)
	local autoQueue = (db.autoQueue ~= false)
	local autoMatch = (db.autoMatch ~= false)

	local wrFrac = self.Clamp((tonumber(db.manualWinrate) or 50) / 100, 0, 1)
	local queueMin = self.Clamp(tonumber(db.manualQueueMin) or 9, 0, 60)
	local matchMin = self.Clamp(tonumber(db.manualMatchMin) or 14, 1, 60)

	local hasRealWR, hasRealQueue, hasRealMatch = false, false, false
	if autoWR and realWR ~= nil then wrFrac = realWR; hasRealWR = true end
	if autoQueue and realQueueMin ~= nil then queueMin = realQueueMin; hasRealQueue = true end
	if autoMatch and realMatchMin ~= nil then matchMin = realMatchMin; hasRealMatch = true end

	local ptsWin = db.bonusMode and self.PTS_BONUS_WIN or self.PTS_NORMAL_WIN
	local ptsLoss = db.bonusMode and self.PTS_BONUS_LOSS or self.PTS_NORMAL_LOSS
	local avgPts = (wrFrac * ptsWin) + ((1 - wrFrac) * ptsLoss)

	local cycleMin = queueMin + matchMin
	local ptsPerHour = (cycleMin > 0) and (avgPts * (60 / cycleMin)) or 0
	local sesSec = self.session and self.session.playSec or 0
	local sessionPtsPerHour = (sesSec >= 120) and ((self.session.pts or 0) * 3600 / sesSec) or nil

	local manualQVal = self.Clamp(tonumber(db.manualQuestPts) or self.QUEST_PTS, 100, 3000)
	local effectiveQuests = db.autoQuests and weekly.totalPending or self.Clamp(tonumber(db.pendingQuests) or 0, 0, 10)
	local questBonus = db.autoQuests and (weekly.totalPendingPts or (weekly.totalPending * self.QUEST_PTS)) or (effectiveQuests * manualQVal)

	local rankCur = math.max(0, tonumber(db.rankCurrent) or 0)
	local rankMax = math.max(1, tonumber(db.rankMax) or 750)
	local totalPts = math.max(0, tonumber(db.totalPoints) or 0)
	self:SanitizeWeeklyCap(db, "stats")
	local weeklyCap = math.max(2700, tonumber(db.weeklyCap) or 8400)
	local r14Target = math.max(1, tonumber(db.r14Target) or self.R14_TARGET)
	local isCapped = (totalPts >= weeklyCap)
	local isR14 = (totalPts >= r14Target)
	local capInc = math.max(0, tonumber(db.weeklyCapIncrease) or 0)
	local _, _, _, _, nextRankCumEnd, nextRankWeek = self:GetRankFromTotalPoints(totalPts)
	local seasonWeek, _, nextCapTarget, _, capRankCeiling = self:GetSeasonWeekForCap(weeklyCap)
	local seasonWeeksTotal = self.SEASON_CAPS and #self.SEASON_CAPS or 10

	todaySummaryCache.wins = todayWins
	todaySummaryCache.losses = todayLosses
	todaySummaryCache.pts = todayPts
	self.lastTodaySummary = todaySummaryCache

	local weeksToR14Cap = nil
	if r14Target > weeklyCap then
		if r14Target == self.R14_TARGET and self.SEASON_CAPS then
			local curWk = nil
			for wk = 1, #self.SEASON_CAPS do
				if self.SEASON_CAPS[wk] >= weeklyCap then
					curWk = wk
					break
				end
			end
			if curWk then
				weeksToR14Cap = math.max(0, #self.SEASON_CAPS - curWk)
			end
		end
		if weeksToR14Cap == nil and capInc > 0 then
			weeksToR14Cap = math.ceil((r14Target - weeklyCap) / capInc)
		end
	end

	local dataQuality = "init"
	if hasRealWR then dataQuality = "live"
	elseif hasRealQueue or (db.rankNumber or 0) > 0 or totalPts > 0 then dataQuality = "partial" end

	return {
		wins = wins, losses = losses, totalMatches = totalMatches, queueSamples = qsCount,
		todayWins = todayWins, todayLosses = todayLosses, todayPts = todayPts, todayPlaySec = todayPlaySec,
		weekWins = weekWins, weekLosses = weekLosses, weekPts = weekPts,
		byMap = byMap, realWR = realWR, realQueueMin = realQueueMin, realMatchMin = realMatchMin,
		hasRealWR = hasRealWR, hasRealQueue = hasRealQueue, hasRealMatch = hasRealMatch,
		autoWR = autoWR, autoQueue = autoQueue, autoMatch = autoMatch,
		isAllRealAuto = (autoWR and autoQueue and autoMatch),
		isAnyRealAuto = (autoWR or autoQueue or autoMatch),
		usingAutoHours = usingAutoHours, realHoursPerDay = realHoursPerDay,
		totalPlaySec = totalPlaySec, activeDays = activeDays,
		meaningfulDays = meaningfulDays, paceDays = paceDays,
		dataQuality = dataQuality, weekly = weekly,
		wrPct = wrFrac * 100, queueMin = queueMin, matchMin = matchMin, cycleMin = cycleMin,
		ptsWin = ptsWin, ptsLoss = ptsLoss, avgPts = avgPts, ptsPerHour = ptsPerHour,
		sessionPtsPerHour = sessionPtsPerHour, hoursPerDay = hoursPerDay,
		sessionStreak = self.session and self.session.streak or 0,
		effectiveQuests = effectiveQuests, questBonus = questBonus, manualQuestPts = manualQVal,
		rankCur = rankCur, rankMax = rankMax, totalPts = totalPts, weeklyCap = weeklyCap, r14Target = r14Target,
		seasonWeek = seasonWeek, seasonWeeksTotal = seasonWeeksTotal, nextCapTarget = nextCapTarget, capRankCeiling = capRankCeiling,
		capRemainingPts = math.max(0, weeklyCap - totalPts),
		nextRankCumEnd = nextRankCumEnd, nextRankWeek = nextRankWeek,
		isCapped = isCapped, isR14 = isR14, capInc = capInc, weeksToR14Cap = weeksToR14Cap,
		hkToday = math.max(0, tonumber(db.hkToday) or 0),
		hkYesterday = math.max(0, tonumber(db.hkYesterday) or 0),
		hkWeek = math.max(0, tonumber(db.hkWeek) or 0),
		hkLastWeek = math.max(0, tonumber(db.hkLastWeek) or 0),
		hkLifetime = math.max(0, tonumber(db.hkLifetime) or 0),
		highestRankNumber = math.max(0, tonumber(db.highestRankNumber) or 0),
		highestRankName = type(db.highestRankName) == "string" and db.highestRankName or "",
		avIgnored = math.max(0, tonumber(db.avIgnored) or 0),
		nextRank = ((db.rankNumber or 0) >= 14 or isR14) and CalcGoal(0, false, questBonus, avgPts, cycleMin, hoursPerDay) or CalcGoal(rankMax - rankCur, false, questBonus, avgPts, cycleMin, hoursPerDay),
		cap = CalcGoal(weeklyCap - totalPts, true, questBonus, avgPts, cycleMin, hoursPerDay),
		r14 = CalcGoal(r14Target - totalPts, true, questBonus, avgPts, cycleMin, hoursPerDay),
	}
end

function NS:PrintRankTable()
	local db = self:EnsureDB()
	local L = self.L
	self.Print(L.RANK_TABLE_HDR)
	local cum = 0
	for i = 1, #self.RANK_TABLE do
		local row = self.RANK_TABLE[i]
		local req = self:GetExpectedRankMax(i - 1)
		cum = cum + req
		local curTag = ((db.rankNumber or 0) == (i - 1)) and " |cff44ee66<--|r" or ""
		local wkStr = string.format(L.WEEK_NUM_SHORT, row.week)
		self.Print(string.format(L.RANK_TABLE_ROW, row.rank, self.FormatNumber(req), self.FormatNumber(cum), wkStr, curTag))
	end
end

function NS:ShareSummary(channel)
	local db = self:EnsureDB()
	local L = self.L
	local st = self:ComputeStats()
	local rankTag
	if (db.rankNumber or 0) >= 14 or st.isR14 then
		rankTag = string.format("R14 %s (MAX)", db.rankName or "")
	elseif (db.rankNumber or 0) > 0 then
		rankTag = string.format("R%d %s (%d/%d)", db.rankNumber, db.rankName or "", st.rankCur, st.rankMax)
	else
		rankTag = "PvP"
	end
	local msg = string.format(L.SHARE_FMT or "[WarlordRank] %s | Total: %d/%d | R14: %.1f%% (%d BGs) | WR: %.0f%% | HK: %s (%d)",
		rankTag, st.totalPts, st.weeklyCap, self.Clamp(st.totalPts * 100 / st.r14Target, 0, 100), st.r14.bgs, st.wrPct, NS.FormatNumber(st.hkLifetime), st.hkToday)
	local ch = string.lower(tostring(channel or ""))
	if type(SendChatMessage) == "function" and (ch == "bg" or ch == "party" or ch == "raid" or ch == "guild" or ch == "say") then
		local targetCh = (ch == "bg" and "INSTANCE_CHAT") or string.upper(ch)
		if ch == "party" and _G.IsInRaid and _G.IsInRaid() then
			targetCh = "RAID"
		end
		pcall(SendChatMessage, msg, targetCh)
	else
		self.Print(msg)
	end
end

-- Slash commands: /wr, /r14, /warlord
SLASH_WARLORDRANK1 = "/wr"
SLASH_WARLORDRANK2 = "/r14"
SLASH_WARLORDRANK3 = "/warlord"
SlashCmdList["WARLORDRANK"] = function(msg)
	local raw = tostring(msg or "")
	raw = string.gsub(raw, "^%s+", "")
	raw = string.gsub(raw, "%s+$", "")
	local cmd, rest = string.match(raw, "^(%S+)%s*(.*)$")
	cmd = cmd and string.lower(cmd) or ""

	local db = NS:EnsureDB()
	local L = NS.L

	if cmd == "" or cmd == "toggle" then
		if NS.ToggleUI then NS:ToggleUI() end
	elseif cmd == "auto" then
		NS:RestoreAutoMode()
		NS.Print(L.AUTO_OK)
	elseif cmd == "weekly" then
		local sub = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
		if sub == "reset" or sub == "clear" then
			db.knownWeeklyQuests = {}
			db.oneTimeCompletedQuests = {}
			db.prevWeekCompletedIDs = {}
			db.weeklyCompleted = {}
			db.weeklyChatCompleted = 0
			db.weeklyChatCompletedPts = 0
			db.expectedWeeklies = 1
			NS:MarkWeeklyDirty()
			if NS.ClearQuestScanCaches then NS:ClearQuestScanCaches() end
			if NS.ScanWeeklyPvPQuests then NS:ScanWeeklyPvPQuests() end
			if NS.RefreshUI then NS:RefreshUI() end
			NS.Print(L.WEEKLY_RESET_OK)
		else
			if NS.ScanWeeklyPvPQuests then NS:ScanWeeklyPvPQuests() end
			local w = NS:GetWeeklySummary()
			NS.Print(string.format(L.WEEKLY_CMD_FMT,
				w.completed, w.ready, w.inProgress, w.unpicked, w.target, w.totalPendingPts or 0, NS.FormatResetCountdown(w.secUntilReset)))
			for i = 1, #(w.activeList or {}) do
				local q = w.activeList[i]
				NS.Print(string.format("  [Act] %s: +%dp%s (%s)", tostring(q.title), q.pts or NS.QUEST_PTS, q.verified and "" or "*", q.ready and L.WEEKLY_TT_READY_TAG or (q.progress or L.WEEKLY_TT_PROG_TAG)))
			end
			for i = 1, #(w.completedList or {}) do
				local c = w.completedList[i]
				NS.Print(string.format("  [OK] %s: +%dp", tostring(c.title), c.pts or NS.QUEST_PTS))
			end
			if (w.oneTimeCount or 0) > 0 then
				NS.Print(string.format(L.WEEKLY_CMD_ONETIME_FMT, w.oneTimeCount))
			end
		end
	elseif cmd == "ranks" or cmd == "rangos" then
		NS:PrintRankTable()
	elseif cmd == "about" or cmd == "credits" or cmd == "creditos" then
		NS.Print(string.format(L.ABOUT_FMT, NS.VERSION, NS.AUTHOR, NS.BATTLETAG, NS.CHARACTER_CREDIT, NS.GITHUB_URL))
	elseif cmd == "lang" or cmd == "idioma" or cmd == "language" then
		if rest and rest ~= "" and NS.NormalizeLangPref and NS.ApplyLocale then
			local norm = NS:NormalizeLangPref(rest)
			local rawLow = string.lower(rest)
			if norm == "auto" and rawLow ~= "auto" then
				NS.Print(L.LANG_USAGE)
			else
				db.language = norm
				NS:ApplyLocale(db.language)
				if NS.ApplyLocalizedLabels then NS:ApplyLocalizedLabels() end
				if NS.RefreshUI then NS:RefreshUI() end
				NS.Print(string.format(NS.L.LANG_SET_OK, NS.GetLanguageDisplayName and NS:GetLanguageDisplayName(db.language) or db.language))
			end
		else
			NS.Print(L.LANG_USAGE)
		end
	elseif cmd == "show" then
		db.shown = true
		if db.docked and not (NS.HasVisiblePvPAnchor and NS:HasVisiblePvPAnchor()) then
			db.docked = false
			NS.Print(L.DOCK_OFF)
		end
		if NS.UpdateDockLayout then NS:UpdateDockLayout() end
		if NS.RefreshUI then NS:RefreshUI() end
	elseif cmd == "hide" then
		db.shown = false
		if NS.UpdateDockLayout then NS:UpdateDockLayout() end
	elseif cmd == "dock" then
		db.docked = true
		db.shown = true
		if NS.UpdateDockLayout then NS:UpdateDockLayout() end
		if NS.RefreshUI then NS:RefreshUI() end
		NS.Print(L.DOCK_ON)
	elseif cmd == "float" then
		db.docked = false
		db.shown = true
		if NS.UpdateDockLayout then NS:UpdateDockLayout() end
		if NS.RefreshUI then NS:RefreshUI() end
		NS.Print(L.DOCK_OFF)
	elseif cmd == "scan" then
		if NS.RunFullSync then
			NS:RunFullSync(true, true)
		end
	elseif cmd == "dump" then
		if NS.DumpPvPUI then NS:DumpPvPUI() end
	elseif cmd == "minimap" then
		db.minimap.hide = not db.minimap.hide
		if NS.UpdateMinimapButton then NS:UpdateMinimapButton() end
		if NS.RefreshUI then NS:RefreshUI() end
		NS.Print(db.minimap.hide and L.MINIMAP_HIDDEN or L.MINIMAP_SHOWN)
	elseif cmd == "embed" then
		db.embedPvP = not (db.embedPvP ~= false)
		if NS.RefreshPvPEmbed then NS:RefreshPvPEmbed() end
		if NS.RefreshUI then NS:RefreshUI() end
		NS.Print(db.embedPvP and L.EMBED_ON or L.EMBED_OFF)
	elseif cmd == "sound" or cmd == "alerts" or cmd == "alertas" then
		local sub = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
		if sub == "test" or sub == "preview" or sub == "prueba" then
			NS:PreviewMilestoneAlert()
		else
			db.soundAlerts = not (db.soundAlerts ~= false)
			if NS.RefreshUI then NS:RefreshUI() end
			NS.Print(db.soundAlerts and L.ALERTS_ON or L.ALERTS_OFF)
		end
	elseif cmd == "status" then
		if NS.SyncCharacterPvPStats then NS:SyncCharacterPvPStats() end
		local st = NS:ComputeStats()
		local w = st.weekly
		local rankStr
		if (db.rankNumber or 0) >= 14 or st.isR14 then
			rankStr = string.format("R14 %s (MAX)", db.rankName or "")
		elseif (db.rankNumber or 0) > 0 then
			rankStr = string.format("R%d %s (%d/%d)", db.rankNumber, db.rankName or "", st.rankCur, st.rankMax)
		else
			rankStr = L.NO_RANK_TAG
		end
		local syncAge = (db.lastScanAt or 0) > 0 and string.format("%ds", math.max(0, ((time and time()) or 0) - db.lastScanAt)) or L.NEVER_TAG
		NS.Print(string.format(L.STATUS_LINE1_FMT, rankStr, st.totalPts, st.weeklyCap, st.totalPts * 100 / st.r14Target, NS.FormatNumber(st.hkLifetime), st.hkToday, NS.FormatResetCountdown(w.secUntilReset)))
		NS.Print(string.format(L.STATUS_LINE2_FMT, st.wrPct, st.totalMatches, st.queueMin, st.matchMin, st.ptsPerHour, w.completed, w.target, st.effectiveQuests, syncAge))
	elseif cmd == "share" then
		NS:ShareSummary(rest)
	elseif cmd == "debug" then
		db.debug = not db.debug
		NS.Print(db.debug and L.DEBUG_ON or L.DEBUG_OFF)
	elseif cmd == "reset" then
		NS:ClearHistory()
		NS.Print(L.RESET_OK)
	elseif cmd == "resetpos" then
		db.pos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 0 }
		if NS.ApplyWindowPosition then NS:ApplyWindowPosition() end
		NS.Print(L.RESETPOS_OK)
	elseif cmd == "scale" or cmd == "escala" then
		local sub = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
		if sub == "reset" or sub == "default" or sub == "1" or sub == "100" or sub == "100%" then
			db.uiScale = 1.0
			if NS.ApplyWindowScale then NS:ApplyWindowScale() end
			if NS.RefreshUI then NS:RefreshUI() end
			NS.Print(string.format(L.SCALE_SET_FMT, 100))
		else
			local num = tonumber((string.gsub(sub, "%%$", "")))
			if num and num >= 75 and num <= 135 then
				num = num / 100
			end
			if num and num >= 0.75 and num <= 1.35 then
				db.uiScale = math.floor(num * 100 + 0.5) / 100
				if NS.ApplyWindowScale then NS:ApplyWindowScale() end
				if NS.RefreshUI then NS:RefreshUI() end
				NS.Print(string.format(L.SCALE_SET_FMT, math.floor(db.uiScale * 100 + 0.5)))
			else
				NS.Print(L.SCALE_USAGE)
			end
		end
	elseif cmd == "cap" or cmd == "limite" then
		local sub = string.match(rest or "", "^%s*(%d+)%s*$")
		if sub then
			local val = tonumber(sub)
			if NS:IsValidWeeklyCapCandidate(val, db.totalPoints, nil) then
				db.weeklyCap = math.floor(val + 0.5)
				NS:SanitizeWeeklyCap(db, "cmd")
				local stCur = NS:ComputeStats()
				if NS.RefreshUI then NS:RefreshUI() end
				local wkStr = string.format(L.SEASON_WEEK_FMT, stCur.seasonWeek or 1, stCur.seasonWeeksTotal or 10)
				NS.Print(string.format(L.CAP_VALIDATED_FMT, NS.FormatNumber(stCur.weeklyCap), wkStr, stCur.capRankCeiling or 14))
			else
				local minAllowed = math.max(2700, tonumber(db.totalPoints) or 0)
				local maxAllowed = math.max(30000, tonumber(db.r14Target) or 24750)
				NS.Print(string.format(L.CAP_INVALID_FMT, tostring(sub), NS.FormatNumber(minAllowed), NS.FormatNumber(maxAllowed)))
			end
		else
			local healed, oldC, newC = NS:SanitizeWeeklyCap(db, "cmd")
			local stCur = NS:ComputeStats()
			local wkStr = string.format(L.SEASON_WEEK_FMT, stCur.seasonWeek or 1, stCur.seasonWeeksTotal or 10)
			if healed then
				if NS.RefreshUI then NS:RefreshUI() end
				NS.Print(string.format(L.CAP_HEALED_FMT, NS.FormatNumber(oldC), NS.FormatNumber(newC), wkStr))
			else
				NS.Print(string.format(L.CAP_VALIDATED_FMT, NS.FormatNumber(stCur.weeklyCap), wkStr, stCur.capRankCeiling or 14))
			end
		end
	elseif cmd == "set" then
		local a, b = string.match(rest or "", "^(%d+)%s*(%d*)$")
		local total = tonumber(a)
		local cap = tonumber(b)
		if total then
			db.totalPoints = math.max(0, total)
			NS.lastConfirmedServerTotal = nil
			if cap and cap > 0 and NS:IsValidWeeklyCapCandidate(cap, db.totalPoints, nil) then
				db.weeklyCap = math.floor(cap + 0.5)
			else
				NS:SanitizeWeeklyCap(db, "set")
			end
			NS:SyncRankFromTotalPoints(true)
			NS:InitMilestoneBaseline()
			if NS.RefreshUI then NS:RefreshUI() end
			NS.Print(string.format("%s %d / %d (R%d: %d/%d)", L.SET_OK, db.totalPoints, db.weeklyCap, db.rankNumber or 0, db.rankCurrent or 0, db.rankMax or 0))
		else
			NS.Print(L.SET_USAGE)
		end
	elseif cmd == "addwin" then
		NS:AddQueueSample(480, "Arathi Basin")
		NS:RecordMatch("Arathi Basin", true, 480, 780)
		NS.Print(L.ADDWIN_OK)
	elseif cmd == "addloss" then
		NS:AddQueueSample(540, "Warsong Gulch")
		NS:RecordMatch("Warsong Gulch", false, 540, 840)
		NS.Print(L.ADDLOSS_OK)
	else
		NS.Print(L.HELP_LINE)
	end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
		local db = NS:EnsureDB()
		if NS.ApplyLocale then NS:ApplyLocale(db.language) end
	elseif event == "PLAYER_LOGIN" then
		local db = NS:EnsureDB()
		if NS.ApplyLocale then NS:ApplyLocale(db.language) end
		NS:CheckWeeklyRollover()
		if NS.InitScanner then NS:InitScanner() end
		if NS.InitTracker then NS:InitTracker() end
		if NS.InitUI then NS:InitUI() end
		NS:InitMilestoneBaseline()
		NS.Print(string.format(NS.L.LOADED, NS.VERSION))
	end
end)
