-- WarlordRank / Scanner.lua
-- Author: Deathztalker (John Matias Ortiz Peñailillo) | Character: Augustø Pynøchet
-- Deteccion automatica PvP v4.1: HKs de carrera, C_CurrencyInfo, eventos y parser en 7 idiomas
local NS = _G.WarlordRank
if not NS then return end

local Wipe = _G.wipe or function(t)
	for k in pairs(t) do t[k] = nil end
end

local cachedFrameObj = nil
local scanFrame = CreateFrame("Frame")
scanFrame:Hide()

local pendingDelay = nil
local followUpDelay = nil
local autoFullScanAttempts = 0
local hookedPvPRoots = {}
local hookedCharChildren = false
local recentActiveQuests = {}
local cachedRankFactionName = nil

-- Buffers reutilizables (sin crear tablas ni closures en cada escaneo)
local scanNorms = {}
local scanRaws = {}
local scanOwners = {}
local scanOwnerNames = {}
local scanCount = 0
local seenFrames = {}
local foldedAll = {}
local groupOrder = {}
local groupParts = {}
local groupOwner = {}
local groupOwnerName = {}
local pGroupOrder = {}
local pGroupParts = {}
local pGroupOwner = {}
local pGroupOwnerName = {}

local PVP_ROOT_NAMES = {
	"PVPRankFrame",
	"PVPFrame",
	"HonorFrame",
	"PVPParentFrame",
	"PVEFrame",
	"CharacterFrame",
	"PVPUIFrame",
	"CharacterPVPFrame",
	"ConquestFrame",
}

local QUEST_KEYWORDS = {
	"field of honor",
	"campo de honor",
	"campos de honor",
	"campo de honra",
	"travesia",
	"call to arms",
	"llamamiento a las armas",
	"chamado as armas",
	"for great honor",
	"por un gran honor",
	"por grande honra",
	"concerted efforts",
	"esfuerzos concertados",
	"semanal jcj",
	"semanal jxj",
	"pvp weekly",
	"settimanale pvp",
	"campo d'onore",
	"chiamata alle armi",
	"per un grande onore",
	"viaggio della stagione",
	"feld der ehre",
	"ruf zu den waffen",
	"fur grosse ehre",
	"champ d'honneur",
	"appel aux armes",
	"pour un grand honneur",
	"hebdomadaire jcj",
	"поле чести",
	"зов к оружию",
	"명예의 전장",
	"전투의 부름",
	"위대한 명예를 위하여",
	"시즌 여정",
	"荣誉战场",
	"战斗的召唤",
	"榮譽之地",
	"戰鬥的召喚",
	"為了偉大的榮譽",
	"賽季旅程",
	"travesia de temporada",
	"season's journey",
	"seasons journey",
	"jornada da temporada",
	"saisonreise",
	"periple saisonnier",
}

local questTooltipCache = {}
local questTooltipRetryAt = {}
local nonPvPQuestRetryAt = {}
local lastChatGainPts, lastChatGainAt, lastChatGainEvent = 0, 0, nil

function NS:ClearQuestScanCaches()
	Wipe(nonPvPQuestRetryAt)
	Wipe(questTooltipCache)
	Wipe(questTooltipRetryAt)
end

local ACCENT_MAP = {
	["\195\161"] = "a", ["\195\160"] = "a", ["\195\164"] = "a", ["\195\162"] = "a", ["\195\163"] = "a",
	["\195\169"] = "e", ["\195\168"] = "e", ["\195\171"] = "e", ["\195\170"] = "e",
	["\195\173"] = "i", ["\195\172"] = "i", ["\195\175"] = "i", ["\195\174"] = "i",
	["\195\179"] = "o", ["\195\178"] = "o", ["\195\182"] = "o", ["\195\180"] = "o", ["\195\181"] = "o",
	["\195\186"] = "u", ["\195\185"] = "u", ["\195\188"] = "u", ["\195\187"] = "u",
	["\195\177"] = "n", ["\195\167"] = "c", ["\195\159"] = "ss",
	["\195\128"] = "A", ["\195\129"] = "A", ["\195\130"] = "A", ["\195\131"] = "A", ["\195\132"] = "A",
	["\195\136"] = "E", ["\195\137"] = "E", ["\195\138"] = "E",
	["\195\141"] = "I", ["\195\142"] = "I",
	["\195\147"] = "O", ["\195\148"] = "O", ["\195\149"] = "O", ["\195\150"] = "O",
	["\195\153"] = "U", ["\195\154"] = "U", ["\195\155"] = "U", ["\195\156"] = "U",
	["\195\145"] = "N", ["\195\135"] = "C",
}

local function FoldLatin(str)
	if type(str) ~= "string" then return "" end
	return (string.gsub(str, "\195[\128-\191]", ACCENT_MAP))
end
NS.FoldLatin = FoldLatin

local function SafeRegisterEvent(frame, eventName)
	if frame and frame.RegisterEvent and eventName then
		pcall(frame.RegisterEvent, frame, eventName)
	end
end

local function NormalizeText(raw)
	if type(raw) ~= "string" then return "" end
	local s = NS.StripColors(raw)
	s = string.gsub(s, "|[nN]", " ")
	s = string.gsub(s, "\194\160", " ")
	s = string.gsub(s, "\226\128[\147\148]", "-")
	s = string.gsub(s, "[\r\n]+", " ")
	s = string.gsub(s, "%s+", " ")
	s = string.gsub(s, "^%s+", "")
	s = string.gsub(s, "%s+$", "")
	return s
end

local function GetRankFactionName()
	if cachedRankFactionName then return cachedRankFactionName end
	local fid = NS.RANK_FACTION_ID or 2800
	local name = nil
	if _G.C_MajorFactions and type(_G.C_MajorFactions.GetMajorFactionData) == "function" then
		local ok, data = pcall(_G.C_MajorFactions.GetMajorFactionData, fid)
		if ok and NS.IsPlain(data) and type(data) == "table" and NS.IsPlain(data.name) and type(data.name) == "string" and data.name ~= "" then
			name = data.name
		end
	end
	if not name and _G.C_Reputation and type(_G.C_Reputation.GetFactionDataByID) == "function" then
		local ok, data = pcall(_G.C_Reputation.GetFactionDataByID, fid)
		if ok and NS.IsPlain(data) and type(data) == "table" and NS.IsPlain(data.name) and type(data.name) == "string" and data.name ~= "" then
			name = data.name
		end
	end
	if not name and type(_G.GetFactionInfoByID) == "function" then
		local ok, fname = pcall(_G.GetFactionInfoByID, fid)
		if ok and NS.IsPlain(fname) and type(fname) == "string" and fname ~= "" then
			name = fname
		end
	end
	if name then
		cachedRankFactionName = string.lower(FoldLatin(name))
	end
	return cachedRankFactionName
end

function NS.IsRankPointsCurrencyName(rawName)
	if not NS.IsPlain(rawName) or type(rawName) ~= "string" or rawName == "" then return false end
	local name = string.lower(FoldLatin(rawName))
	local facName = GetRankFactionName()
	if facName and facName ~= "" and string.find(name, facName, 1, true) ~= nil then
		return true
	end
	return string.find(name, "puntos de rango", 1, true) ~= nil
		or string.find(name, "rank points", 1, true) ~= nil
		or string.find(name, "pontos de classificacao", 1, true) ~= nil
		or string.find(name, "pontos de ranque", 1, true) ~= nil
		or string.find(name, "rangpunkte", 1, true) ~= nil
		or string.find(name, "points de rang", 1, true) ~= nil
		or string.find(name, "punti grado", 1, true) ~= nil
		or string.find(name, "punti di grado", 1, true) ~= nil
		or string.find(name, "очки ранга", 1, true) ~= nil
		or string.find(rawName, "계급 점수", 1, true) ~= nil
		or string.find(rawName, "军阶点数", 1, true) ~= nil
		or string.find(rawName, "軍階點數", 1, true) ~= nil
		or string.find(rawName, "階級點數", 1, true) ~= nil
end

function NS.ParseRankPointsFromText(rawText)
	if not NS.IsPlain(rawText) or type(rawText) ~= "string" or rawText == "" then return nil end
	local norm = NormalizeText(rawText)
	local low = string.lower(FoldLatin(norm))
	local hasRankName = NS.IsRankPointsCurrencyName(norm)
	local numStr = string.match(low, "(%d[%d%.,]*)%s*puntos? de rango")
		or string.match(low, "puntos? de rango[^%d]*x?(%d[%d%.,]*)")
		or string.match(low, "(%d[%d%.,]*)%s*rank points?")
		or string.match(low, "rank points?[^%d]*x?(%d[%d%.,]*)")
		or string.match(low, "(%d[%d%.,]*)%s*pontos? de classificacao")
		or string.match(low, "pontos? de classificacao[^%d]*x?(%d[%d%.,]*)")
		or string.match(low, "(%d[%d%.,]*)%s*pontos? de ranque")
		or string.match(low, "pontos? de ranque[^%d]*x?(%d[%d%.,]*)")
		or string.match(low, "(%d[%d%.,]*)%s*rangpunkte")
		or string.match(low, "rangpunkte[^%d]*x?(%d[%d%.,]*)")
		or string.match(low, "(%d[%d%.,]*)%s*points? de rang")
		or string.match(low, "points? de rang[^%d]*x?(%d[%d%.,]*)")
		or string.match(low, "(%d[%d%.,]*)%s*punti? d?i? ?grado")
		or string.match(low, "punti? d?i? ?grado[^%d]*x?(%d[%d%.,]*)")
		or string.match(low, "(%d[%d%.,]*)%s*очк[^%d]*ранга")
		or string.match(low, "очк[^%d]*ранга[^%d]*x?(%d[%d%.,]*)")
		or string.match(norm, "계급 점수[^%d]*(%d[%d%.,]*)")
		or string.match(norm, "(%d[%d%.,]*)%s*계급 점수")
		or string.match(norm, "(%d[%d%.,]*)%s*军阶点数")
		or string.match(norm, "军阶点数[^%d]*(%d[%d%.,]*)")
		or string.match(norm, "(%d[%d%.,]*)%s*軍階點數")
		or string.match(norm, "軍階點數[^%d]*(%d[%d%.,]*)")
	if not numStr and hasRankName then
		numStr = string.match(low, "aumentad[oa] en%s*(%d[%d%.,]*)")
			or string.match(low, "aumento[^%d]*(%d[%d%.,]*)")
			or string.match(low, "(%d[%d%.,]*)%s*p%.?%s*de%s*reputacion")
			or string.match(low, "increased by%s*(%d[%d%.,]*)")
			or string.match(low, "aumentou em%s*(%d[%d%.,]*)")
			or string.match(low, "um%s*(%d[%d%.,]*)%s*erhoht")
			or string.match(low, "augmente de%s*(%d[%d%.,]*)")
			or string.match(low, "aumentat[oa] di%s*(%d[%d%.,]*)")
			or string.match(low, "увеличена на%s*(%d[%d%.,]*)")
			or string.match(norm, "(%d[%d%.,]*)만큼 증가")
			or string.match(norm, "평판이%s*(%d[%d%.,]*)")
			or string.match(norm, "声望提高了%s*(%d[%d%.,]*)")
			or string.match(norm, "聲望提高了%s*(%d[%d%.,]*)")
	end
	if not numStr then return nil end
	local pts = NS.ParseNumber(numStr)
	if pts and pts > 0 then
		return pts
	end
	return nil
end

local function SafeIsShown(f)
	if not f or (f.IsForbidden and f:IsForbidden()) or not f.IsShown then return false end
	local ok, shown = pcall(f.IsShown, f)
	return ok and NS.IsPlain(shown) and shown == true
end

local function SafeGetText(region)
	if not region or (region.IsForbidden and region:IsForbidden()) or not region.GetObjectType then return nil end
	local okT, otype = pcall(region.GetObjectType, region)
	if not okT or otype ~= "FontString" then return nil end
	if not SafeIsShown(region) then return nil end
	local ok, text = pcall(region.GetText, region)
	if ok and NS.IsPlain(text) and type(text) == "string" and text ~= "" then
		return text
	end
	return nil
end

local function SafeGetParent(frame)
	if not frame or not frame.GetParent then return nil end
	local ok, p = pcall(frame.GetParent, frame)
	if ok then return p end
	return nil
end

local function SafeGetName(frame)
	if not frame or not frame.GetName then return nil end
	local ok, n = pcall(frame.GetName, frame)
	if ok and NS.IsPlain(n) and type(n) == "string" and n ~= "" then
		return n
	end
	return nil
end

local function SafeIsQuestFlaggedCompleted(questID)
	if not questID or questID <= 0 then return false end
	if type(_G.IsQuestFlaggedCompleted) == "function" then
		local ok, v = pcall(_G.IsQuestFlaggedCompleted, questID)
		if ok and NS.IsPlain(v) and v == true then return true end
	elseif _G.C_QuestLog and type(_G.C_QuestLog.IsQuestFlaggedCompleted) == "function" then
		local ok, v = pcall(_G.C_QuestLog.IsQuestFlaggedCompleted, questID)
		if ok and NS.IsPlain(v) and v == true then return true end
	end
	return false
end

local function ResetScanBuffers()
	scanCount = 0
	Wipe(scanNorms)
	Wipe(scanRaws)
	Wipe(scanOwners)
	Wipe(scanOwnerNames)
	Wipe(seenFrames)
	Wipe(foldedAll)
	Wipe(groupOrder)
	Wipe(groupParts)
	Wipe(groupOwner)
	Wipe(groupOwnerName)
	Wipe(pGroupOrder)
	Wipe(pGroupParts)
	Wipe(pGroupOwner)
	Wipe(pGroupOwnerName)
end

local function IsDescendantOf(frame, ancestor)
	if not frame or not ancestor then return false end
	local cur = frame
	for _ = 1, 16 do
		if cur == ancestor then return true end
		cur = SafeGetParent(cur)
		if not cur then break end
	end
	return false
end

local function IsOwnAddonFrame(frame)
	if not frame then return false end
	if NS.frame and IsDescendantOf(frame, NS.frame) then return true end
	if NS.embedFrame and IsDescendantOf(frame, NS.embedFrame) then return true end
	if NS.minimapBtn and IsDescendantOf(frame, NS.minimapBtn) then return true end
	return false
end

function NS:ResetAutoScanFlag()
	autoFullScanAttempts = 0
end

function NS:GetCachedPvPFrame()
	if cachedFrameObj and not (cachedFrameObj.IsForbidden and cachedFrameObj:IsForbidden()) then
		return cachedFrameObj
	end
	local db = self:EnsureDB()
	if type(db.cachedPvPFrame) == "string" and db.cachedPvPFrame ~= "" then
		local f = _G[db.cachedPvPFrame]
		if f and not (f.IsForbidden and f:IsForbidden()) then
			cachedFrameObj = f
			return f
		end
	end
	return nil
end

local function IsPvPFrameShown()
	for i = 1, #PVP_ROOT_NAMES do
		local f = _G[PVP_ROOT_NAMES[i]]
		if SafeIsShown(f) then return true end
	end
	if cachedFrameObj and SafeIsShown(cachedFrameObj) then
		return true
	end
	return false
end

-- CharacterFrame y PVEFrame contienen pestañas ajenas al PvP: que esten abiertos
-- no significa que el panel de rango sea visible
local SHARED_ROOT_NAMES = {
	CharacterFrame = true,
	PVEFrame = true,
}

local function SafeIsVisible(f)
	if not SafeIsShown(f) or not f.IsVisible then return false end
	local ok, visible = pcall(f.IsVisible, f)
	return ok and NS.IsPlain(visible) and visible == true
end

local function IsPvPPanelVisible()
	for i = 1, #PVP_ROOT_NAMES do
		local name = PVP_ROOT_NAMES[i]
		if not SHARED_ROOT_NAMES[name] and SafeIsVisible(_G[name]) then return true end
	end
	return cachedFrameObj ~= nil and cachedFrameObj ~= _G.CharacterFrame
		and cachedFrameObj ~= _G.PVEFrame and SafeIsVisible(cachedFrameObj)
end

local function HookFrameOnce(f)
	if not f or hookedPvPRoots[f] or (f.IsForbidden and f:IsForbidden()) or not f.HookScript then
		return
	end
	hookedPvPRoots[f] = true
	f:HookScript("OnShow", function()
		NS:ScheduleScan(0.15, true)
	end)
	f:HookScript("OnHide", function()
		if not IsPvPFrameShown() then
			autoFullScanAttempts = 0
		end
	end)
end

function NS:HookPvPFrame(f)
	if f then
		HookFrameOnce(f)
	end
end

local function HookChildrenVararg(ok, ...)
	if not ok then return end
	local n = select("#", ...)
	for i = 1, n do
		HookFrameOnce(select(i, ...))
	end
end

local function HookKnownPvPRoots()
	for i = 1, #PVP_ROOT_NAMES do
		HookFrameOnce(_G[PVP_ROOT_NAMES[i]])
	end
	if cachedFrameObj then
		HookFrameOnce(cachedFrameObj)
	end
	if not hookedCharChildren and _G.CharacterFrame and _G.CharacterFrame.GetChildren then
		hookedCharChildren = true
		HookChildrenVararg(pcall(_G.CharacterFrame.GetChildren, _G.CharacterFrame))
	end
end

function NS:DetectHolidayBonusBG()
	local db = self:EnsureDB()
	local foundName = nil

	if _G.C_PvP and type(_G.C_PvP.GetHolidayBGInfo) == "function" then
		local ok, a, b = pcall(_G.C_PvP.GetHolidayBGInfo)
		if ok then
			if self.IsPlain(a) and type(a) == "table" then
				local candidate = (self.IsPlain(a.bgName) and a.bgName) or (self.IsPlain(a.name) and a.name)
				if (not self.IsPlain(a.isHoliday) or a.isHoliday ~= false) and type(candidate) == "string" and candidate ~= "" then
					foundName = candidate
				end
			elseif self.IsPlain(b) and type(b) == "string" and b ~= "" then
				foundName = b
			end
		end
	end

	if not foundName and type(_G.GetHolidayBGInfo) == "function" then
		local ok, _, bgName = pcall(_G.GetHolidayBGInfo)
		if ok and self.IsPlain(bgName) and type(bgName) == "string" and bgName ~= "" then
			foundName = bgName
		end
	end

	if not foundName and type(_G.GetNumBattlegroundTypes) == "function" and type(_G.GetBattlegroundInfo) == "function" then
		local okN, num = pcall(_G.GetNumBattlegroundTypes)
		if okN and self.IsPlain(num) and type(num) == "number" and num > 0 then
			for i = 1, num do
				local okI, localizedName, _, isHoliday, isRandom = pcall(_G.GetBattlegroundInfo, i)
				if okI and self.IsPlain(isHoliday) and isHoliday == true
					and (not self.IsPlain(isRandom) or not isRandom)
					and self.IsPlain(localizedName) and type(localizedName) == "string" and localizedName ~= "" then
					foundName = localizedName
					break
				end
			end
		end
	end

	local nowSec = (time and time()) or 0
	if foundName and foundName ~= "" then
		db.holidayBonusMap = foundName
		db.holidayBonusAt = nowSec
		return foundName
	end

	if type(db.holidayBonusMap) == "string" and db.holidayBonusMap ~= "" and (nowSec - (db.holidayBonusAt or 0)) <= 86400 then
		return db.holidayBonusMap
	end
	return nil
end

function NS:TrySyncFromMajorFactionAPI(silent)
	if not self.GetMajorFactionRankInfo then return false, false end
	local level, earned, need = self:GetMajorFactionRankInfo()
	if level == nil then return false, false end

	local db = self:EnsureDB()
	local oldRank = db.rankNumber or 0
	local changed = false

	if db.rankNumber ~= level then
		db.rankNumber = level
		changed = true
	end

	local title = self.GetLocalizedRankTitle and self:GetLocalizedRankTitle(level) or nil
	if title and title ~= "" and db.rankName ~= title then
		db.rankName = title
		changed = true
	end

	local derivedTotal
	if level >= 14 then
		if (db.rankCurrent or 0) ~= 0 or (db.rankMax or 0) ~= 0 or db.rankMaxRank ~= 14 or not db.rankMaxVerified then
			db.rankCurrent = 0
			db.rankMax = 0
			db.rankMaxRank = 14
			db.rankMaxVerified = true
			changed = true
		end
		derivedTotal = math.max(self.GetRankCumStart and self:GetRankCumStart(14) or (self.R14_TARGET or 24750), db.totalPoints or 0)
	else
		local expMax = (need and need > 0) and need or (self.GetExpectedRankMax and self:GetExpectedRankMax(level) or 750)
		local cur = math.max(0, tonumber(earned) or 0)
		local verified = (need and need > 0) and true or false
		if need and need > 0 then
			db.rankMaxByRank = db.rankMaxByRank or {}
			if db.rankMaxByRank[level] ~= need then
				db.rankMaxByRank[level] = need
			end
		end
		if db.rankCurrent ~= cur or db.rankMax ~= expMax or db.rankMaxRank ~= level or db.rankMaxVerified ~= verified then
			db.rankCurrent = cur
			db.rankMax = expMax
			db.rankMaxRank = level
			db.rankMaxVerified = verified
			changed = true
		end
		local cumBase = self.GetRankCumStart and self:GetRankCumStart(level) or 0
		derivedTotal = cumBase + cur
	end

	if derivedTotal and derivedTotal > 0 and db.totalPoints ~= derivedTotal then
		db.totalPoints = derivedTotal
		changed = true
	end
	if derivedTotal and derivedTotal > 0 and self.RecordConfirmedServerTotal then
		if self:RecordConfirmedServerTotal(derivedTotal, "majorFaction") then
			changed = true
		end
	end

	if (db.highestRankNumber or 0) > 14 or (db.highestRankNumber or 0) < 0 then
		db.highestRankNumber = math.min(14, math.max(0, level))
		db.highestRankName = (type(db.rankName) == "string" and db.rankName) or ""
		changed = true
	end
	if level > (db.highestRankNumber or 0) or (level == (db.highestRankNumber or 0) and type(db.rankName) == "string" and db.rankName ~= "" and db.highestRankName ~= db.rankName) then
		db.highestRankNumber = level
		if type(db.rankName) == "string" and db.rankName ~= "" then
			db.highestRankName = db.rankName
		end
		changed = true
	end

	local nowSec = (time and time()) or 0
	db.lastRankScanAt = nowSec
	db.lastScanAt = nowSec

	if level ~= oldRank then
		autoFullScanAttempts = 0
	end

	if changed then
		self:Debug(string.format("Sync MajorFaction %d: R%d %s (%d/%d) | Total %d",
			self.RANK_FACTION_ID or 2800, db.rankNumber or 0, tostring(db.rankName or ""),
			db.rankCurrent or 0, db.rankMax or 0, db.totalPoints or 0))
		if not silent and self.RefreshUI then self:RefreshUI() end
	end

	return changed, true
end

function NS:SyncCharacterPvPStats(silent)
	local db = self:EnsureDB()
	local mfChanged, mfActive = self:TrySyncFromMajorFactionAPI(true)
	local changed = mfChanged and true or false
	local oldRank = db.rankNumber or 0
	local rankChanged = false

	if not mfActive then
		if type(UnitPVPRank) == "function" then
			local okR, rankID = pcall(UnitPVPRank, "player")
			if okR and self.IsPlain(rankID) and type(rankID) == "number" and rankID > 0 then
				local num = self.DecodePvPRankID and self:DecodePvPRankID(rankID) or ((rankID >= 5 and rankID <= 18) and (rankID - 4) or nil)
				if num and num >= 1 and num <= 14 and num ~= oldRank then
					db.rankNumber = num
					changed = true
					rankChanged = true
				end
				if type(GetPVPRankInfo) == "function" then
					local okI, rName, rNum = pcall(GetPVPRankInfo, rankID, "player")
					if okI and self.IsPlain(rName) and type(rName) == "string" and rName ~= "" and rName ~= db.rankName then
						db.rankName = rName
						changed = true
					end
					if okI and self.IsPlain(rNum) and type(rNum) == "number" and rNum >= 1 and rNum <= 14 and rNum ~= db.rankNumber then
						db.rankNumber = rNum
						changed = true
						if rNum ~= oldRank then rankChanged = true end
					end
				end
			end
		end

		if (db.rankNumber or 0) > 0 and (rankChanged or (db.rankMaxRank or 0) ~= db.rankNumber) then
			local expMax, verified
			if self.GetExpectedRankMax then
				expMax, verified = self:GetExpectedRankMax(db.rankNumber)
			else
				expMax, verified = 750, false
			end
			if expMax and expMax > 0 and (db.rankMax ~= expMax or db.rankMaxRank ~= db.rankNumber) then
				db.rankMax = expMax
				db.rankMaxRank = db.rankNumber
				db.rankMaxVerified = verified and true or false
				changed = true
			elseif db.rankMaxRank ~= db.rankNumber then
				db.rankMaxRank = db.rankNumber
				db.rankMaxVerified = verified and true or false
			end
			if rankChanged then
				autoFullScanAttempts = 0
				if self.ScheduleScan then self:ScheduleScan(0.2, true) end
			end
		end

		if type(GetPVPRankProgress) == "function" then
			local okP, pct = pcall(GetPVPRankProgress)
			if okP and self.IsPlain(pct) and type(pct) == "number" and pct >= 0 and pct <= 1 then
				local pctDiff = math.abs((db.rankProgressPct or 0) - pct) > 0.0005
				if pctDiff then
					db.rankProgressPct = pct
				end
				if (db.rankMax or 0) > 0 and (rankChanged or (db.rankCurrent or 0) == 0 or (db.rankCurrent or 0) >= db.rankMax or (not db.rankMaxVerified and pctDiff)) then
					local estCur = math.floor(pct * db.rankMax + 0.5)
					if estCur ~= (db.rankCurrent or 0) then
						db.rankCurrent = estCur
						changed = true
					end
				end
			end
		end

		if (db.rankNumber or 0) > 0 and self.GetRankCumStart then
			local floorPts = self:GetRankCumStart(db.rankNumber)
			if (db.totalPoints or 0) < floorPts then
				if (db.rankMax or 0) > 0 and (db.rankCurrent or 0) >= db.rankMax then
					db.rankCurrent = math.floor((db.rankProgressPct or 0) * db.rankMax + 0.5)
				end
				local healedTot = floorPts + math.max(0, tonumber(db.rankCurrent) or 0)
				if db.totalPoints ~= healedTot then
					db.totalPoints = healedTot
					changed = true
				end
			end
		end
	end

	local apiToday, apiYesterday, apiWeek, apiLastWeek = 0, 0, 0, 0
	local hasApiToday = false
	if type(GetPVPSessionStats) == "function" then
		local okS, hk = pcall(GetPVPSessionStats)
		if okS and self.IsPlain(hk) and type(hk) == "number" and hk >= 0 then
			apiToday = hk
			hasApiToday = true
		end
	end
	if type(GetPVPYesterdayStats) == "function" then
		local okY, hk = pcall(GetPVPYesterdayStats)
		if okY and self.IsPlain(hk) and type(hk) == "number" and hk >= 0 then
			apiYesterday = hk
		end
	end
	if type(GetPVPThisWeekStats) == "function" then
		local okW, hk = pcall(GetPVPThisWeekStats)
		if okW and self.IsPlain(hk) and type(hk) == "number" and hk >= 0 then
			apiWeek = hk
		end
	end
	if type(GetPVPLastWeekStats) == "function" then
		local okLW, hk = pcall(GetPVPLastWeekStats)
		if okLW and self.IsPlain(hk) and type(hk) == "number" and hk >= 0 then
			apiLastWeek = hk
		end
	end

	local hkLife = nil
	local highRankID = 0
	if type(GetPVPLifetimeStats) == "function" then
		local okL, v1, v2, v3 = pcall(GetPVPLifetimeStats)
		if okL then
			if self.IsPlain(v1) and type(v1) == "number" then
				hkLife = v1
			end
			if self.IsPlain(v3) and type(v3) == "number" and v3 > 0 then
				highRankID = v3
			elseif self.IsPlain(v2) and type(v2) == "number" and v2 > 0 then
				highRankID = v2
			end
		end
	end
	if (not hkLife or hkLife == 0) and type(_G.GetStatistic) == "function" then
		local okSt, statVal = pcall(_G.GetStatistic, 588)
		if okSt and self.IsPlain(statVal) then
			local parsed = self.ParseNumber(tostring(statVal or ""))
			if parsed and parsed > (hkLife or 0) then
				hkLife = parsed
			end
		end
	end
	hkLife = math.max(hkLife or 0, db.hkLifetime or 0, apiToday or 0)

	if self.scannerInitialized then
		if self.CheckDailyHKRollover and self:CheckDailyHKRollover(hkLife, apiToday, apiYesterday) then
			changed = true
		end
		if self.CheckWeeklyRollover then
			self:CheckWeeklyRollover()
		end
	end

	if hasApiToday and (db.hkToday or 0) > 0 and apiToday < (db.hkToday or 0) then
		db.hkYesterdayTracked = math.max(apiYesterday, db.hkToday or 0)
		db.hkDayStartLifetime = math.max(0, hkLife - apiToday)
	elseif hasApiToday and hkLife >= apiToday then
		db.hkDayStartLifetime = math.max(0, hkLife - apiToday)
	elseif hkLife > 0 and (type(db.hkDayStartLifetime) ~= "number" or db.hkDayStartLifetime < 0 or db.hkDayStartLifetime > hkLife) then
		db.hkDayStartLifetime = math.max(0, hkLife - apiToday)
	end
	if hkLife > 0 and (type(db.hkWeekStartLifetime) ~= "number" or db.hkWeekStartLifetime < 0 or db.hkWeekStartLifetime > hkLife) then
		db.hkWeekStartLifetime = math.max(0, hkLife - apiToday)
	end

	local newHkToday
	if hasApiToday then
		newHkToday = apiToday
	else
		local trackedToday = (type(db.hkDayStartLifetime) == "number" and hkLife >= db.hkDayStartLifetime)
			and (hkLife - db.hkDayStartLifetime) or 0
		newHkToday = trackedToday
	end
	if db.hkToday ~= newHkToday then
		db.hkToday = newHkToday
		changed = true
	end

	if apiYesterday > (tonumber(db.hkYesterdayTracked) or 0) then
		db.hkYesterdayTracked = apiYesterday
	end
	local newHkYesterday = math.max(apiYesterday, tonumber(db.hkYesterdayTracked) or 0)
	if db.hkYesterday ~= newHkYesterday then
		db.hkYesterday = newHkYesterday
		changed = true
	end

	local trackedWeek = (type(db.hkWeekStartLifetime) == "number" and hkLife >= db.hkWeekStartLifetime)
		and (hkLife - db.hkWeekStartLifetime) or 0
	local newHkWeek = math.max(apiWeek, trackedWeek, newHkToday)
	if db.hkWeek ~= newHkWeek then
		db.hkWeek = newHkWeek
		changed = true
	end

	if apiLastWeek > (tonumber(db.hkLastWeekTracked) or 0) then
		db.hkLastWeekTracked = apiLastWeek
	end
	local newHkLastWeek = math.max(apiLastWeek, tonumber(db.hkLastWeekTracked) or 0)
	if db.hkLastWeek ~= newHkLastWeek then
		db.hkLastWeek = newHkLastWeek
		changed = true
	end

	hkLife = math.max(hkLife, db.hkToday or 0, db.hkWeek or 0)
	if hkLife > 0 and db.hkLifetime ~= hkLife then
		db.hkLifetime = hkLife
		changed = true
	end

	if (db.highestRankNumber or 0) > 14 or (db.highestRankNumber or 0) < 0 then
		db.highestRankNumber = math.min(14, math.max(0, db.rankNumber or 0))
		db.highestRankName = (type(db.rankName) == "string" and db.rankName) or ""
		changed = true
	end

	if highRankID > 0 then
		local hNum = self.DecodePvPRankID and self:DecodePvPRankID(highRankID) or ((highRankID >= 5 and highRankID <= 18) and (highRankID - 4) or nil)
		local hName = ""
		if type(GetPVPRankInfo) == "function" then
			local okH, rName, rNum = pcall(GetPVPRankInfo, highRankID, "player")
			if okH then
				if self.IsPlain(rName) and type(rName) == "string" then hName = rName end
				if self.IsPlain(rNum) and type(rNum) == "number" and rNum >= 1 and rNum <= 14 then hNum = rNum end
			end
		end
		if hNum and hNum >= 1 and hNum <= 14 then
			if hName == "" and self.GetLocalizedRankTitle then
				hName = self:GetLocalizedRankTitle(hNum) or ""
			end
			if hNum > (db.highestRankNumber or 0) or (hNum == (db.highestRankNumber or 0) and hName ~= "" and hName ~= db.highestRankName) then
				db.highestRankNumber = hNum
				if hName ~= "" then db.highestRankName = hName end
				changed = true
			end
		end
	end
	if (db.rankNumber or 0) > (db.highestRankNumber or 0) then
		db.highestRankNumber = db.rankNumber
		if type(db.rankName) == "string" and db.rankName ~= "" then
			db.highestRankName = db.rankName
		end
		changed = true
	end

	if changed and not silent and self.RefreshUI then
		self:RefreshUI()
	end
	return changed, mfActive
end

-- Sonda directa a C_CurrencyInfo (WoW Forever puede exponer puntos de rango como moneda)
function NS:TrySyncFromCurrencyAPI(silent)
	if not _G.C_CurrencyInfo then return false end
	local db = self:EnsureDB()
	local updated = false

	local function applyCurrencyInfo(info, cid)
		if not info or not self.IsPlain(info) or type(info) ~= "table" then return false end
		local rawName = self.IsPlain(info.name) and type(info.name) == "string" and info.name or ""
		if not self.IsRankPointsCurrencyName(rawName) then return false end

		if cid and cid > 0 and db.rankCurrencyID ~= cid then
			db.rankCurrencyID = cid
		end

		local qty = self.IsPlain(info.quantity) and type(info.quantity) == "number" and info.quantity or nil
		local earned = self.IsPlain(info.totalEarned) and type(info.totalEarned) == "number" and info.totalEarned or nil
		local maxQty = self.IsPlain(info.maxQuantity) and type(info.maxQuantity) == "number" and info.maxQuantity or nil

		local bestTot = (earned and earned > 0 and (not qty or earned >= qty)) and earned or qty
		if bestTot and bestTot > 0 then
			local offRank = self.GetOfficialRankNumber and self:GetOfficialRankNumber() or nil
			local floorPts = (offRank and offRank > 0 and self.GetRankCumStart) and self:GetRankCumStart(offRank) or 0
			if bestTot >= floorPts then
				if db.totalPoints ~= bestTot then
					db.totalPoints = bestTot
					updated = true
					if self.SyncRankFromTotalPoints then
						self:SyncRankFromTotalPoints(false)
					end
				end
				if self.RecordConfirmedServerTotal and self:RecordConfirmedServerTotal(bestTot, "currency") then
					updated = true
				end
			end
		end
		if maxQty and maxQty >= 2700 and self.SetValidatedWeeklyCap then
			if self:SetValidatedWeeklyCap(maxQty, bestTot or db.totalPoints, "currency") then
				updated = true
			end
		end
		if updated then
			db.lastScanAt = (time and time()) or db.lastScanAt or 0
			self:Debug(string.format("Sync C_CurrencyInfo (%s): %d / %d", tostring(info.name), db.totalPoints or 0, db.weeklyCap or 0))
		end
		return true
	end

	if db.rankCurrencyID and type(_G.C_CurrencyInfo.GetCurrencyInfo) == "function" then
		local ok, info = pcall(_G.C_CurrencyInfo.GetCurrencyInfo, db.rankCurrencyID)
		if ok and applyCurrencyInfo(info, db.rankCurrencyID) then
			if updated and not silent and self.RefreshUI then self:RefreshUI() end
			return updated
		end
	end

	if type(_G.C_CurrencyInfo.GetCurrencyListSize) == "function" and type(_G.C_CurrencyInfo.GetCurrencyListInfo) == "function" then
		local okS, count = pcall(_G.C_CurrencyInfo.GetCurrencyListSize)
		if okS and self.IsPlain(count) and type(count) == "number" and count > 0 then
			for i = 1, math.min(count, 120) do
				local okI, info = pcall(_G.C_CurrencyInfo.GetCurrencyListInfo, i)
				if okI and info and self.IsPlain(info) and type(info) == "table" and not info.isHeader then
					local cid = nil
					if type(_G.C_CurrencyInfo.GetCurrencyListLink) == "function" and type(_G.C_CurrencyInfo.GetCurrencyIDFromLink) == "function" then
						local okL, link = pcall(_G.C_CurrencyInfo.GetCurrencyListLink, i)
						if okL and self.IsPlain(link) and type(link) == "string" then
							local okC, id = pcall(_G.C_CurrencyInfo.GetCurrencyIDFromLink, link)
							if okC and self.IsPlain(id) and type(id) == "number" then cid = id end
						end
					end
					if applyCurrencyInfo(info, cid) then
						break
					end
				end
			end
		end
	end

	if updated and not silent and self.RefreshUI then self:RefreshUI() end
	return updated
end

-- Sonda segura a Faction ID 2800 ("Puntos de rango JcJ") via API de Friendship (usando umbrales para evitar offset -750)
function NS:TrySyncFromReputationAPI(silent)
	local db = self:EnsureDB()
	local fid = self.RANK_FACTION_ID or 2800
	local standing, reacMin, nextThresh = nil, nil, nil

	if _G.C_GossipInfo and type(_G.C_GossipInfo.GetFriendshipReputation) == "function" then
		local okF, info = pcall(_G.C_GossipInfo.GetFriendshipReputation, fid)
		if okF and self.IsPlain(info) and type(info) == "table" then
			if self.IsPlain(info.standing) and type(info.standing) == "number" and info.standing >= 0 then
				standing = info.standing
			end
			if self.IsPlain(info.reactionThreshold) and type(info.reactionThreshold) == "number" then
				reacMin = info.reactionThreshold
			end
			if self.IsPlain(info.nextThreshold) and type(info.nextThreshold) == "number" then
				nextThresh = info.nextThreshold
			end
		end
	end

	-- Nota: standing bruto de Faction 2800 empieza en 0 al Rango 1 (totalPoints - 750); nunca usarlo sin umbrales reales
	if not (standing and reacMin and nextThresh and nextThresh > reacMin) then
		return false
	end

	local span = nextThresh - reacMin
	if span < 750 or span > 3500 or standing < reacMin or standing > nextThresh then
		return false
	end

	local nowSec = (time and time()) or 0
	if (nowSec - (db.lastRankScanAt or 0)) <= 2 then
		return false
	end

	local cur = standing - reacMin
	local rNum, cumStart = nil, nil
	if self.GetRankByRequiredPoints then
		rNum, cumStart = self:GetRankByRequiredPoints(span)
	end
	local officialRank = self.GetOfficialRankNumber and self:GetOfficialRankNumber() or nil
	if officialRank and officialRank > 0 and rNum and rNum < officialRank then
		return false
	end

	local updated = false
	if db.rankCurrent ~= cur or db.rankMax ~= span then
		db.rankCurrent = cur
		db.rankMax = span
		updated = true
	end
	if rNum and db.rankNumber ~= rNum and (not officialRank or rNum >= officialRank) then
		db.rankNumber = rNum
		db.rankMaxRank = rNum
		updated = true
	end
	if cumStart ~= nil then
		local derivedTotal = cumStart + cur
		local floorPts = (officialRank and officialRank > 0 and self.GetRankCumStart) and self:GetRankCumStart(officialRank) or 0
		if derivedTotal >= floorPts and derivedTotal > 0 then
			if db.totalPoints ~= derivedTotal then
				db.totalPoints = derivedTotal
				updated = true
			end
			if self.RecordConfirmedServerTotal and self:RecordConfirmedServerTotal(derivedTotal, "reputation") then
				updated = true
			end
		end
	end

	if updated then
		db.lastScanAt = nowSec
		self:Debug(string.format("Sync Faction %d (umbrales): Total %d (R%d %d/%d)", fid, db.totalPoints or 0, db.rankNumber or 0, db.rankCurrent or 0, db.rankMax or 0))
		if not silent and self.RefreshUI then self:RefreshUI() end
	end
	return updated
end

local function MatchesPvPQuestTitle(title, questID, db)
	if questID and db and db.knownWeeklyQuests and db.knownWeeklyQuests[questID] then
		return true
	end
	if type(title) ~= "string" or title == "" then return false end
	local low = string.lower(FoldLatin(title))
	for i = 1, #QUEST_KEYWORDS do
		if string.find(low, QUEST_KEYWORDS[i], 1, true) then
			return true
		end
	end
	return false
end

local function ValidQuestPts(v)
	v = tonumber(v)
	if v and v >= 50 and v <= 10000 then
		return math.floor(v + 0.5)
	end
	return nil
end

local function CheckCurrencyEntryForRank(entry, rankCurrencyID)
	if not NS.IsPlain(entry) or type(entry) ~= "table" then return nil end
	local cid = NS.IsPlain(entry.currencyID) and tonumber(entry.currencyID) or nil
	local cname = (NS.IsPlain(entry.name) and entry.name) or (NS.IsPlain(entry.currencyName) and entry.currencyName) or nil
	if (rankCurrencyID and cid and cid == rankCurrencyID) or NS.IsRankPointsCurrencyName(cname) then
		local amt = (NS.IsPlain(entry.totalRewardAmount) and tonumber(entry.totalRewardAmount))
			or (NS.IsPlain(entry.quantity) and tonumber(entry.quantity))
			or (NS.IsPlain(entry.amount) and tonumber(entry.amount))
		return ValidQuestPts(amt)
	end
	return nil
end

local function ParseTooltipDataForRankPts(tt)
	if not NS.IsPlain(tt) or type(tt) ~= "table" or type(tt.lines) ~= "table" then return nil end
	local best = nil
	local prevText = nil
	for li = 1, #tt.lines do
		local line = tt.lines[li]
		if type(line) == "table" then
			local ltxt = NS.IsPlain(line.leftText) and type(line.leftText) == "string" and line.leftText or nil
			local rtxt = NS.IsPlain(line.rightText) and type(line.rightText) == "string" and line.rightText or nil
			if ltxt then
				local p1 = ValidQuestPts(NS.ParseRankPointsFromText(ltxt))
				if p1 and (not best or p1 > best) then best = p1 end
				if prevText then
					local pairP = ValidQuestPts(NS.ParseRankPointsFromText(prevText .. " " .. ltxt))
					if pairP and (not best or pairP > best) then best = pairP end
				end
				prevText = ltxt
			end
			if rtxt then
				local p2 = ValidQuestPts(NS.ParseRankPointsFromText(rtxt))
				if p2 and (not best or p2 > best) then best = p2 end
			end
		end
	end
	return best
end

local function CheckRepListForRank(reps, fid)
	if not NS.IsPlain(reps) or type(reps) ~= "table" then return nil end
	for i = 1, #reps do
		local r = reps[i]
		if NS.IsPlain(r) and type(r) == "table" then
			local rFid = NS.IsPlain(r.factionID) and tonumber(r.factionID) or nil
			local rName = NS.IsPlain(r.factionName) and r.factionName or nil
			if rFid == fid or NS.IsRankPointsCurrencyName(rName) then
				local amt = ValidQuestPts((NS.IsPlain(r.rewardAmount) and r.rewardAmount)
					or (NS.IsPlain(r.amount) and r.amount)
					or (NS.IsPlain(r.value) and r.value))
				if amt then return amt end
			end
		end
	end
	return nil
end

-- Deteccion dinamica de puntos de rango por mision (250p, 500p, 750p, 1000p, 1500p, etc.)
local function ExtractQuestRankReward(questID, questIdx, isPvPTitle)
	questID = tonumber(questID)
	local db = NS:EnsureDB()
	if questID and questID > 0 and db.knownWeeklyQuests and db.knownWeeklyQuests[questID] then
		local _, kPts, kVer = NS.GetKnownQuestMeta(db.knownWeeklyQuests[questID])
		if kVer and kPts and kPts > 0 then
			return kPts, true
		end
	end
	local nowT = (GetTime and GetTime()) or 0
	if questID and questID > 0 and not isPvPTitle then
		if nonPvPQuestRetryAt[questID] and nowT < nonPvPQuestRetryAt[questID] then
			return nil, false
		end
	end
	local rankCID = db.rankCurrencyID
	local fid = NS.RANK_FACTION_ID or 2800

	-- Tier 1a: C_QuestLog.GetQuestRewardCurrencies
	if questID and questID > 0 and _G.C_QuestLog and type(_G.C_QuestLog.GetQuestRewardCurrencies) == "function" then
		local ok, list = pcall(_G.C_QuestLog.GetQuestRewardCurrencies, questID)
		if ok and NS.IsPlain(list) and type(list) == "table" then
			for i = 1, #list do
				local amt = CheckCurrencyEntryForRank(list[i], rankCID)
				if amt then return amt, true end
			end
		end
	end

	-- Tier 1b: C_QuestInfoSystem.GetQuestRewardCurrencies
	if questID and questID > 0 and _G.C_QuestInfoSystem and type(_G.C_QuestInfoSystem.GetQuestRewardCurrencies) == "function" then
		local ok, list = pcall(_G.C_QuestInfoSystem.GetQuestRewardCurrencies, questID)
		if ok and NS.IsPlain(list) and type(list) == "table" then
			for i = 1, #list do
				local amt = CheckCurrencyEntryForRank(list[i], rankCID)
				if amt then return amt, true end
			end
		end
	end

	-- Tier 1c: GetNumQuestLogRewardCurrencies / GetQuestLogRewardCurrencyInfo (pasando questID explicito sin alterar seleccion)
	if questID and questID > 0 and type(_G.GetNumQuestLogRewardCurrencies) == "function" and type(_G.GetQuestLogRewardCurrencyInfo) == "function" then
		local okN, numCur = pcall(_G.GetNumQuestLogRewardCurrencies, questID)
		if okN and NS.IsPlain(numCur) and type(numCur) == "number" and numCur > 0 then
			for i = 1, numCur do
				local okC, cname, _, numItems, cid = pcall(_G.GetQuestLogRewardCurrencyInfo, i, questID)
				if okC and ((rankCID and NS.IsPlain(cid) and tonumber(cid) == rankCID) or NS.IsRankPointsCurrencyName(cname)) then
					local amt = ValidQuestPts(NS.IsPlain(numItems) and numItems or nil)
					if amt then
						return amt, true
					end
				end
			end
		end
	end

	-- Tier 1d: Reputaciones de recompensa (C_QuestLog & C_QuestInfoSystem -> Faccion 2800, cero asignaciones)
	if questID and questID > 0 then
		local qlRepFn = _G.C_QuestLog and _G.C_QuestLog.GetQuestRewardReputations
		if type(qlRepFn) == "function" then
			local okR, reps = pcall(qlRepFn, questID)
			local amt = okR and CheckRepListForRank(reps, fid) or nil
			if amt then return amt, true end
		end
		local qiRepFn = _G.C_QuestInfoSystem and _G.C_QuestInfoSystem.GetQuestRewardReputations
		if type(qiRepFn) == "function" then
			local okR, reps = pcall(qiRepFn, questID)
			local amt = okR and CheckRepListForRank(reps, fid) or nil
			if amt then return amt, true end
		end
	end

	-- Tier 1e: Reward Spells (hechizos de recompensa en misiones personalizadas de WoW Forever)
	if questID and questID > 0 and _G.C_QuestLog and type(_G.C_QuestLog.GetQuestRewardSpells) == "function" then
		local okS, spells = pcall(_G.C_QuestLog.GetQuestRewardSpells, questID)
		if okS and NS.IsPlain(spells) and type(spells) == "table" then
			for i = 1, #spells do
				local sp = spells[i]
				local spId = (type(sp) == "table" and tonumber(sp.spellID)) or tonumber(sp)
				if spId and spId > 0 then
					if type(_G.GetSpellDescription) == "function" then
						local okD, desc = pcall(_G.GetSpellDescription, spId)
						if okD and NS.IsPlain(desc) then
							local ptsD = ValidQuestPts(NS.ParseRankPointsFromText(desc))
							if ptsD then return ptsD, true end
						end
					end
					if _G.C_TooltipInfo and type(_G.C_TooltipInfo.GetSpellByID) == "function" then
						local okT, tt = pcall(_G.C_TooltipInfo.GetSpellByID, spId)
						if okT then
							local ptsT = ParseTooltipDataForRankPts(tt)
							if ptsT then return ptsT, true end
						end
					end
				end
			end
		end
	end

	-- Tier 1f: Items de recompensa (tokens/fichas con tooltip de puntos de rango)
	if questID and questID > 0 and type(_G.GetNumQuestLogRewards) == "function" and type(_G.GetQuestLogRewardInfo) == "function" then
		local okNR, numRew = pcall(_G.GetNumQuestLogRewards, questID)
		if okNR and NS.IsPlain(numRew) and type(numRew) == "number" and numRew > 0 then
			for i = 1, numRew do
				local okRI, iName, _, _, _, _, itemID = pcall(_G.GetQuestLogRewardInfo, i, questID)
				if okRI then
					if NS.IsPlain(iName) and type(iName) == "string" then
						local ptsI = ValidQuestPts(NS.ParseRankPointsFromText(iName))
						if ptsI then return ptsI, true end
					end
					if NS.IsPlain(itemID) and type(itemID) == "number" and itemID > 0
						and _G.C_TooltipInfo and type(_G.C_TooltipInfo.GetItemByID) == "function" then
						local okTI, tt = pcall(_G.C_TooltipInfo.GetItemByID, itemID)
						if okTI then
							local ptsTI = ParseTooltipDataForRankPts(tt)
							if ptsTI then return ptsTI, true end
						end
					end
				end
			end
		end
	end

	-- Tier 1g: Tooltip hyperlink de la mision (cache permanente si > 0, reintento cada 10s si 0)
	if questID and questID > 0 then
		local cached = questTooltipCache[questID]
		if cached and cached > 0 then
			return cached, true
		end
		if not questTooltipRetryAt[questID] or nowT >= questTooltipRetryAt[questID] then
			local foundPts = nil
			if _G.C_TooltipInfo and type(_G.C_TooltipInfo.GetHyperlink) == "function" then
				local okT, tt = pcall(_G.C_TooltipInfo.GetHyperlink, "quest:" .. tostring(questID))
				if okT then
					foundPts = ParseTooltipDataForRankPts(tt)
				end
			end
			if foundPts and foundPts > 0 then
				questTooltipCache[questID] = foundPts
				questTooltipRetryAt[questID] = nil
				return foundPts, true
			else
				questTooltipRetryAt[questID] = nowT + 10
			end
		end
		if not isPvPTitle then
			nonPvPQuestRetryAt[questID] = nowT + 180
		end
	end

	return nil, false
end

local ScanFrameForRankPoints

local function ScanRegionsForPts(best, ...)
	local n = select("#", ...)
	local hasRankLabel = false
	local siblingNum = nil
	for i = 1, n do
		local txt = SafeGetText(select(i, ...))
		if txt then
			local pts = ValidQuestPts(NS.ParseRankPointsFromText(txt))
			if pts and (not best or pts > best) then
				best = pts
			end
			if NS.IsRankPointsCurrencyName(txt) then
				hasRankLabel = true
			end
			local pure = string.match(NormalizeText(txt), "^%+?(%d[%d%.,]*)$")
			if pure then
				local pv = ValidQuestPts(NS.ParseNumber(pure))
				if pv and (not siblingNum or pv > siblingNum) then
					siblingNum = pv
				end
			end
		end
	end
	if hasRankLabel and siblingNum and (not best or siblingNum > best) then
		best = siblingNum
	end
	return best
end

local function ScanChildrenForPts(best, ...)
	local n = select("#", ...)
	for i = 1, n do
		local sub = ScanFrameForRankPoints(select(i, ...))
		if sub and (not best or sub > best) then
			best = sub
		end
	end
	return best
end

local function HandleRegionsForPts(best, ok, ...)
	if not ok then return best end
	return ScanRegionsForPts(best, ...)
end

local function HandleChildrenForPts(best, ok, ...)
	if not ok then return best end
	return ScanChildrenForPts(best, ...)
end

ScanFrameForRankPoints = function(root)
	if not SafeIsShown(root) then return nil end
	local best = nil
	if root.GetRegions then
		best = HandleRegionsForPts(best, pcall(root.GetRegions, root))
	end
	if root.GetChildren then
		best = HandleChildrenForPts(best, pcall(root.GetChildren, root))
	end
	return best
end

function NS:InspectOpenQuestRewards()
	local qid = nil
	if type(_G.GetQuestID) == "function" then
		local okQ, val = pcall(_G.GetQuestID)
		if okQ and self.IsPlain(val) then qid = tonumber(val) end
	end
	if (not qid or qid <= 0) and _G.C_QuestLog and type(_G.C_QuestLog.GetSelectedQuest) == "function" then
		local okS, val = pcall(_G.C_QuestLog.GetSelectedQuest)
		if okS and self.IsPlain(val) then qid = tonumber(val) end
	end

	local db = self:EnsureDB()
	if qid and qid > 0 and db.knownWeeklyQuests and db.knownWeeklyQuests[qid] then
		local _, _, alreadyVer = NS.GetKnownQuestMeta(db.knownWeeklyQuests[qid])
		if alreadyVer then return end
	end

	local title = nil
	if type(_G.GetTitleText) == "function" then
		local okT, val = pcall(_G.GetTitleText)
		if okT and self.IsPlain(val) and type(val) == "string" and val ~= "" then title = val end
	end
	if not title and qid and qid > 0 and _G.C_QuestLog and type(_G.C_QuestLog.GetTitleForQuestID) == "function" then
		local okT, val = pcall(_G.C_QuestLog.GetTitleForQuestID, qid)
		if okT and self.IsPlain(val) and type(val) == "string" and val ~= "" then title = val end
	end

	local pts = nil
	if type(_G.GetNumRewardCurrencies) == "function" and type(_G.GetQuestCurrencyInfo) == "function" then
		local okN, numCur = pcall(_G.GetNumRewardCurrencies, qid)
		if okN and self.IsPlain(numCur) and type(numCur) == "number" and numCur > 0 then
			for i = 1, numCur do
				local okC, cname, _, numItems, cid = pcall(_G.GetQuestCurrencyInfo, "reward", i)
				if okC and ((db.rankCurrencyID and self.IsPlain(cid) and tonumber(cid) == db.rankCurrencyID) or self.IsRankPointsCurrencyName(cname)) then
					local amt = ValidQuestPts(self.IsPlain(numItems) and numItems or nil)
					if amt then
						pts = amt
						break
					end
				end
			end
		end
	end

	if not pts and type(_G.GetNumRewardFactions) == "function" and type(_G.GetRewardFactionInfo) == "function" then
		local okF, numFac = pcall(_G.GetNumRewardFactions)
		if okF and self.IsPlain(numFac) and type(numFac) == "number" and numFac > 0 then
			for i = 1, numFac do
				local okR, fid, amt = pcall(_G.GetRewardFactionInfo, i)
				if okR and self.IsPlain(fid) and tonumber(fid) == (self.RANK_FACTION_ID or 2800) then
					local v = ValidQuestPts(self.IsPlain(amt) and amt or nil)
					if v then pts = v; break end
				end
			end
		end
	end

	if not pts and qid and qid > 0 then
		nonPvPQuestRetryAt[qid] = nil
		local detPts = ExtractQuestRankReward(qid, nil, true)
		if detPts and detPts > 0 then
			pts = detPts
		end
	end

	if not pts then
		for _, fn in ipairs({ _G.GetQuestText, _G.GetRewardText }) do
			if type(fn) == "function" then
				local okTxt, rawTxt = pcall(fn)
				if okTxt and self.IsPlain(rawTxt) then
					local parsed = ValidQuestPts(self.ParseRankPointsFromText(rawTxt))
					if parsed then pts = parsed; break end
				end
			end
		end
	end

	if not pts then
		pts = ScanFrameForRankPoints(_G.QuestInfoRewardsFrame)
			or ScanFrameForRankPoints(_G.QuestFrameDetailPanel)
			or ScanFrameForRankPoints(_G.QuestFrameRewardPanel)
			or (_G.QuestMapFrame and ScanFrameForRankPoints(_G.QuestMapFrame.DetailsFrame))
	end

	pts = ValidQuestPts(pts)
	if pts and qid and qid > 0 then
		self:SetKnownQuestMeta(qid, title, pts, true)
		local list = db.activeWeeklyList or {}
		for i = 1, #list do
			if list[i].id == qid then
				list[i].pts = pts
				list[i].verified = true
			end
		end
		self:Debug(string.format("Recompensa de mision inspeccionada: [%d] %s = +%dp", qid, tostring(title or "?"), pts))
		self:MarkWeeklyDirty()
		self:ScanWeeklyPvPQuests()
	end
end

local function ExtractQuestProgress(questIdx, isComplete, questID)
	local ready = (isComplete == 1 or isComplete == true)
	local progText = nil

	if type(GetNumQuestLeaderBoards) == "function" and type(GetQuestLogLeaderBoard) == "function" then
		local okN, numObj = pcall(GetNumQuestLeaderBoards, questIdx)
		if okN and NS.IsPlain(numObj) and type(numObj) == "number" and numObj > 0 then
			local allDone = true
			local curSum, reqSum = 0, 0
			local firstDesc = nil
			for o = 1, numObj do
				local okO, desc, _, finished = pcall(GetQuestLogLeaderBoard, o, questIdx)
				if okO and NS.IsPlain(desc) and type(desc) == "string" then
					if not firstDesc then firstDesc = desc end
					local a, b = string.match(desc, "(%d+)%s*/%s*(%d+)")
					if a and b then
						curSum = curSum + (tonumber(a) or 0)
						reqSum = reqSum + (tonumber(b) or 0)
					end
					if not finished then allDone = false end
				end
			end
			if numObj > 0 and allDone then ready = true end
			if reqSum > 0 then
				progText = string.format("%d/%d", curSum, reqSum)
			elseif firstDesc then
				progText = firstDesc
			end
		end
	end

	if not progText and questID and questID > 0 and _G.C_QuestLog and type(_G.C_QuestLog.GetQuestObjectives) == "function" then
		local okO, objs = pcall(_G.C_QuestLog.GetQuestObjectives, questID)
		if okO and NS.IsPlain(objs) and type(objs) == "table" and #objs > 0 then
			local allDone = true
			local curSum, reqSum = 0, 0
			local firstText = nil
			for i = 1, #objs do
				local obj = objs[i]
				if type(obj) == "table" then
					if not firstText and NS.IsPlain(obj.text) and type(obj.text) == "string" then
						firstText = obj.text
					end
					if NS.IsPlain(obj.numFulfilled) and NS.IsPlain(obj.numRequired)
						and type(obj.numFulfilled) == "number" and type(obj.numRequired) == "number" and obj.numRequired > 0 then
						curSum = curSum + obj.numFulfilled
						reqSum = reqSum + obj.numRequired
					end
					if not obj.finished then allDone = false end
				end
			end
			if allDone then ready = true end
			if reqSum > 0 then
				progText = string.format("%d/%d", curSum, reqSum)
			elseif firstText then
				progText = firstText
			end
		end
	end

	return ready, progText
end

-- Escanea misiones semanales activas, completadas (por ID conocido) y separa misiones unicas/catch-up post-reset
function NS:ScanWeeklyPvPQuests(silent)
	self:CheckWeeklyRollover()
	local db = self:EnsureDB()
	db.oneTimeCompletedQuests = db.oneTimeCompletedQuests or {}
	db.prevWeekCompletedIDs = db.prevWeekCompletedIDs or {}

	-- Snapshot de misiones activas previas (evita race condition si QUEST_REMOVED llega antes de QUEST_TURNED_IN)
	local prevActiveSet = {}
	for i = 1, #(db.activeWeeklyList or {}) do
		local pq = db.activeWeeklyList[i]
		if type(pq) == "table" and pq.id then
			prevActiveSet[pq.id] = pq
			recentActiveQuests[pq.id] = pq
		end
	end

	-- Fase A: Resolucion empirica post-reset (si IsQuestFlaggedCompleted sigue true tras cambiar semana -> mision unica)
	local resolvedPrev = nil
	for qid, info in pairs(db.prevWeekCompletedIDs) do
		resolvedPrev = resolvedPrev or {}
		resolvedPrev[qid] = info
	end
	if resolvedPrev then
		for qid, info in pairs(resolvedPrev) do
			if SafeIsQuestFlaggedCompleted(qid) then
				local pTitle = (type(info) == "table" and info.title) or ("#" .. tostring(qid))
				local pPts = (type(info) == "table" and info.pts) or self.QUEST_PTS
				local pWeek = (type(info) == "table" and info.weekKey) or 0
				db.oneTimeCompletedQuests[qid] = { title = pTitle, pts = pPts, weekKey = pWeek }
				if db.knownWeeklyQuests then db.knownWeeklyQuests[qid] = nil end
				self:Debug(string.format("Mision archivada como unica/catch-up tras reset: [%s] %s", tostring(qid), tostring(pTitle)))
			end
			db.prevWeekCompletedIDs[qid] = nil
		end
	end

	local function buildQuestEntry(qid, title, ready, progText, detPts, detVer)
		local _, knownPts, knownVer = NS.GetKnownQuestMeta(qid and db.knownWeeklyQuests and db.knownWeeklyQuests[qid])
		local pts, verified
		if detVer and detPts and detPts > 0 then
			pts, verified = detPts, true
		elseif knownVer and knownPts and knownPts > 0 then
			pts, verified = knownPts, true
		elseif detPts and detPts > 0 then
			pts, verified = detPts, false
		else
			pts, verified = (knownPts and knownPts > 0) and knownPts or self.QUEST_PTS, false
		end
		if qid and qid > 0 then
			self:SetKnownQuestMeta(qid, title, pts, verified)
		end
		local entry = {
			id = qid,
			title = title,
			ready = ready,
			progress = progText,
			pts = pts,
			verified = verified,
			oneTime = NS.IsOneTimeSeasonalQuestTitle(title),
		}
		if qid and qid > 0 then
			recentActiveQuests[qid] = entry
		end
		return entry
	end

	-- Fase C: Registro actual (se ejecuta antes que Fase B para nunca archivar misiones aun activas)
	local activeList = {}
	local newActiveSet = {}
	local repeatableActiveCount = 0
	if type(GetNumQuestLogEntries) == "function" and type(GetQuestLogTitle) == "function" then
		local okN, numEntries = pcall(GetNumQuestLogEntries)
		if okN and self.IsPlain(numEntries) and type(numEntries) == "number" then
			for i = 1, numEntries do
				local okQ, title, _, _, isHeader, _, isComplete, _, qid = pcall(GetQuestLogTitle, i)
				if okQ and self.IsPlain(title) and not isHeader then
					local isPvPTitle = MatchesPvPQuestTitle(title, qid, db)
					local detPts, detVer = ExtractQuestRankReward(qid, i, isPvPTitle)
					if (detPts and detPts > 0) or isPvPTitle then
						local ready, progText = ExtractQuestProgress(i, isComplete, qid)
						local item = buildQuestEntry(qid, title, ready, progText, detPts, detVer)
						table.insert(activeList, item)
						if qid then newActiveSet[qid] = true end
						if not item.oneTime then
							repeatableActiveCount = repeatableActiveCount + 1
						end
					end
				end
			end
		end
	elseif _G.C_QuestLog and type(_G.C_QuestLog.GetNumQuestLogEntries) == "function" and type(_G.C_QuestLog.GetInfo) == "function" then
		local okN, numEntries = pcall(_G.C_QuestLog.GetNumQuestLogEntries)
		if okN and self.IsPlain(numEntries) and type(numEntries) == "number" then
			for i = 1, numEntries do
				local okI, info = pcall(_G.C_QuestLog.GetInfo, i)
				if okI and self.IsPlain(info) and type(info) == "table" and not info.isHeader then
					local qid = info.questID
					local title = info.title
					local isPvPTitle = MatchesPvPQuestTitle(title, qid, db)
					local detPts, detVer = ExtractQuestRankReward(qid, i, isPvPTitle)
					if (detPts and detPts > 0) or isPvPTitle then
						local isComp = false
						if _G.C_QuestLog.IsComplete and qid then
							local okC, c = pcall(_G.C_QuestLog.IsComplete, qid)
							if okC and self.IsPlain(c) then isComp = (c == true) end
						end
						local ready, progText = ExtractQuestProgress(i, isComp, qid)
						local item = buildQuestEntry(qid, title, ready, progText, detPts, detVer)
						table.insert(activeList, item)
						if qid then newActiveSet[qid] = true end
						if not item.oneTime then
							repeatableActiveCount = repeatableActiveCount + 1
						end
					end
				end
			end
		end
	end

	db.activeWeeklyList = activeList
	db.detectedQuests = self.Clamp(#activeList, 0, 10)
	if repeatableActiveCount > (db.expectedWeeklies or 1) then
		db.expectedWeeklies = repeatableActiveCount
	end

	-- Detectar entregas ocurridas en esta sesion (mision que estaba activa y acaba de completarse)
	for qid, info in pairs(prevActiveSet) do
		if not newActiveSet[qid] and SafeIsQuestFlaggedCompleted(qid) and not db.weeklyCompleted[qid] then
			self:RecordWeeklyQuestTurnIn(qid, info.title, info.pts, info.verified, true)
		end
	end

	-- Fase B: Solo misiones semanales repetibles cuentan al verificar IsQuestFlaggedCompleted (excluyendo activas y recien entregadas)
	local archiveFromKnown = nil
	for qid, entry in pairs(db.knownWeeklyQuests or {}) do
		if not newActiveSet[qid] and not prevActiveSet[qid] then
			local kTitle, kPts, _, kOneTime = NS.GetKnownQuestMeta(entry, "#" .. tostring(qid))
			if kOneTime or db.oneTimeCompletedQuests[qid] or NS.IsOneTimeSeasonalQuestTitle(kTitle) then
				if SafeIsQuestFlaggedCompleted(qid) and not db.weeklyCompleted[qid] and not db.oneTimeCompletedQuests[qid] then
					archiveFromKnown = archiveFromKnown or {}
					archiveFromKnown[qid] = { title = kTitle, pts = kPts }
				end
			elseif SafeIsQuestFlaggedCompleted(qid) and not db.weeklyCompleted[qid] then
				db.weeklyCompleted[qid] = { title = kTitle, pts = kPts, at = (time and time()) or 0 }
			end
		end
	end
	if archiveFromKnown then
		for qid, info in pairs(archiveFromKnown) do
			db.oneTimeCompletedQuests[qid] = { title = info.title, pts = info.pts, weekKey = db.weekKey or 0 }
			if db.knownWeeklyQuests then db.knownWeeklyQuests[qid] = nil end
		end
	end

	self:MarkWeeklyDirty()
	if not silent and self.RefreshUI then
		self:RefreshUI()
	end
end

local function ResolvePanelRoot(owner)
	if not owner then return nil, nil end
	local best = owner
	local cur = owner
	for _ = 1, 6 do
		local parent = SafeGetParent(cur)
		if not parent or parent == _G.UIParent then
			best = cur
			break
		end
		if parent == _G.CharacterFrame or parent == _G.PVPParentFrame then
			best = cur
			break
		end
		cur = parent
		best = cur
	end
	return best, SafeGetName(best)
end

local function ExtractFromStrings(db)
	local updated = false
	local gotTotal, gotRankPts, gotCapInc, gotR14, gotRankName = false, false, false, false, false
	local matchedRankMax = nil

	local function NoteOwner(owner, ownerName)
		if not owner then return end
		local root, rootName = ResolvePanelRoot(owner)
		local target = root or owner
		cachedFrameObj = target
		if rootName and rootName ~= "" then
			db.cachedPvPFrame = rootName
		elseif ownerName and ownerName ~= "" then
			db.cachedPvPFrame = ownerName
		end
		HookFrameOnce(target)
	end

	local function TryMatchText(lowFolded, rawNorm, owner, ownerName)
		local matchedPts = false

		if not gotTotal then
			local totStr, capStr = string.match(lowFolded, "progreso de rango total%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "total rank progress%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "progresso de ranque total%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "gesamter rangfortschritt%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "progression de rang totale%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "progresso d?i? ?grado totale%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "общий прогресс ранга%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or (rawNorm and string.match(rawNorm, "총 계급 진척도[^%d]*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)"))
				or (rawNorm and string.match(rawNorm, "总军阶进度%s*[:：]?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)"))
				or (rawNorm and string.match(rawNorm, "總軍階進度%s*[:：]?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)"))
			if totStr and capStr then
				local totVal = NS.ParseNumber(totStr)
				local capVal = NS.ParseNumber(capStr)
				if totVal and capVal and capVal > 0 then
					if db.totalPoints ~= totVal then
						db.totalPoints = totVal
						updated = true
					end
					if (not NS.IsValidWeeklyCapCandidate or NS:IsValidWeeklyCapCandidate(capVal, math.max(totVal, db.totalPoints or 0), db.rankMax))
						and db.weeklyCap ~= capVal then
						db.weeklyCap = capVal
						updated = true
					end
					if totVal > 0 and NS.RecordConfirmedServerTotal and NS:RecordConfirmedServerTotal(totVal, "ui") then
						updated = true
					end
					gotTotal = true
					matchedPts = true
					NS:Debug("Match total/cap: " .. totVal .. " / " .. capVal)
				end
			end
		end

		if not gotRankPts then
			local rCurStr, rMaxStr = string.match(lowFolded, "puntos de rango%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "rank points%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "pontos de ranque%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "pontos de classificacao%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "rangpunkte%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "points de rang%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "punti d?i? ?grado%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or string.match(lowFolded, "очки ранга%s*:?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
				or (rawNorm and string.match(rawNorm, "계급 점수[^%d]*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)"))
				or (rawNorm and string.match(rawNorm, "军阶点数%s*[:：]?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)"))
				or (rawNorm and string.match(rawNorm, "軍階點數%s*[:：]?%s*(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)"))
			if rCurStr and rMaxStr then
				local rCur = NS.ParseNumber(rCurStr)
				local rMax = NS.ParseNumber(rMaxStr)
				if rCur and rMax and rMax > 0 then
					if db.rankCurrent ~= rCur or db.rankMax ~= rMax then
						db.rankCurrent = rCur
						db.rankMax = rMax
						updated = true
					end
					matchedRankMax = rMax
					gotRankPts = true
					matchedPts = true
					NS:Debug("Match rank points: " .. rCur .. " / " .. rMax)
				end
			end
		end

		if not gotCapInc then
			local incStr = string.match(lowFolded, "aumento de limite[^%d]*([%d%.,]+)")
				or string.match(lowFolded, "weekly cap increase[^%d]*([%d%.,]+)")
				or string.match(lowFolded, "aumento do limite[^%d]*([%d%.,]+)")
				or string.match(lowFolded, "wochencap%-erhohung[^%d]*([%d%.,]+)")
				or string.match(lowFolded, "augmentation de limite[^%d]*([%d%.,]+)")
				or string.match(lowFolded, "aumento del limite[^%d]*([%d%.,]+)")
				or string.match(lowFolded, "увеличение лимита[^%d]*([%d%.,]+)")
				or (rawNorm and string.match(rawNorm, "주간 한도 증가[^%d]*([%d%.,]+)"))
				or (rawNorm and string.match(rawNorm, "本周上限提升[^%d]*([%d%.,]+)"))
				or (rawNorm and string.match(rawNorm, "本週上限提升[^%d]*([%d%.,]+)"))
			if incStr then
				local inc = NS.ParseNumber(incStr)
				if inc then
					if db.weeklyCapIncrease ~= inc then
						db.weeklyCapIncrease = inc
						updated = true
					end
					if NS.SanitizeWeeklyCap and NS:SanitizeWeeklyCap(db, "capInc") then
						updated = true
					end
					gotCapInc = true
					NS:Debug("Match weekly cap increase: " .. inc)
				end
			end
		end

		if not gotR14 then
			local r14Str = string.match(lowFolded, "maximo de%s*([%d%.,]+)%s*para el rango%s*14")
				or string.match(lowFolded, "maximum of%s*([%d%.,]+)%s*for rank%s*14")
				or string.match(lowFolded, "maximo de%s*([%d%.,]+)%s*para o ranque%s*14")
				or string.match(lowFolded, "maximum von%s*([%d%.,]+)%s*fur rang%s*14")
				or string.match(lowFolded, "maximum de%s*([%d%.,]+)%s*pour le rang%s*14")
				or string.match(lowFolded, "massimo di%s*([%d%.,]+)%s*per il grado%s*14")
				or string.match(lowFolded, "максимум[^%d]*([%d%.,]+)[^%d]*14")
				or (rawNorm and string.match(rawNorm, "최대[^%d]*([%d%.,]+)[^%d]*14"))
				or (rawNorm and string.match(rawNorm, "最高[^%d]*([%d%.,]+)[^%d]*14"))
			if r14Str then
				local r14Val = NS.ParseNumber(r14Str)
				if r14Val and r14Val >= 5000 then
					if db.r14Target ~= r14Val then
						db.r14Target = r14Val
						updated = true
					end
					gotR14 = true
				end
			end
		end

		if not gotRankName and rawNorm then
			local foldedNorm = FoldLatin(rawNorm)
			local rNumStr, rName = string.match(foldedNorm, "^[Rr][Aa][Nn][Gg][Oo]%s+(%d+)%s*[%-%:]%s*(.+)$")
				or string.match(foldedNorm, "^[Rr][Aa][Nn][Kk]%s+(%d+)%s*[%-%:]%s*(.+)$")
				or string.match(foldedNorm, "^[Rr][Aa][Nn][Qq][Uu][Ee]%s+(%d+)%s*[%-%:]%s*(.+)$")
				or string.match(foldedNorm, "^[Rr][Aa][Nn][Gg]%s+(%d+)%s*[%-%:]%s*(.+)$")
				or string.match(foldedNorm, "^[Gg][Rr][Aa][Dd][Oo]%s+(%d+)%s*[%-%:]%s*(.+)$")
			if not rNumStr then
				local sPos, _, num2, name2 = string.find(foldedNorm, "[Rr][Aa][Nn][Gg][Oo]%s+(%d+)%s*[%-%:]%s*([^%|]+)")
				if not sPos then
					sPos, _, num2, name2 = string.find(foldedNorm, "[Rr][Aa][Nn][Kk]%s+(%d+)%s*[%-%:]%s*([^%|]+)")
				end
				if not sPos then
					sPos, _, num2, name2 = string.find(foldedNorm, "[Rr][Aa][Nn][Qq][Uu][Ee]%s+(%d+)%s*[%-%:]%s*([^%|]+)")
				end
				if not sPos then
					sPos, _, num2, name2 = string.find(foldedNorm, "[Rr][Aa][Nn][Gg]%s+(%d+)%s*[%-%:]%s*([^%|]+)")
				end
				if not sPos then
					sPos, _, num2, name2 = string.find(foldedNorm, "[Gg][Rr][Aa][Dd][Oo]%s+(%d+)%s*[%-%:]%s*([^%|]+)")
				end
				if sPos then rNumStr, rName = num2, name2 end
			end
			if not rNumStr then
				local ruNum, ruName = string.match(rawNorm, "Ранг%s+(%d+)%s*[%-%:%—]%s*([^%|]+)")
				if ruNum and ruName then
					rNumStr, rName = ruNum, ruName
				else
					local koNum, koName = string.match(rawNorm, "계급%s*(%d+)%s*[%-%:]%s*([^%|]+)")
					if koNum and koName then
						rNumStr, rName = koNum, koName
					else
						local zhNum, zhName = string.match(rawNorm, "军阶%s*(%d+)%s*[%-%:：]%s*([^%|]+)")
						if not zhNum then
							zhNum, zhName = string.match(rawNorm, "軍階%s*(%d+)%s*[%-%:：]%s*([^%|]+)")
						end
						if zhNum and zhName then
							rNumStr, rName = zhNum, zhName
						end
					end
				end
			end
			if rNumStr and rName then
				local rNum = tonumber(rNumStr)
				local origNumStr, origName = string.match(rawNorm, "[Rr][Aa][Nn][Gg][Oo]%s+(%d+)%s*[%-%:]%s*([^%|]+)")
				if not origNumStr then
					origNumStr, origName = string.match(rawNorm, "[Rr][Aa][Nn][Kk]%s+(%d+)%s*[%-%:]%s*([^%|]+)")
				end
				if not origNumStr then
					origNumStr, origName = string.match(rawNorm, "[Rr][Aa][Nn][Qq][Uu][Ee]%s+(%d+)%s*[%-%:]%s*([^%|]+)")
				end
				if not origNumStr then
					origNumStr, origName = string.match(rawNorm, "[Rr][Aa][Nn][Gg]%s+(%d+)%s*[%-%:]%s*([^%|]+)")
				end
				if not origNumStr then
					origNumStr, origName = string.match(rawNorm, "[Gg][Rr][Aa][Dd][Oo]%s+(%d+)%s*[%-%:]%s*([^%|]+)")
				end
				local cleanName = string.gsub((origName or rName), "%s+$", "")
				if rNum and cleanName ~= "" then
					if db.rankNumber ~= rNum or db.rankName ~= cleanName then
						db.rankNumber = rNum
						db.rankName = cleanName
						updated = true
					end
					gotRankName = true
					NS:Debug("Match rank: " .. rNum .. " - " .. cleanName)
				end
			end
		end

		if matchedPts and owner then
			NoteOwner(owner, ownerName)
		end
	end

	local gCount = 0
	local pgCount = 0
	for i = 1, scanCount do
		local norm = scanNorms[i]
		local owner = scanOwners[i]
		local ownerName = scanOwnerNames[i]
		local lowFold = string.lower(FoldLatin(norm))
		foldedAll[i] = lowFold

		if owner then
			local parts = groupParts[owner]
			if not parts then
				parts = {}
				groupParts[owner] = parts
				groupOwner[owner] = owner
				groupOwnerName[owner] = ownerName
				gCount = gCount + 1
				groupOrder[gCount] = owner
			end
			parts[#parts + 1] = lowFold

			local parent = SafeGetParent(owner)
			if parent and parent ~= _G.UIParent then
				local pParts = pGroupParts[parent]
				if not pParts then
					pParts = {}
					pGroupParts[parent] = pParts
					pGroupOwner[parent] = owner
					pGroupOwnerName[parent] = ownerName
					pgCount = pgCount + 1
					pGroupOrder[pgCount] = parent
				end
				pParts[#pParts + 1] = lowFold
			end
		end

		TryMatchText(lowFold, norm, owner, ownerName)
	end

	-- Agrupa textos divididos en multiples FontStrings dentro del mismo frame
	if not (gotTotal and gotRankPts and gotCapInc and gotR14) then
		for i = 1, gCount do
			local owner = groupOrder[i]
			local parts = groupParts[owner]
			if #parts > 1 then
				TryMatchText(table.concat(parts, " "), nil, groupOwner[owner], groupOwnerName[owner])
			end
		end
	end

	-- Agrupa textos divididos entre frames hermanos (label en un child, valor en otro child)
	if not (gotTotal and gotRankPts and gotCapInc and gotR14) then
		for i = 1, pgCount do
			local parent = pGroupOrder[i]
			local parts = pGroupParts[parent]
			if #parts > 1 then
				TryMatchText(table.concat(parts, " "), nil, pGroupOwner[parent], pGroupOwnerName[parent])
			end
		end
	end

	if not (gotTotal and gotRankPts and gotCapInc and gotR14) and scanCount > 1 then
		TryMatchText(table.concat(foldedAll, " ", 1, scanCount), nil, nil, nil)
	end

	-- Respaldo seguro para cualquier idioma en ventana PvP abierta (requiere pista PvP clara)
	if (not gotTotal or not gotRankPts) and scanCount > 0 then
		local joined = table.concat(foldedAll, " ", 1, scanCount)
		local hasPvPClue = string.find(joined, "24750", 1, true)
			or string.find(joined, "rank", 1, true)
			or string.find(joined, "rango", 1, true)
			or string.find(joined, "ranque", 1, true)
			or string.find(joined, "rang", 1, true)
			or string.find(joined, "grado", 1, true)
			or string.find(joined, "ранг", 1, true)
			or string.find(joined, "계급", 1, true)
			or string.find(joined, "军阶", 1, true)
			or string.find(joined, "軍階", 1, true)
		if hasPvPClue then
			for i = 1, scanCount do
				local norm = scanNorms[i]
				local lowLine = foldedAll[i] or ""
				local isRankPtsLine = string.find(lowLine, "puntos de rango", 1, true)
					or string.find(lowLine, "rank points", 1, true)
					or string.find(lowLine, "pontos de ranque", 1, true)
					or string.find(lowLine, "pontos de classificacao", 1, true)
					or string.find(lowLine, "rangpunkte", 1, true)
					or string.find(lowLine, "points de rang", 1, true)
					or string.find(lowLine, "punti grado", 1, true)
					or string.find(lowLine, "очки ранга", 1, true)
					or string.find(norm, "계급 점수", 1, true)
					or string.find(norm, "军阶点数", 1, true)
					or string.find(norm, "軍階點數", 1, true)
				local owner = scanOwners[i]
				local inPvPRoot = owner and (not IsOwnAddonFrame(owner)) and (IsDescendantOf(owner, _G.PVPRankFrame) or IsDescendantOf(owner, _G.PVPFrame) or IsDescendantOf(owner, _G.HonorFrame) or IsDescendantOf(owner, _G.PVPParentFrame))
				if inPvPRoot then
					local aStr, bStr = string.match(norm, "(%d[%d%., ]*)%s*/%s*(%d[%d%., ]*)")
					local aVal = aStr and NS.ParseNumber(aStr)
					local bVal = bStr and NS.ParseNumber(bStr)
					if aVal and bVal and aVal <= bVal then
						if not gotTotal and not isRankPtsLine and bVal >= 2700 and bVal <= 30000
							and (not NS.IsValidWeeklyCapCandidate or NS:IsValidWeeklyCapCandidate(bVal, math.max(aVal, db.totalPoints or 0), matchedRankMax or db.rankMax)) then
							if db.totalPoints ~= aVal or db.weeklyCap ~= bVal then
								db.totalPoints = aVal
								db.weeklyCap = bVal
								updated = true
							end
							if aVal > 0 and NS.RecordConfirmedServerTotal and NS:RecordConfirmedServerTotal(aVal, "ui") then
								updated = true
							end
							gotTotal = true
							NoteOwner(owner, scanOwnerNames[i])
						elseif not gotRankPts and bVal >= 200 and bVal <= 6000 and bVal < (db.weeklyCap or 8400) then
							if db.rankCurrent ~= aVal or db.rankMax ~= bVal then
								db.rankCurrent = aVal
								db.rankMax = bVal
								updated = true
							end
							matchedRankMax = bVal
							gotRankPts = true
							NoteOwner(owner, scanOwnerNames[i])
						end
					end
				end
			end
		end
	end

	if NS.SanitizeWeeklyCap and NS:SanitizeWeeklyCap(db, "scan") then
		updated = true
	end

	if matchedRankMax and matchedRankMax > 0 then
		db.lastRankScanAt = (time and time()) or db.lastRankScanAt or 0
		if (db.rankNumber or 0) > 0 then
			db.rankMaxByRank = db.rankMaxByRank or {}
			db.rankMaxByRank[db.rankNumber] = matchedRankMax
			db.rankMaxRank = db.rankNumber
			db.rankMaxVerified = true
		end
		if not gotTotal and (db.rankNumber or 0) > 0 and NS.GetRankCumStart then
			local estTot = NS:GetRankCumStart(db.rankNumber) + math.max(0, tonumber(db.rankCurrent) or 0)
			local floorPts = NS:GetRankCumStart(db.rankNumber)
			if estTot > (db.totalPoints or 0) or (db.totalPoints or 0) < floorPts then
				db.totalPoints = estTot
				updated = true
			end
		end
	elseif gotTotal and not gotRankPts and NS.SyncRankFromTotalPoints then
		if NS:SyncRankFromTotalPoints(false) then
			updated = true
		end
	end

	if gotTotal or gotRankPts then
		db.lastScanAt = (time and time()) or db.lastScanAt or 0
	end

	return gotTotal, gotRankPts, updated
end

-- Escaneo sin closures ni tablas por frame mediante varargs directos de pcall
local function HandleRegionsPcall(frame, fname, ok, ...)
	if not ok then return end
	local n = select("#", ...)
	for i = 1, n do
		local region = select(i, ...)
		local txt = SafeGetText(region)
		if txt then
			local norm = NormalizeText(txt)
			if norm ~= "" then
				scanCount = scanCount + 1
				scanNorms[scanCount] = norm
				scanRaws[scanCount] = txt
				scanOwners[scanCount] = frame
				scanOwnerNames[scanCount] = fname
			end
		end
	end
end

local CollectFrameTree

local function HandleChildrenPcall(ok, ...)
	if not ok then return end
	local n = select("#", ...)
	for i = 1, n do
		local child = select(i, ...)
		if SafeIsShown(child) then
			CollectFrameTree(child)
		end
	end
end

local function CollectFrameRegions(frame)
	if not frame or seenFrames[frame] then return end
	seenFrames[frame] = true
	if IsOwnAddonFrame(frame) then return end
	if not SafeIsShown(frame) then return end

	if frame.GetRegions then
		HandleRegionsPcall(frame, SafeGetName(frame), pcall(frame.GetRegions, frame))
	end
end

CollectFrameTree = function(root)
	if not root or IsOwnAddonFrame(root) then return end
	CollectFrameRegions(root)
	if root.GetChildren then
		HandleChildrenPcall(pcall(root.GetChildren, root))
	end
end

local function CollectKnownPvPRoots()
	for i = 1, #PVP_ROOT_NAMES do
		local f = _G[PVP_ROOT_NAMES[i]]
		if SafeIsShown(f) then
			CollectFrameTree(f)
		end
	end
	if cachedFrameObj and SafeIsShown(cachedFrameObj) then
		CollectFrameTree(cachedFrameObj)
	end
end

local function EnumerateAllVisibleFrames()
	if not EnumerateFrames then return end
	local frame = EnumerateFrames()
	while frame do
		if SafeIsShown(frame) and not IsOwnAddonFrame(frame) then
			CollectFrameRegions(frame)
		end
		frame = EnumerateFrames(frame)
	end
end

function NS:ScanPvPUI(forceFull)
	local db = self:EnsureDB()
	self:DetectHolidayBonusBG()
	local apiChanged = self:TrySyncFromCurrencyAPI(true)
	local mfChanged, mfActive = self:TrySyncFromMajorFactionAPI(true)
	if mfChanged then
		apiChanged = true
	end
	if not mfActive and self:TrySyncFromReputationAPI(true) then
		apiChanged = true
	end

	ResetScanBuffers()
	CollectKnownPvPRoots()
	local gotTotal, gotRankPts, changed = ExtractFromStrings(db)

	if gotTotal and (gotRankPts or mfActive) and not forceFull then
		if mfActive then self:TrySyncFromMajorFactionAPI(true) end
		ResetScanBuffers()
		if (changed or apiChanged) and self.RefreshUI then self:RefreshUI() end
		return true
	end

	-- Solo usar EnumerateFrames cuando falta alguno de los datos clave o al solicitar escaneo completo
	-- y el panel PvP está realmente visible: recorrer toda la UI al abrir el personaje congela el juego
	local panelVisible = IsPvPPanelVisible()
	local allowAutoFull = panelVisible and autoFullScanAttempts < 2
	if forceFull or ((not gotTotal or (not gotRankPts and not mfActive)) and allowAutoFull) or (not gotRankPts and not mfActive and not db.rankMaxVerified and panelVisible and autoFullScanAttempts < 3) then
		autoFullScanAttempts = autoFullScanAttempts + 1
		ResetScanBuffers()
		EnumerateAllVisibleFrames()
		local fullTotal, fullRank, fullChanged = ExtractFromStrings(db)
		gotTotal = gotTotal or fullTotal
		gotRankPts = gotRankPts or fullRank
		changed = changed or fullChanged
		if fullTotal and (fullRank or mfActive) then
			autoFullScanAttempts = 2
		end
	end

	if mfActive and self:TrySyncFromMajorFactionAPI(true) then
		apiChanged = true
	end

	if db.debug and scanCount > 0 then
		for i = 1, scanCount do
			local low = string.lower(FoldLatin(scanNorms[i]))
			if string.find(low, "rango", 1, true) or string.find(low, "rank", 1, true)
				or string.find(low, "semana", 1, true) or string.find(low, "weekly", 1, true) then
				self:Debug(string.format("[%s] %s", tostring(scanOwnerNames[i] or "?"), scanNorms[i]))
			end
		end
	end

	ResetScanBuffers()
	local hasPoints = (gotTotal or gotRankPts or mfActive)
	if (changed or apiChanged or hasPoints) and self.RefreshUI then
		self:RefreshUI()
	end
	return hasPoints or apiChanged
end

function NS:RunFullSync(printOk, printNone)
	local db = self:EnsureDB()
	local L = self.L
	self:SyncCharacterPvPStats(true)
	self:ScanWeeklyPvPQuests(true)
	local ok = self:ScanPvPUI(true)
	if self.ValidateDB then self:ValidateDB(db) end
	if not ok and self.RefreshUI then
		self:RefreshUI()
	end
	if ok and printOk then
		NS.Print(string.format("%s R%d (%s/%s) | Total %s/%s (+%s cap)",
			L.SCAN_OK, db.rankNumber or 0,
			NS.FormatNumber(db.rankCurrent or 0), NS.FormatNumber(db.rankMax or 0),
			NS.FormatNumber(db.totalPoints or 0), NS.FormatNumber(db.weeklyCap or 0),
			NS.FormatNumber(db.weeklyCapIncrease or 0)))
	elseif not ok and printNone then
		NS.Print(L.SCAN_NONE)
	end
	return ok
end

function NS:DumpPvPUI()
	local db = self:EnsureDB()
	self.Print(string.format("Dump PvP: R%d (%d/%d | maxRank=%d | ver=%s) | Total %d/%d",
		db.rankNumber or 0, db.rankCurrent or 0, db.rankMax or 0, db.rankMaxRank or 0,
		tostring(db.rankMaxVerified), db.totalPoints or 0, db.weeklyCap or 0))
	if self.GetMajorFactionRankInfo then
		local mfLvl, mfEarned, mfNeed = self:GetMajorFactionRankInfo()
		local mfTitle = mfLvl and self.GetLocalizedRankTitle and self:GetLocalizedRankTitle(mfLvl) or "?"
		self.Print(string.format("  MajorFaction %d: level=%s earned=%s need=%s title=%s",
			self.RANK_FACTION_ID or 2800, tostring(mfLvl), tostring(mfEarned), tostring(mfNeed), tostring(mfTitle)))
	end
	if db.rankCurrencyID then
		self.Print(string.format("  CurrencyID cache: %d | Total %d/%d", db.rankCurrencyID, db.totalPoints or 0, db.weeklyCap or 0))
	end
	local fid = self.RANK_FACTION_ID or 2800
	if _G.C_GossipInfo and type(_G.C_GossipInfo.GetFriendshipReputation) == "function" then
		local okF, finfo = pcall(_G.C_GossipInfo.GetFriendshipReputation, fid)
		if okF and self.IsPlain(finfo) and type(finfo) == "table" and finfo.standing then
			self.Print(string.format("  Faction %d (Friend): standing=%s | min=%s | next=%s",
				fid, tostring(finfo.standing), tostring(finfo.reactionThreshold), tostring(finfo.nextThreshold)))
		end
	end
	if _G.C_Reputation and type(_G.C_Reputation.GetFactionDataByID) == "function" then
		local okR, rdata = pcall(_G.C_Reputation.GetFactionDataByID, fid)
		if okR and self.IsPlain(rdata) and type(rdata) == "table" and rdata.currentStanding ~= nil then
			self.Print(string.format("  Faction %d (Rep): currentStanding=%s | thresh=%s | next=%s",
				fid, tostring(rdata.currentStanding), tostring(rdata.currentReactionThreshold), tostring(rdata.nextThreshold)))
		end
	elseif type(_G.GetFactionInfoByID) == "function" then
		local okG, fName, _, _, _, _, barVal = pcall(_G.GetFactionInfoByID, fid)
		if okG and self.IsPlain(barVal) and barVal ~= nil then
			self.Print(string.format("  Faction %d (Legacy): %s = %s", fid, tostring(fName), tostring(barVal)))
		end
	end
	if self.GetOfficialRankNumber then
		local offR = self:GetOfficialRankNumber()
		local pct = (type(_G.GetPVPRankProgress) == "function") and select(2, pcall(_G.GetPVPRankProgress)) or nil
		self.Print(string.format("  UnitPVPRank: R%s | Progress: %s", tostring(offR or 0), tostring(pct or "?")))
	end

	ResetScanBuffers()
	CollectKnownPvPRoots()
	if scanCount == 0 then
		EnumerateAllVisibleFrames()
	end

	self.Print(string.format("Textos visibles analizados (%d):", scanCount))
	local shown = 0
	for i = 1, scanCount do
		local low = string.lower(FoldLatin(scanNorms[i]))
		if string.find(low, "rango", 1, true) or string.find(low, "rank", 1, true)
			or string.find(low, "progreso", 1, true) or string.find(low, "progress", 1, true)
			or string.find(low, "limite", 1, true) or string.find(low, "cap", 1, true)
			or string.find(low, "%d+%s*/%s*%d+") then
			shown = shown + 1
			if shown <= 25 then
				self.Print(string.format("  [%s] %s", tostring(scanOwnerNames[i] or "?"), scanNorms[i]))
				if scanRaws[i] and string.find(scanRaws[i], "|", 1, true) then
					self.Print("    raw: " .. string.gsub(scanRaws[i], "|", "||"))
				end
			end
		end
	end
	ResetScanBuffers()
end

function NS:ScheduleScan(delaySec, includeFollowUp)
	local d = math.max(0.05, tonumber(delaySec) or 0.15)
	if pendingDelay == nil or d < pendingDelay then
		pendingDelay = d
	end
	if includeFollowUp then
		followUpDelay = math.max(followUpDelay or 0, 0.70)
	end
	scanFrame:Show()
end

local eventFrame = CreateFrame("Frame")
SafeRegisterEvent(eventFrame, "CHAT_MSG_SYSTEM")
SafeRegisterEvent(eventFrame, "CHAT_MSG_COMBAT_HONOR_GAIN")
SafeRegisterEvent(eventFrame, "CHAT_MSG_CURRENCY")
SafeRegisterEvent(eventFrame, "CHAT_MSG_COMBAT_FACTION_CHANGE")
SafeRegisterEvent(eventFrame, "CURRENCY_DISPLAY_UPDATE")
SafeRegisterEvent(eventFrame, "PLAYER_PVP_KILLS_CHANGED")
SafeRegisterEvent(eventFrame, "PLAYER_PVP_RANK_CHANGED")
SafeRegisterEvent(eventFrame, "PVP_RATED_STATS_UPDATE")
SafeRegisterEvent(eventFrame, "HONOR_XP_UPDATE")
SafeRegisterEvent(eventFrame, "UPDATE_BATTLEFIELD_SCORE")
SafeRegisterEvent(eventFrame, "HONOR_CURRENCY_UPDATE")
SafeRegisterEvent(eventFrame, "QUEST_LOG_UPDATE")
SafeRegisterEvent(eventFrame, "QUEST_ACCEPTED")
SafeRegisterEvent(eventFrame, "QUEST_REMOVED")
SafeRegisterEvent(eventFrame, "QUEST_TURNED_IN")
SafeRegisterEvent(eventFrame, "QUEST_DETAIL")
SafeRegisterEvent(eventFrame, "QUEST_PROGRESS")
SafeRegisterEvent(eventFrame, "QUEST_COMPLETE")
SafeRegisterEvent(eventFrame, "ADDON_LOADED")
SafeRegisterEvent(eventFrame, "UPDATE_FACTION")
SafeRegisterEvent(eventFrame, "MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
SafeRegisterEvent(eventFrame, "MAJOR_FACTION_UNLOCKED")
SafeRegisterEvent(eventFrame, "PLAYER_ENTERING_WORLD")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
	if event == "CHAT_MSG_SYSTEM" or event == "CHAT_MSG_COMBAT_HONOR_GAIN" or event == "CHAT_MSG_CURRENCY" or event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
		if not NS.IsPlain(arg1) or type(arg1) ~= "string" then return end
		local pts = NS.ParseRankPointsFromText(arg1)
		if pts and pts > 0 then
			local now = (GetTime and GetTime()) or 0
			if pts == lastChatGainPts and (now - lastChatGainAt) <= 0.8 and lastChatGainEvent ~= event then
				return
			end
			lastChatGainPts = pts
			lastChatGainAt = now
			lastChatGainEvent = event
			autoFullScanAttempts = 0
			NS:AddChatPoints(pts)
			local anyUp = NS:SyncCharacterPvPStats(true) and true or false
			if NS:TrySyncFromCurrencyAPI(true) then anyUp = true end
			local mfChanged, mfActive = NS:TrySyncFromMajorFactionAPI(true)
			if mfChanged then anyUp = true end
			if not mfActive and NS:TrySyncFromReputationAPI(true) then
				anyUp = true
			end
			if anyUp and NS.RefreshUI then NS:RefreshUI() end
			if IsPvPFrameShown() then NS:ScheduleScan(0.2, true) end
		elseif NS.db and NS.db.debug then
			local norm = NormalizeText(arg1)
			local low = string.lower(FoldLatin(norm))
			if string.find(low, "rango", 1, true) or string.find(low, "rank", 1, true) or string.find(low, "rang", 1, true) then
				NS:Debug(event .. ": " .. norm)
			end
		end
	elseif event == "CURRENCY_DISPLAY_UPDATE" then
		autoFullScanAttempts = 0
		local anyUp = NS:TrySyncFromCurrencyAPI(true)
		local mfChanged, mfActive = NS:TrySyncFromMajorFactionAPI(true)
		if mfChanged then anyUp = true end
		if not mfActive and NS:TrySyncFromReputationAPI(true) then anyUp = true end
		if anyUp and NS.RefreshUI then NS:RefreshUI() end
		if IsPvPFrameShown() then NS:ScheduleScan(0.2, false) end
	elseif event == "PLAYER_PVP_KILLS_CHANGED" or event == "PLAYER_PVP_RANK_CHANGED" or event == "PVP_RATED_STATS_UPDATE" or event == "HONOR_XP_UPDATE" or event == "UPDATE_BATTLEFIELD_SCORE" or event == "HONOR_CURRENCY_UPDATE" then
		if event == "PLAYER_PVP_RANK_CHANGED" or event == "UPDATE_BATTLEFIELD_SCORE" then
			autoFullScanAttempts = 0
		end
		local anyUp, mfActive = NS:SyncCharacterPvPStats(true)
		if NS:TrySyncFromCurrencyAPI(true) then anyUp = true end
		if not mfActive and NS:TrySyncFromReputationAPI(true) then anyUp = true end
		if anyUp and NS.RefreshUI then NS:RefreshUI() end
		if IsPvPFrameShown() then NS:ScheduleScan(0.2, true) end
	elseif event == "UPDATE_FACTION" or event == "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" or event == "MAJOR_FACTION_UNLOCKED" then
		NS:TrySyncFromMajorFactionAPI()
	elseif event == "PLAYER_ENTERING_WORLD" then
		NS:DetectHolidayBonusBG()
		NS:TrySyncFromMajorFactionAPI(true)
		NS:TrySyncFromCurrencyAPI(true)
		NS:SyncCharacterPvPStats(true)
		NS:ScanWeeklyPvPQuests(true)
		if NS.RefreshUI then NS:RefreshUI() end
	elseif event == "ADDON_LOADED" then
		if arg1 == "Blizzard_PVPUI" or arg1 == "Blizzard_HonorFrame" then
			HookKnownPvPRoots()
			NS:ScheduleScan(0.20, true)
		end
	elseif event == "QUEST_DETAIL" or event == "QUEST_PROGRESS" or event == "QUEST_COMPLETE" then
		NS:InspectOpenQuestRewards()
	elseif event == "QUEST_TURNED_IN" then
		autoFullScanAttempts = 0
		local qid = NS.IsPlain(arg1) and tonumber(arg1) or nil
		local now = (GetTime and GetTime()) or 0
		if qid and qid > 0 then
			local db = NS:EnsureDB()
			local matchedTitle, matchedPts, matchedVer = nil, nil, false
			if db.knownWeeklyQuests and db.knownWeeklyQuests[qid] then
				matchedTitle, matchedPts, matchedVer = NS.GetKnownQuestMeta(db.knownWeeklyQuests[qid])
				if matchedTitle == "" then matchedTitle = nil end
			end
			if not matchedTitle and recentActiveQuests[qid] then
				local rq = recentActiveQuests[qid]
				matchedTitle = rq.title
				matchedPts = rq.pts
				matchedVer = rq.verified and true or false
			end
			if not matchedTitle and db.oneTimeCompletedQuests and db.oneTimeCompletedQuests[qid] then
				local oq = db.oneTimeCompletedQuests[qid]
				matchedTitle = oq.title
				matchedPts = oq.pts
			end
			if not matchedTitle then
				for i = 1, #(db.activeWeeklyList or {}) do
					local q = db.activeWeeklyList[i]
					if q.id == qid then
						matchedTitle = q.title
						matchedPts = q.pts
						matchedVer = q.verified and true or false
						break
					end
				end
			end
			NS.lastTurnedInQuest = { id = qid, title = matchedTitle, pts = matchedPts, verified = matchedVer, at = now }
			if matchedTitle then
				if db.oneTimeCompletedQuests then
					db.oneTimeCompletedQuests[qid] = nil
				end
				NS:RecordWeeklyQuestTurnIn(qid, matchedTitle, matchedPts, matchedVer, true)
			end
		end
		NS:ScanWeeklyPvPQuests(true)
		local _, mfActive = NS:TrySyncFromMajorFactionAPI(true)
		NS:TrySyncFromCurrencyAPI(true)
		if not mfActive then NS:TrySyncFromReputationAPI(true) end
		if NS.RefreshUI then NS:RefreshUI() end
		if IsPvPFrameShown() then NS:ScheduleScan(0.3, true) end
	elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
		NS:ScanWeeklyPvPQuests()
	end
end)

function NS:InitScanner()
	if self.scannerInitialized then return end
	self.scannerInitialized = true

	self:DetectHolidayBonusBG()
	self:TrySyncFromMajorFactionAPI(true)
	self:SyncCharacterPvPStats(true)
	self:TrySyncFromCurrencyAPI(true)
	self:TrySyncFromReputationAPI(true)
	self:ScanWeeklyPvPQuests(true)
	HookKnownPvPRoots()

	if type(_G.TogglePVPFrame) == "function" then
		hooksecurefunc("TogglePVPFrame", function() NS:ScheduleScan(0.15, true) end)
	end
	if type(_G.TogglePVPUI) == "function" then
		hooksecurefunc("TogglePVPUI", function() NS:ScheduleScan(0.15, true) end)
	end
	if type(_G.ToggleHonorFrame) == "function" then
		hooksecurefunc("ToggleHonorFrame", function() NS:ScheduleScan(0.15, true) end)
	end
	if type(_G.PVPFrame_ToggleFrame) == "function" then
		hooksecurefunc("PVPFrame_ToggleFrame", function() NS:ScheduleScan(0.15, true) end)
	end
	if type(_G.ToggleCharacter) == "function" then
		hooksecurefunc("ToggleCharacter", function() NS:ScheduleScan(0.20, true) end)
	end
	if type(_G.PVEFrame_ToggleFrame) == "function" then
		hooksecurefunc("PVEFrame_ToggleFrame", function() NS:ScheduleScan(0.20, true) end)
	end
	if type(_G.CharacterFrameTab_OnClick) == "function" then
		hooksecurefunc("CharacterFrameTab_OnClick", function() NS:ScheduleScan(0.15, true) end)
	end
	if type(_G.PanelTemplates_SetTab) == "function" then
		hooksecurefunc("PanelTemplates_SetTab", function(f)
			if f == _G.CharacterFrame or f == _G.PVPRankFrame or f == _G.PVPFrame or f == _G.PVPParentFrame then
				NS:ScheduleScan(0.15, true)
			end
		end)
	end
	if type(_G.hooksecurefunc) == "function" and type(_G.QuestInfo_Display) == "function" then
		pcall(_G.hooksecurefunc, "QuestInfo_Display", function() NS:InspectOpenQuestRewards() end)
	end

	-- OnUpdate solo corre mientras hay un escaneo pendiente; en reposo se oculta (0 CPU / 0 B/s)
	scanFrame:SetScript("OnUpdate", function(_, elapsed)
		if pendingDelay ~= nil then
			pendingDelay = pendingDelay - elapsed
			if pendingDelay <= 0 then
				pendingDelay = nil
				HookKnownPvPRoots()
				NS:SyncCharacterPvPStats(true)
				NS:ScanWeeklyPvPQuests(true)
				NS:ScanPvPUI(false)
			end
		end
		if followUpDelay ~= nil then
			followUpDelay = followUpDelay - elapsed
			if followUpDelay <= 0 then
				followUpDelay = nil
				HookKnownPvPRoots()
				NS:SyncCharacterPvPStats(true)
				NS:ScanPvPUI(false)
			end
		end
		if pendingDelay == nil and followUpDelay == nil then
			scanFrame:Hide()
		end
	end)
end
