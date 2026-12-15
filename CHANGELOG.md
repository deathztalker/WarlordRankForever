# Changelog

## v5.6.0
- **Deep Data Validation & Auto-Mode Reliability (`Core.lua`, `UI.lua`):**
  - Extended `NS:ValidateDB` to sanitize inner entries of `db.history`, `db.queueSamples`, `db.dailyPlaySec`, and `db.observedMapBonus` (removing non-finite/`NaN`/`inf` or corrupt entries, enforcing bounds, and trimming oversized logs cleanly without recursion).
  - Fixed Settings' Quests stepper (`qPlus`, `qMinus`, `qAutoBtn`, `questSubBtn`, and mouse-wheel) so switching from `Auto` to `Manual` seeds `db.pendingQuests` from the live detected quest count instead of jumping to a stale manual value.
  - Extended same-week `observedMapBonus` persistence from 48h to 96h to cover full 4-day Friday–Monday Call-to-Arms bonus weekends cleanly, and updated `NS:RestoreAutoMode()` to refresh holiday/observed bonus BG detection and reset stale manual bonus toggles automatically.
- **Overview & History Visual Polish (`UI.lua`):**
  - Added semantic cached border highlighting on Overview's Weekly Quests card (`ui.weeklyCard` / `_weeklyBorderState`: gold when ready to turn in, warm amber when unpicked, emerald when completed, cyan in manual mode).
  - Added subtle `1px` hairline row dividers inside Overview's ETA projection card (`estBox`) and upgraded History **Map Breakdown** winrate bars to use metallic horizontal gradients via `SetBarFillGradient`.

## v5.5.1
- **Hotfix — Login `EnsureDB`/`ValidateDB` Stack Overflow (`Core.lua`):**
  - Fixed an infinite recursion on addon initialization where `NS:EnsureDB()` called `self:ValidateDB(self.db)` before setting `dbInitialized = true` while `NS:ValidateDB` invoked `self:GetExpectedRankMax()` (which called `self:EnsureDB()`). `ValidateDB` now reads `db.rankMaxByRank` / `RANK_TABLE` directly without re-entering `EnsureDB()`, and `EnsureDB()` sets `dbInitialized = true` before invoking `ValidateDB()`.

## v5.5.0
- **Full Field Validation & Edge-Case Hardening (`Core.lua`, `Scanner.lua`):**
  - Added comprehensive field-by-field SavedVariables validation (`NS:ValidateDB` + `FiniteNum`) invoked on load/initialization and manual `/wr scan` syncs to clamp out-of-range metrics, reject corrupt types/`NaN`/`inf`, normalize HK floor invariants, and validate rank/cap boundaries cleanly.
  - Hardened `NS.ParseNumber` against French/Russian UTF-8 non-breaking spaces (`\194\160`, `\226\128\175`), hardened `NS.Clamp`, `NS.FormatNumber`, and `NS.FormatCompact` against non-finite inputs, and ensured `RecordMatch` marks `entry.sessionCredited` accurately when already at Weekly Cap so delayed server/chat reconciliation cannot inflate `session.pts`.
  - Symmetrized `Scanner.lua:ParseRankPointsFromText` reverse-order number matching across all 10 official WoW languages (adding reverse patterns for `ptBR`, `deDE`, `frFR`, and `ruRU`).
- **Smart Viewport Tooltips & Visual Craft (`UI.lua`, `EmbedPvP.lua`):**
  - Added viewport-aware `GetSmartAnchor()` positioning across tooltips so right-side hovers automatically flip left near the screen edge instead of clipping off-screen.
  - Reset button label depression on `OnHide` in `MakeFlatButton`, highlighted active dashboard tabs with a warm gold border, framed Map Breakdown winrate bars with crisp `1px` borders, and added balanced bottom mirror trims (`leftBotTrim`, `rightBotTrim`) on Blizzard PvP embed cards.

## v5.4.0
- **Visual Craft & Milestone Overhaul (`UI.lua`, `EmbedPvP.lua`):**
  - Added dynamic milestone bar borders (`SetBarBorderColor`) and Rank Crest halo states (`_crestGlowMode`): Weekly Cap bars and the crest glow emerald (`(100% · OK)`) upon reaching cap, and Rank 14 / Rank Progress bars + crest shift to regal gold (`(100% · MAX)`) upon reaching Rank 14.
  - Harmonized progress bar sparks with each bar's active gradient tint, added crisp quartile progress notches (`25% / 50% / 75%`) to the **Weekly Cap** bar, surfaced the **Season Week (`W#/10`)** directly on the Overview Cap bar label, and gave Bonus-active KPI cards a warm golden border (`kpiMode`).
  - Added live queue/BG border glow (`lastFrameBorderMode`) when the dashboard is collapsed, balanced `1px` bottom accent trims (`botAccent`, `botTrim`) on the dashboard & milestone toast banner, crimson hover highlight on the close button (`closeBtn`), and chat summary confirmation when clicking the header `[S]` Sync button.
- **Unified Formatting & Pre-Rollover Safeguard (`Core.lua`, `Locale.lua`, `UI.lua`, `EmbedPvP.lua`):**
  - Standardized `NS.FormatNumber()` across all remaining number displays across all 10 languages: `CAP_INC_SHORT` (`+4,450/wk`), `EST_FOOT_CAP_FMT`, `TT_NET_FMT`, `RANK_TABLE_ROW` (`/wr ranks`), and `ui.hkBadge` (`+HK today`).
  - Added pre-rollover `SanitizeWeeklyCap(db, "pre-rollover")` inside `Core.lua:CheckWeeklyRollover` before advancing seasonal caps.

## v5.3.0
- **Visual Settings Scale Button & Live Simulation Tooltip (`UI.lua`, `Core.lua`, `Locale.lua`):**
  - Added a dedicated **Scale** control (`ui.scaleBtn`) next to Language & Alerts in **Settings** (`Left-click` cycles presets `80%–130%`, `Shift+Click` reverses, mouse-wheel fine-adjusts in `5%` increments `75%–135%`, and `Right-click` resets `100%`; `/wr scale` also refreshes the button live).
  - Added an interactive hover tooltip to Settings' **Live Simulation Preview** box (`simBox`) showing Season Week (`W#/10`) and color-coded daily **Cap Pace Needed (`Xh/d`)**.
- **Accuracy, Sync & History Edge-Case Fixes (`Core.lua`, `Scanner.lua`, `UI.lua`, `EmbedPvP.lua`):**
  - Fixed **capped Battleground session inflation** in `Core.lua:RecordMatch` so playing BGs while already at Weekly Cap / R14 credits only the actual un-capped headroom (`earnedSessionPts`) to `session.pts`.
  - Eliminated stale History filters/scroll offsets after clearing History (`rawTotal == 0`) or deleting the last match of a filtered map, fixed `ShowMatchTooltip` scroll hint threshold (`#filteredMatchIndices > 5`), and made `SortMapKeysByTotal` deterministic (`total -> ptsSum -> name`).
  - Synced `TrySyncFromMajorFactionAPI(true)` alongside `QUEST_TURNED_IN` (`Scanner.lua`), eliminated redundant double `RefreshUI()` during quest turn-in scans, skipped redundant `TrySyncFromReputationAPI` when `mfActive == true`, and standardized `NS.FormatNumber()` across session status lines (`UI.lua` + `EmbedPvP.lua`), weekly quest point badges/tooltips, quest settings tooltips, and `RunFullSync` chat output.
  - Updated all 10 official WoW languages with `100%` (`281/281`) key parity.

## v5.2.0
- **Quest Scanner CPU & Memory Optimization (`Scanner.lua`, `Core.lua`):**
  - Added an O(1) fast path in `ExtractQuestRankReward` for already-verified PvP weekly quests and a 180-second negative session cache (`nonPvPQuestRetryAt`) for non-PvP quests so periodic scans no longer probe unrelated quest log entries via tooltip hyperlinks every 10 seconds.
  - Replaced per-call reputation API table allocations with zero-allocation `CheckRepListForRank()` checks, cleared caches on `/wr weekly reset` (`ClearQuestScanCaches`), and eliminated redundant double `RefreshUI()` calls when quest turn-ins overlap chat reward parsing.
- **Animation Lifecycle & Number Formatting Polish (`UI.lua`):**
  - Fixed `OnFrameShown()` so live queue/BG status pulses (`statusPulse`) and ready-weekly pulses (`weeklyPulse`) resume reliably upon reopening the frame, and guarded `UpdateBarQuestPreview` pulse playback with `widget:IsVisible()` so hidden bars never start background animations.
  - Standardized `NS.FormatNumber()` across `ShowRankRoadmapTooltip`, `ShowTooltip`, `ShowProgressTooltip`, `ShowHKTooltip`, and `ShowStatusTooltip`, added `SanitizeWeeklyCap` inside the 14-Rank Roadmap tooltip, and surfaced Season Week (`W#/10`) + Today BG record inside `ShowTooltip`.
- **UI Scaling, Clickable Status Pill & Live Alert Preview (`Core.lua`, `UI.lua`, `Locale.lua`):**
  - Added `/wr scale <0.75-1.35|reset>` (`db.uiScale`) with `NS:ApplyWindowScale()` for clean scaling on ultrawide, 4K, or compact displays.
  - Made the Overview `statusPill` interactive (`Left-click` opens History, `Right-click` resets current session) and added Right-click + `/wr sound test` live preview for the Milestone Toast Banner & audio cue (`NS:PreviewMilestoneAlert()`).
  - Updated all 10 official WoW languages with `100%` (`277/277`) key and format-specifier parity.

## v5.1.0
- **Capped-BG Safety, Rank 14 Max Status & Raid-Aware Sharing (`Core.lua`, `BattlegroundTracker.lua`, `UI.lua`):**
  - Prevented speculative Battleground match credits from pushing `db.totalPoints` above a verified `weeklyCap` (clamping auto-credit cleanly to remaining cap headroom) and ensured `SanitizeWeeklyCap` runs before printing match results in `FinishActiveMatch`.
  - Displayed clean `R14 <Title> (MAX)` formatting in `ShareSummary` and `/wr status` at Rank 14 instead of `0/0`, and routed `Shift+Click` Share & `/wr share party` to `RAID` automatically when in a raid group.
- **Floating Milestone Toast Banner & Sound Alerts (`UI.lua`, `Core.lua`, `EmbedPvP.lua`, `Locale.lua`):**
  - Added a sleek, non-interactive **Milestone Toast Banner (`WarlordRankToast`)** with class/gold/emerald framing and fade animations on live **Rank Up!** and **Weekly Cap Reached!**, plus subtle audio alerts on Rank Up, Weekly Cap, and BG Queue Pop (`PlayAlertSound`).
  - Added a **Weekly Cap flash celebration** inside the Blizzard PvP embed (`TriggerEmbedCapCelebration`) and a new **Alerts ON/OFF** toggle button in Settings (plus `/wr sound`).
- **History Filter Polish (`UI.lua`, `Locale.lua`):**
  - Added localized hover tooltips to all History outcome filter pills (`All`, `W`, `L`, `B+`), combined map+outcome tooltips on the clear chip, a dedicated `NO_FILTER_MATCHES` empty-filter message, and Italian weekly quest title shortening (`Settimana -> sett.`).
  - Expanded all 10 official WoW languages cleanly (`273/273` key parity).

## v5.0.0
- **Ironclad Weekly Cap Validation & Auto-Heal (`Core.lua`, `Scanner.lua`):**
  - Fixed a high-rank bug (observed at Rank 9+) where single-rank bar totals (such as `2,100` rank points) or fallback UI scans could overwrite `db.weeklyCap`, displaying impossible caps like `12,150 / 2,100`.
  - Added `NS.SEASON_CAP_BY_INC`, `NS:GetSeasonWeekForCap()`, `NS:IsValidWeeklyCapCandidate()`, `NS:SetValidatedWeeklyCap()`, and `NS:SanitizeWeeklyCap()` across `EnsureDB`, `ComputeStats`, `CheckWeeklyRollover`, `TrySyncFromCurrencyAPI`, `TryMatchText`, and the fallback scanner (`isRankPtsLine` guard).
  - Existing corrupted caps heal automatically on login/reload/scan using official weekly cap increases (`+4,450 -> 16,600`, etc.) and season progression thresholds; added `/wr cap [value]` command for manual verification/override.
- **10 Official WoW Client Languages (`Locale.lua`, `Scanner.lua`, `Core.lua`, `BattlegroundTracker.lua`, `WarlordRank.toc`):**
  - Expanded localization coverage from 7 to **10 full languages** with `268/268` parity by adding **Italiano (`itIT`)**, **한국어 (`koKR`)**, and **繁體中文 (`zhTW`)**, including full PvP UI/chat/quest scanner patterns and Alterac Valley exclusions.
- **v5.0.0 Visual & UX Overhaul (`UI.lua`, `EmbedPvP.lua`, `Locale.lua`):**
  - Added instant History outcome filter pills (`All` / `W` / `L` / `B+`) combinable with Map Breakdown filtering, `[x]` clear button, and a luxury `statsCardTopTrim` on History's career card.
  - Added **Season Week (`W#/10`)**, **Cap Max Rank (`R#`)**, and **Next Week Cap** inside the Weekly Cap bar tooltip, embed reset header, and a golden Weekly Cap boundary divider inside the **14-Rank Progression Roadmap**.
  - Added persistent **Today BG record fallback** in the status line when the in-memory session is `0-0` after `/reload`, Right-click Auto restore + scroll-wheel language cycling (`TT_LANG_SCROLL_HINT`), and clickable Live Simulation Preview in Settings.

## v4.9.3
- **Fixed `Shift+Click` Rank Table Printing & Shared Helper (`Core.lua`, `EmbedPvP.lua`, `UI.lua`):**
  - Implemented `NS:PrintRankTable()` cleanly in `Core.lua` (fixing `Shift+Click` on `lTitleBtn` in `EmbedPvP.lua` and reusing it from `/wr ranks`, `crestFrame`, and progress bars).
- **Consistent Formatted Point Counters & Interactive Progress Bars (`UI.lua`, `EmbedPvP.lua`):**
  - Applied `NS.FormatNumber()` across all progress bars (`SetBarWithText`, `EmbedPvP`), progress tooltips (`ShowProgressTooltip`), main tooltip (`ShowTooltip`), and minimap tooltip (`ShowMinimapTooltip`) for clean `10,200` / `24,750` readability.
  - Upgraded `ShowMinimapTooltip` with persistent **Today BG W-L (+pts)** and color-coded **Cap Pace Needed (`Xh/d`)**, and made progress bars clickable in both the dashboard (Settings) and PvP embed (Overview, or `Shift+Click` for rank table).
- **Zero-Churn Status Caching & Animation Lifecycle (`UI.lua`, `EmbedPvP.lua`):**
  - Added `lastStatusTextVal`, `lastSessionKey`, `lastEmbedStatusVal`, and `lastEmbedSessionKey` so unchanged idle ticks skip redundant `SetText`/`SetSolidColor` calls.
  - Automatically stops `questPreviewPulse`, `weeklyPulse`, `statusPulse`, and `rDotPulse` whenever the dashboard or Blizzard PvP embed is hidden, and resumes cleanly when shown.

## v4.9.2
- **Fixed PvP Embed Right Card Missing on First Open (`EmbedPvP.lua`, `UI.lua`):**
  - Fixed a race condition where Blizzard's PvP frame (`PVPRankFrame` / `CharacterFrame`) could fire `OnShow` before finishing its width expansion (`~338px -> ~590px`), leaving the PvP embed locked in compact mode (right card hidden until closing and reopening the PvP window).
  - Added `HookEmbedSize()` (`OnSizeChanged`), deferred next-frame layout checks (`ScheduleDeferredEmbedCheck()`), and lightweight `NS:CheckEmbedLayout()` synchronization inside `HookWatchTarget` and `dockMonitor` so the right PvP embed card automatically appears and adjusts as soon as the Blizzard drawer finishes expanding.

## v4.9.1
- **Persistent Today & This Week BG Grind Summaries (`Core.lua`, `UI.lua`):**
  - `ComputeStats()` now aggregates **Today** (`todayWins`, `todayLosses`, `todayPts`, `todayPlaySec`) and **This Week** (`weekWins`, `weekLosses`, `weekPts`) BG performance + points from saved timestamps in `db.history` during its existing single loop (zero per-match `date()` allocations).
  - Displayed inside both the Overview status pill tooltip (`ShowStatusTooltip`) and the Career HK tooltip (`ShowHKTooltip`) so daily and weekly BG records survive `/reload` and relogs.
- **Native 14-Rank Roadmap in Blizzard PvP Embed (`EmbedPvP.lua`, `UI.lua`):**
  - Exported `UI.ShowRankRoadmapTooltip(anchorFrame, anchorDir)` and made the `WarlordRank Forever` title header on the left PvP embed card interactive (`lTitleBtn`): hover previews the full color-coded 14-Rank Progression Roadmap directly inside Blizzard's PvP frame, Left-click opens the dashboard Overview, and `Shift+Click` prints the table in chat.
- **History Filter Clear Chip & Per-Map Bonus Counter (`UI.lua`, `Core.lua`, `Locale.lua`):**
  - Added `[x]` interactive clear chip (`matchCountBtn`) to the gold active map filter counter in History so players can clear `historyMapFilter` in one click.
  - Added per-map `bonusCnt` tracking and localized `TT_MAP_BONUS_CNT` across all 7 languages (`257/257` key parity) inside **Map Breakdown** tooltips.
- **Documentation Sync (`README.md`, `WarlordRank.toc`):**
  - Updated English and Spanish feature lists in `README.md` to cover `v4.8.x–v4.9.1` improvements cleanly.

## v4.9.0
- **Interactive 14-Rank Progression Roadmap (`UI.lua`, `Locale.lua`):**
  - Hovering the Rank Crest emblem in the header now reveals a color-coded **14-Rank Progression Roadmap (24,750 pts)** showing each rank's requirement, cumulative threshold, target week, completed ranks (`[OK]`), your current next target (`>` with exact remaining points), and ranks reachable inside your current Weekly Cap.
  - **Click** the Rank Crest to jump cleanly to Overview with a crest flash; **Shift+Click** it to print the full 14-rank table in chat.
- **Clickable Per-Map History Filter (`UI.lua`, `Locale.lua`):**
  - Clicking any battleground row in **Map Breakdown** filters **Recent Matches** to show only matches from that battleground (highlighting the selected map border in gold and displaying the active filter count), with zero extra table allocations (`filteredMatchIndices`). Clicking the same map again (or Right-clicking) clears the filter cleanly, and Right-click Bonus toggling / `Shift+Right-click` deleting remain mapped to the exact underlying match entry.
- **Login-Safe Milestone Celebrations (`Core.lua`, `UI.lua`, `Locale.lua`):**
  - Added `InitMilestoneBaseline()` & `CheckMilestones()` armed strictly after `PLAYER_LOGIN` and reset cleanly on `/wr set` & weekly rollovers: announces live **Rank Up!** and **Weekly Cap Reached!** milestones in chat with a golden crest or bar flash when the dashboard is visible.
  - Expanded localization coverage across all 7 languages (`256/256` key parity).

## v4.8.5
- **Hidden-Window Fast-Path & Event/Ticker Deduplication (`UI.lua`, `BattlegroundTracker.lua`, `Core.lua`):**
  - Added an early fast-path in `NS:RefreshUI()` when `WarlordRankFrame` is hidden: updates only minimap badge/toggle button (plus PvP Embed when open) without running full `ComputeStats()` or touching dashboard widgets while farming BGs.
  - Eliminated duplicate `RefreshUI()` / `UpdatePvPEmbedStatus()` calls in `RestoreAutoMode()`, `FinishActiveMatch()`, `BattlegroundTracker`'s `PLAYER_ENTERING_WORLD` handler, and `tickerFrame:OnUpdate`.
  - Hoisted `CalcGoal` outside `ComputeStats()` for zero per-call closure allocation, and clamped the R14 progress percentage in `ShareSummary()` to `0–100%`.
- **Visual & Interactive Polish (`UI.lua`):**
  - Added a bright `1px` gold landing cap marker (`questPreviewCap`) to the tip of the golden pending-quest bonus segment on Weekly Cap bars.
  - Made Overview projection/ETA rows (`Next Rank`, `Weekly Cap`, `Rank 14`) clickable to jump directly to Settings simulation, and added active `Bonus BG:` status to **Map Breakdown** row tooltips.

## v4.8.4
- **Unified Single-Pass Full Sync & Zero-Alloc Quest Scanning (`Scanner.lua`, `Core.lua`, `UI.lua`, `EmbedPvP.lua`):**
  - Added optional `silent` mode to `SyncCharacterPvPStats` & `ScanWeeklyPvPQuests` and introduced `NS:RunFullSync(printOk, printNone)`, consolidating all manual sync entry points (`/wr scan`, header `[S]`, Minimap right-click, Addon Compartment right-click, and EmbedPvP `Sync`) as well as login/quest events into a single unified UI refresh pass.
  - Replaced per-frame closures in `ScanFrameForRankPoints` with zero-allocation helpers `HandleRegionsForPts` and `HandleChildrenForPts`, added an early-exit in `InspectOpenQuestRewards` for quests with already verified point values, and added `NS.FoldLatin` accent folding to `NS.IsOneTimeSeasonalQuestTitle`.
- **Live Settings Tooltips, Crest Pulse Lifecycle & Visual Polish (`UI.lua`):**
  - **Settings** tooltips (`questRow` and all stat steppers) now refresh live while scrolling the mouse wheel or clicking `+/-`, `Auto/Man`, or quest point toggles.
  - Automatically pauses `crestPulse` when `WarlordRankFrame` is hidden (`OnHide`) and resumes it cleanly on `OnShow`.
  - Added dark contrast backing `factionDotBg` behind `crestFrame`'s `factionDot`, live state tinting on the header collapse button (`collapseBtn`) when collapsed (`confirm` gold / `active` coral / `queued` cyan), and clean `(0)` manual quest bonus formatting in Settings.

## v4.8.3
- **UI & Embed Refresh Deduplication + Animation/Texture Caching (`UI.lua`, `EmbedPvP.lua`):**
  - Passed precomputed stats from `RefreshUI()` directly into `RefreshPvPEmbed(st)` and eliminated redundant `RefreshUI()` / `RefreshPvPEmbed()` / `RaiseEmbedLevels()` chains in `UpdateDockLayout()`, `HookWatchTarget()`, `ToggleDashboard()`, `OpenHistoryTab()`, and weekly quest click handlers.
  - Added smart state caches for progress bar spark & quest-preview coordinates (`_sparkX`, `_qpX1`, `_qpW`), crest textures (`lastCrestRank`), minimap icon/angle (`lastMinimapRank`, `lastMinimapAngle`), embed frame levels (`lastEmbedBaseLvl`), and minimap badge pulse speed (`lastMinimapPulseSpeed`) so animations no longer stutter or re-anchor unnecessarily.
- **Visual Consistency & Quick Auto Mode in PvP Embed (`UI.lua`, `EmbedPvP.lua`):**
  - Added Right-click support (`RestoreAutoMode`) and active `Bonus BG:` info to the integrated PvP window's `Norm/Bono` quick button.
  - Added dark high-contrast halo backings to the Overview Career HK strip dot (`hkStripDotBg`) and EmbedPvP title dot (`lDotBg`), highlighted positive session points in gold on the Overview status pill, showed active `Bonus BG:` in both the main & minimap tooltips, and cleaned `(0)` formatting in Settings when manual quest bonus is `0`.

## v4.8.2
- **Split Bonus BG Reward Auto-Detection (`Core.lua`, `Scanner.lua`):**
  - Added native recognition and automatic combining for WoW Forever's split Bonus BG chat/server payouts: base `+100` + `+50` on Bonus Win (`+150p`), and base `+25` + `+10` on Bonus Loss (`+35p`), regardless of arrival order (before or after `RecordMatch`).
  - Added `NS:TryUpgradeRecentMatchBonus(extraPts, sourceTag)` + `lastBonusDetectedAt` guard (so the base `+100`/`+25` line right beside `+50`/`+10` does not flip Auto Bonus back to Normal) and `lastServerPtsRemaining` budget deduplication so split server updates and split chat lines never double-count total or session points.
  - Fixed `CHAT_MSG_*` handler in `Scanner.lua` reading the second return value (`mfActive`) of `TrySyncFromMajorFactionAPI(true)`.
- **Embed Layout/Locale Caching & Visual Bonus Polish (`EmbedPvP.lua`, `UI.lua`):**
  - Cached PvP embed layout geometry (`lastEmbedRefW`) and active locale (`lastEmbedLocale`) in `RefreshPvPEmbed()` to skip redundant `ClearAllPoints`/`SetWidth`/`ApplyEmbedLocale` calls on steady-state ticks.
  - Added a gold right-edge `bonusStripe` accent to the active Bonus BG in **Map Breakdown**, and gold glow dot/top accent tinting on the **Overview MODE** KPI card when Weekly Bonus mode is active.

## v4.8.1
- **Weekly Bonus BG Detection & History Reconciliation (`Core.lua`, `Scanner.lua`, `BattlegroundTracker.lua`):**
  - Added 4-layer Weekly Bonus BG detection and point attribution: (1) direct BG chat points tracking (`lastChatMatchPts`) before or after `RecordMatch`, (2) confirmed server point delta tracking (`RecordConfirmedServerTotal` / `OnServerPointsGain` / `ReconcileRecentMatchPoints`) across MajorFaction 2800, Currency, Reputation, and PvP UI scans, (3) Blizzard Holiday BG detection (`DetectHolidayBonusBG` via `C_PvP.GetHolidayBGInfo` / `GetHolidayBGInfo` / `GetBattlegroundInfo`), and (4) persistent per-map observed bonus memory (`db.observedMapBonus`) cleared automatically at weekly reset.
  - Pre-syncs Faction 2800 & Currency APIs in `FinishActiveMatch` right before `RecordMatch` so alternating or bonus battlegrounds (e.g. WSG Bonus `+150p`/`+35p` even in Manual mode) log accurate points in History and chat output.
  - Added `NS:ToggleMatchBonusAt(idx)` (plain **Right-click** on any row in Recent Matches) to manually flip Normal/Bonus points retroactively and teach per-map bonus memory.
- **Reputation Chat Parser Guard & Single-Pass Event Refresh (`Scanner.lua`):**
  - Updated `IsRankPointsCurrencyName` to match the live localized Faction 2800 name (`GetRankFactionName`) and restricted generic reputation-gain regexes in `ParseRankPointsFromText` to Rank Points / Faction 2800 messages only (eliminating false positives from WSG/AB battleground faction reputation in PT/DE/FR/RU/ZH clients).
  - Deduplicated back-to-back `RefreshUI()` calls in `Scanner.lua` event handlers (`CHAT_MSG_*`, `CURRENCY_DISPLAY_UPDATE`, `PLAYER_PVP_*`, `PLAYER_ENTERING_WORLD`, `QUEST_TURNED_IN`).
- **Visual, Layout & Localization Polish (`Locale.lua`, `UI.lua`, `EmbedPvP.lua`):**
  - Added gold right-edge `bonusStripe`, gold `+150p`/`+35p` highlights in Recent Matches, gold map-name highlighting & Mode tooltip `Bonus BG:` line for the active bonus BG, alternating zebra shading on Map Breakdown rows, hoisted `SortMapKeysByTotal` comparator, wider `autoBadge` (`64px`) & History career stat labels (`60%`), removed awkward `-0p` manual quest formatting (`0p`), and highlighted positive session points in EmbedPvP.
  - Added 3 localized strings (`TT_MATCH_TOGGLE_BONUS`, `TT_BONUS_BG_LABEL`, `MATCH_BONUS_TOGGLED_FMT`) across all 7 languages (`249/249` key parity).

## v4.8.0
- **Eliminated Floating + Embed `0.65s` Refresh Loop & Tab-Gated `RefreshUI()` (`UI.lua`):**
  - Fixed a state mismatch between `EnsurePvPToggleButton` and `UpdateDockLayout` where floating mode + PvP Embed caused `UpdateDockLayout` and `RefreshPvPEmbed` to fire every `0.65s` even when nothing changed.
  - Switched `dockMonitor` to adaptive intervals (`0.45s` while PvP is open, `1.25s` idle) and throttled global `WatchPvPFrames()` scans, gated `RefreshUI()` body updates strictly to the currently active/visible tab (`overview`, `history`, or `settings`), and hoisted `SetBarWithText` & `StyleAutoPill` out of `RefreshUI()` for zero per-refresh closure allocation.
  - Stopped stuttering restarts on `weeklyPulse` when already playing.
- **High-Craft Visual Upgrades (`UI.lua`, `EmbedPvP.lua`):**
  - Added a gentle breathing gold pulse animation (`questPreviewPulse`) to the pending-quest bonus segment on Weekly Cap bars.
  - Added dark high-contrast halo shadow backings behind all status dots (Overview pill, Minimap dotBg, and EmbedPvP dot), subtle alternating zebra tinting on **Recent Matches** rows, RPG corner trims on Settings' live simulation card, and semantic color-coding on Overview KPI cards (`Winrate`, `Pace`, `Mode`).

## v4.7.3
- **Single-Pass UI Refresh Deduplication (`Scanner.lua`):**
  - Added an optional `silent` flag to `TrySyncFromMajorFactionAPI`, `TrySyncFromCurrencyAPI`, and `TrySyncFromReputationAPI` so composite calls inside `SyncCharacterPvPStats()` and `ScanPvPUI()` execute all API probes first and perform at most one unified `RefreshUI()` pass at the end instead of multiple back-to-back refreshes.
- **Documentation Sync (`README.md`, `WarlordRank.toc`, `CHANGELOG.md`):**
  - Updated `README.md` (English & Spanish) to reflect all `v4.5.0–v4.7.3` capabilities including living UI polish, per-quest 500p/750p/1000p+ detection, golden Quest-Bonus bar projection, scrollable History/Maps, single-match delete, and per-metric Settings simulation.

## v4.7.2
- **First-Match Bonus/Normal History Reconciliation (`Core.lua`):**
  - Updated `AddChatPoints` so when Weekly Bonus activates or ends and `RecordMatch` logs just ahead of `CHAT_MSG_COMBAT_FACTION_CHANGE`, the newly recorded match entry in `db.history` automatically reconciles `pts` (`+150p` / `+35p` vs `+100p` / `+25p`) and `bonus` flag as well as total points.
- **Glued Animated Quest-Bonus Bar Preview, Minimap Drag Guard & Quest Settings Polish (`UI.lua`):**
  - Linked `UpdateBarQuestPreview` directly to `barLerpFrame:OnUpdate` and `SetBarTarget` so the golden pending-quest segment smoothly follows the animated fill tip instead of detaching mid-lerp.
  - Widened `questSubBtn` (`56px`) so large bonuses (`-10000`) never truncate, added live completed/manual breakdown lines to `showQuestTip()`, and added an `OnHide` cleanup handler on `CreateMinimapButton` to prevent dangling `OnUpdate` drag handlers.

## v4.7.1
- **Golden Quest-Bonus Segment on Weekly Cap Bar (`UI.lua`, `EmbedPvP.lua`):**
  - Added a translucent golden projection segment (`SetBarQuestPreview`) onto the **Weekly Cap** progress bar (both in the Overview tab and in the embedded PvP frame) showing visually how much closer your pending weekly PvP quests (`-500p`, `-750p`, `-1000p`, etc.) bring you to cap.
- **Zero-Allocation UI Refresh Caching & Collapsed Live Status (`UI.lua`):**
  - Cached bar gradient colors (`_fillR`/`_fillG`/`_fillB`) in `SetBarFillGradient` and active tab styling state (`_tabActiveState`) in `RefreshUI` so repeated refreshes skip redundant gradient/color object allocations.
  - Added live Queue / Pop / Active BG status lines directly inside the main dashboard hover tooltip (`ShowTooltip`) when hovered while collapsed.
- **Countdown Polish, Complete UTF-8 Accent Folding & RU/ZH Rank Header Parsing (`Core.lua`, `Scanner.lua`):**
  - Polished `FormatResetCountdown` so sub-hour reset countdowns display cleanly (`24m` instead of `0h 24m`).
  - Completed uppercase Latin UTF-8 accent mappings in `ACCENT_MAP` and added Russian (`Ранг N - ...`) and Simplified Chinese (`军阶N - ...`) rank title parsing in `ExtractFromStrings`.

## v4.7.0
- **Exact Per-Quest Rank Point Detection (500p / 750p / 1000p+ & Custom Rewards) (`Scanner.lua`, `Core.lua`):**
  - Expanded `ExtractQuestRankReward` with multi-tier API & tooltip scanning (`GetQuestRewardCurrencies`, `GetQuestRewardReputations` on `C_QuestLog` & `C_QuestInfoSystem`, `C_QuestLog.GetQuestRewardSpells` spell tooltips/descriptions, reward item tooltips via `GetItemByID`, and adjacent-line quest hyperlink parsing `ParseTooltipDataForRankPts`) so quests granting **500p**, **750p**, **1000p**, or other custom amounts are identified per quest ID.
  - Prevented permanent negative caching on login (`questTooltipRetryAt` retries `0` results every 10s), added `ValidQuestPts` (`50..10000`), expanded `ScanRegionsForPts` to pair sibling numeric counters with rank-point labels, hooked `QuestInfo_Display` so clicking any quest in the Quest Log immediately verifies its exact points, and expanded multilingual reputation regex patterns (including feminine forms like `aumentada en`).
  - Enhanced `/wr weekly` to list every active and completed quest with its individual points (`+750p` verified vs `*` estimated), and added clickable manual quest value cycling (`500` / `750` / `1000`) directly inside Settings (`manualQuestPts`).
- **Accurate Daily/Weekly HK Rollovers & Fresh Cap Re-Scan (`Scanner.lua`, `Core.lua`):**
  - Removed stale two-days-ago `hkYesterdayTracked` carry-over when Blizzard's daily stats reset (`SyncCharacterPvPStats`), fixed `db.hkLastWeek` on weekly rollover so quieter weeks replace older higher values accurately, and reset auto-scan on weekly rollover (`ResetAutoScanFlag`).
- **Scrollable Map Breakdown, Single-Match Delete & Visual Polish (`UI.lua`, `EmbedPvP.lua`):**
  - Added mouse-wheel scrolling with `1-3 / N` indicator (`mapScroll`, `mapCount`) to **Map Breakdown** when playing more than 3 BGs.
  - Added `Shift+Right-click` single-match deletion (`NS:RemoveMatchAt`) on rows in **Recent Matches** with confirmation tooltip and chat feedback.
  - Fixed `UpdateBarSpark` initial `0`-width edge case (`rawW > 10`) and dynamic narrow-panel sizing for `emb.lStatsBtn` in `EmbedPvP`.

## v4.6.1
- **Post-Match Scoreboard Guard & Frozen Timer (`BattlegroundTracker.lua`):**
  - Fixed a subtle inaccuracy where sitting on the post-match BG scoreboard kept incrementing `dailyPlaySec` / active playtime, kept ticking the live match timer past match end, and kept firing `TICKER_WINNER` every second.
  - Added `HasUnrecordedActiveMatch()` and `finalMatchSec` so the timer freezes cleanly at the recorded match duration, active playtime stops immediately at match end, and idle scoreboard ticker checks are skipped.
- **Scrollable Match History & Per-Map Tooltips (`UI.lua`, `Core.lua`, `Locale.lua`):**
  - Added mouse-wheel scrolling across **Recent Matches** (`historyScroll`) with a live range indicator (`1-5 / N`) so every recorded match can be browsed directly in the History tab.
  - Extended `NS:ComputeStats()` per-map metrics (`avgQueueSec`, `avgPts`, `ptsSum`) and added rich hover tooltips (`ShowMapTooltip`) on every row in **Map Breakdown**.
- **Weekly Cap Pace Indicator, Minimap Polish & Interactive Controls (`UI.lua`, `EmbedPvP.lua`):**
  - Added dynamic `TT_CAP_PACE_NEED` (`h/day` needed before weekly reset, color-coded green/amber/red against your pace) inside the Weekly Cap tooltip.
  - Made Overview projection rows (`estRank`, `estCap`, `estR14`) and `kpiRate` interactive, added tooltips to `closeBtn` and `collapseBtn`, made the header status badge (`AUTO`/`MANUAL`) clickable (Left: Settings, Right: Restore 100% Auto) with a full active-source breakdown tooltip, showed `MAX (100%)` in the minimap tooltip at Rank 14, and added active/queued pulse speeds to `UpdateMinimapBadge`.
  - Fixed embedded `lWeekly` when `autoQuests` is in manual mode (`EMB_WEEKLY_PROG`), added interactive hover tooltips & click shortcuts on embedded telemetry (`rStatusBtn`) and averages (`lStatsBtn`), and cached `emb.buttons` in `RaiseEmbedLevels` for zero-allocation refreshes.

## v4.6.0
- **Settings & Time-Calculation Engine Overhaul (`Core.lua`, `UI.lua`, `EmbedPvP.lua`, `Locale.lua`):**
  - Added independent per-metric `Auto` / `Man` toggles (`autoWR`, `autoQueue`, `autoMatch`, `autoHours`) with backward-compatible `settingsSchemaVer = 1` migration: adjusting a single metric (such as **Winrate**) no longer discards real measured **Queue** or **Match** averages, and seeds the manual override from your current real average instead of jumping to stale defaults.
  - Added mouse-wheel scrolling and `Shift+Click` / `Shift+Scroll` fast stepping on all Settings steppers, plus `0.5m` precision on Queue time (`0`–`60m`) and `0.5h` precision on Hours/day (`0.5`–`24.0h`) with smart fractional minute formatting (`NS.FormatMin`).
  - Improved `realHoursPerDay` calculation to exclude short `< 15m` (`900s`) login/queue days when meaningful PvP sessions exist so brief logins no longer inflate multi-day ETA projections.
  - Added a live **Simulation Preview** card (`simBox`) inside the Settings panel displaying cycle time, points/BG, points/hour (`SIM_RATE_FMT`), Weekly Cap ETA, and Rank 14 Goal ETA updating instantaneously on every adjustment, plus full localized tooltips across all Settings buttons and steppers.
  - Localized `NS.FormatDays` (`DAY_SHORT`), localized day units in KPI / tooltip pace displays, made chat `LOADED` banner version dynamic (`v%s`), and updated `Locale.lua` across all 7 languages (`100%` key and format-specifier parity).

## v4.5.0
- **Living UX/UI Visual Polish Overhaul (`UI.lua`, `EmbedPvP.lua`):**
  - Added RPG gold corner bracket trims (`AddCornerAccents`) to the main dashboard, rank crest frame, projection card, Career HK summary card, and both embedded PvP cards, plus top class-to-gold trim gradients on the embedded cards.
  - Added an ambient breathing class halo (`crestHalo`) behind the rank badge and a golden rank-up/sync flash (`crestFlash`) when leveling up a PvP rank or syncing.
  - Upgraded all progress bars (both dashboard and embedded) with Warcraft's glowing additive casting-bar spark (`UI-CastingBar-Spark`) and an emerald/gold fill flash whenever points increase.
  - Added subtle additive hover highlights (`AttachHoverHighlight`) across all interactive cards, KPI tiles (with colored KPI dot accents), map breakdown rows, match history rows, progress bars, and embedded buttons, plus tactile press feedback on flat buttons.
  - Extended the live queue/BG dot breathing animations across all active states (`Confirm` fast gold, `In BG` combat crimson, `Queued` calm cyan) in both the dashboard pill and the embedded PvP card, added smooth fade-in transitions when switching tabs, and added emerald/crimson left accent stripes on match history rows (`WIN` / `LOSS`).

## v4.4.3
- **Clear Match History Button, Match Dates & Hover Tooltips (`UI.lua`, `Core.lua`, `Locale.lua`):**
  - Added a dedicated **Clear History** button (with safe confirmation dialog) alongside **Share** and **Reset Session** in the History tab, backed by `NS:ClearHistory()` (`/wr reset`) so you can clear match history, queue samples, and PvP playtime without touching your Rank, Rank Points, HKs, or Weekly Quests.
  - Added compact date/time display on every row in **Recent Matches** (`HH:MM` for today, `DD/MM` for earlier days) plus an interactive hover tooltip showing full date/time, reward mode (`Bonus`/`Norm`), real queue wait time, and match duration.
- **Preserved Real Queue Wait Times Across Multi-BG Slot Shifts (`BattlegroundTracker.lua`):**
  - Cached active queue wait durations by map name (`pendingQueueByMap`) so entering a BG while queued for multiple BGs preserves the true queue wait time instead of falling back to `00:00`.
- **Fixed `Today` HK Over-Counting & UI Label Truncations (`Scanner.lua`, `UI.lua`, `Locale.lua`):**
  - Updated `SyncCharacterPvPStats()` to trust Blizzard's live `GetPVPSessionStats()` directly for `Today` HKs and re-anchor `hkDayStartLifetime` automatically, preventing yesterday's kills from adding into `Today` while keeping `Yesterday`, `This Week`, and `Last Week` exact.
  - Widened header mode badge (`MANU...` -> `MANUAL`), shortened the weekly HK row label (`Wk / Prev:` / `Sem / Ant:`), and widened map stats columns so map durations (`22:07`) never clip.

## v4.4.2
- **Fixed Phantom BG Wins & Corrupted Match History (`BattlegroundTracker.lua`, `Core.lua`):**
  - Fixed a critical bug where `SafeBattlefieldWinner()` queried `C_PvP.GetActiveMatchWinner()` while a battleground was still in progress (without checking `C_PvP.IsMatchComplete()`), causing Horde matches to record instant phantom victories (`00:00–00:10`) upon zoning in and ignore real defeats.
  - Gated `C_PvP.GetActiveMatchWinner()` strictly behind `C_PvP.IsMatchComplete()` / `Enum.PvPMatchState.Complete`, used `PVP_MATCH_COMPLETE` `arg1` directly, preferred `GetBattlefieldArenaFaction()` (supporting mercenary/cross-faction BGs), and added a 60-second same-map anti-duplicate guard in `FinishActiveMatch()`.
  - Added `< 5s` queue-sample glitch filtering in `AddQueueSample()` and automatic one-time `historySchemaVer = 2` cleanup in `EnsureDB()` to purge corrupted `< 120s` phantom entries and `< 5s` queue glitches on load.

## v4.4.1
- **Accurate Daily (`Today` / `Yesterday`) & Weekly (`This Week` / `Last Week`) HK Tracking (`Core.lua`, `Scanner.lua`):**
  - Replaced blind reliance on WoW Forever's zeroed `GetPVPThisWeekStats()` / `GetPVPLastWeekStats()` and volatile `GetPVPYesterdayStats()` with persistent baseline tracking anchored to live `hkLifetime` (`hkDayStartLifetime`, `hkYesterdayTracked`, `hkWeekStartLifetime`, `hkLastWeekTracked`).
  - Added `GetDailyResetInfo()` and `CheckDailyHKRollover()` so `Today`, `Yesterday`, `This Week`, and `Last Week` Honorable Kills roll over accurately across daily and Tuesday resets and are never overwritten back to `0`.
- **Bulletproof Weekly Clock & Race-Free Quest Turn-In (`Core.lua`, `Scanner.lua`):**
  - Fixed a `weekKey` branch mismatch in `GetWeeklyResetInfo()` that could trigger false weekly resets (`5 -> 4 -> 5`) on reload/login, and removed the premature rollover call from `ADDON_LOADED`.
  - Replaced blind `weekKey` comparison in `CheckWeeklyRollover()` with persistent `weekResetAt` timestamp validation.
  - Updated `ScanWeeklyPvPQuests()` and `EnsureDB()` migration (`weeklySchemaVer = 3`) with `recentActiveQuests` caching so active or newly turned-in *Field of Honor* quests are never mistakenly archived when `QUEST_REMOVED` fires before `QUEST_TURNED_IN`.

## v4.4.0
- **Weekly vs. One-Time / Catch-Up Quest Separation (*Field of Honor*) (`Core.lua`, `Scanner.lua`, `UI.lua`):**
  - Fixed a bug where non-resetting seasonal catch-up quests (such as WoW Forever's *Field of Honor: Week 1..N*) caused `IsQuestFlaggedCompleted()` to return `true` immediately after Tuesday reset and falsely show `1/1 OK` (`Sem: 1/1 OK`).
  - Added dual classification: automatic title detection across all 7 languages (`IsOneTimeSeasonalQuestTitle`) + empirical post-reset verification (`prevWeekCompletedIDs` -> `oneTimeCompletedQuests`), plus one-time migration (`weeklySchemaVer = 2`) that heals stale `Sem: 1/1 OK` and `expectedWeeklies` on load.
  - Added archived one-time/catch-up section to the Weekly Quest tooltip and `/wr weekly reset` command to clear and re-scan the quest registry on demand.
- **Live Embedded PvP Ticker & `PVP_MATCH_COMPLETE` Support (`BattlegroundTracker.lua`, `EmbedPvP.lua`, `Core.lua`):**
  - Updated `BattlegroundTracker` `OnUpdate` ticker and `ProcessBattlefieldState()` so `EmbedPvP` updates live every second inside `PVPRankFrame` even when the 3-tab side dashboard (`NS.frame`) is closed (`IsEmbedShown()`).
  - Added `PVP_MATCH_COMPLETE` event registration (`pcall`-guarded) and `C_PvP.GetActiveMatchWinner()` fallback for match completion detection, and widened `RecordMatch` / `AddChatPoints` deduplication to 8 seconds.
- **7-Language Unit & UI Polish (`Locale.lua`, `UI.lua`, `EmbedPvP.lua`, `Scanner.lua`):**
  - Added localized `PTS_SHORT`, `PTS_UNIT`, `DAY_SHORT`, `WEEKLY_TT_ONETIME`, `WEEKLY_RESET_OK`, and `WEEKLY_CMD_ONETIME_FMT` across all 7 languages (`100%` key & printf-specifier parity), and fixed mixed unit suffixes in `ruRU` / `zhCN`.
  - Fixed multi-quest weekly banner title selection (picks the first `ready` quest when ready, or first non-ready quest when in progress) with multilingual week-prefix abbreviation.
  - Fixed stale `L` upvalue capture in `dockBtn`, hardened every remaining unguarded `GameTooltip` call in `UI.lua`, and rewrote `ScanFrameForRankPoints` with zero temporary table allocations (`select("#", ...)`).

## v4.3.4
- **Fixed `Máx R95` Highest Rank Decoding (`Core.lua`, `Scanner.lua`):**
  - Added `DecodePvPRankID()` using `Enum.PvPRanks.Rank_1` (`97` on WoW Forever, so `highRankID = 99` properly decodes to `(99 - 97) + 1 = 3` instead of `99 - 4 = 95`), with Classic fallback (`5..18`).
  - Automatically self-heals any previously saved `highestRankNumber > 14` or `rankNumber > 14` on load/sync so `R95` immediately corrects back to `R3`.

## v4.3.3
- **Fixed `Scanner.lua:HookPvPFrame` Lua Error & Added `PVPRankFrame` Native Support (`Scanner.lua`, `UI.lua`, `EmbedPvP.lua`):**
  - Fixed `attempt to call a nil value` inside `NS:HookPvPFrame` by moving its definition below `local function HookFrameOnce`.
  - Added WoW Forever's native `PVPRankFrame` directly into `PVP_ROOT_NAMES`, `PVP_WATCH_NAMES`, `ResolveEmbedFrames`, `FindPvPAnchor`, `ResolveToggleHost`, `ExtractFromStrings`, and `PanelTemplates_SetTab`.

## v4.3.2
- **Native WoW Forever `C_MajorFactions` PvP Rank API (`Core.lua`, `Scanner.lua`):**
  - Integrated `C_MajorFactions.GetMajorFactionProgressionInfo(2800)` (with `GetMajorFactionData` fallback) and `Enum.PvPRanks` (`GetLocalizedRankTitle`) — the native engine API used by WoW Forever `16001` for seasonal PvP Ranks — reading live `renownLevel`, `renownReputationEarned`, and `renownLevelThreshold` directly without even needing to open the PvP frame.
  - Added `NS:TrySyncFromMajorFactionAPI()`, registered `UPDATE_FACTION`, `MAJOR_FACTION_RENOWN_LEVEL_CHANGED`, `MAJOR_FACTION_UNLOCKED`, and `PLAYER_ENTERING_WORLD`, and guarded `TrySyncFromCurrencyAPI()` + `SyncCharacterPvPStats()` so legacy APIs or `-750` currency offsets can never override Major Faction `2800`.
  - Updated `/wr dump` to print live `MajorFaction 2800` level, earned points, threshold, and localized title.

## v4.3.1
- **Fixed Faction `2800` `-750` Offset & Official Rank Floor Self-Healing (`Core.lua`, `Scanner.lua`):**
  - Fixed a bug in `TrySyncFromReputationAPI()` where raw Faction `2800` (*Puntos de rango JcJ*) `standing` starts at Rank 1 (`0` instead of `750`, i.e., `totalPoints - 750`), which could temporarily pull a Rank 3+ character back down to Rank 2 (`330/1050` / `1980/8400` instead of `30/1200` / `2730/8400`). Reputation sync now uses threshold bounds (`standing - reactionThreshold` / `nextThreshold - reactionThreshold`) + `GetRankByRequiredPoints()` so derived points are always exact.
  - Added `GetRankCumStart()`, `GetRankByRequiredPoints()`, and `GetOfficialRankNumber()` (`UnitPVPRank("player")`), automatically self-healing `totalPoints` whenever saved points fall below the official rank floor (`2,700` at Rank 3, etc.).
- **Guaranteed Auto-Scan When Opening PvP (`EmbedPvP.lua`, `UI.lua`, `Scanner.lua`):**
  - Trigger `ScheduleScan(0.15, true)` whenever the embedded PvP view appears (`wasEmbedShown`) or `FindPvPAnchor()` opens—even when the 3-tab side panel (`db.shown == false`) is collapsed/closed.
  - Replaced single-shot `didAutoFullScanThisOpen` lock with `autoFullScanAttempts` and added hooks for `TogglePVPUI`, `ToggleHonorFrame`, `PVPFrame_ToggleFrame`, and `Blizzard_PVPUI` `ADDON_LOADED`.

## v4.3.0
- **Exact WoW Forever 14-Rank Progression Table (`24,750` Rank Points):**
  - Replaced the linear `750 + rank * 150` fallback (which summed to `24,150`) with the exact verified WoW Forever 14-rank table summing to **exact `24,750` points**, including the higher late-rank steps (`R10->R11 = 2,350`, `R11->R12 = 2,500`, `R12->R13 = 2,650`, `R13->R14 = 3,000`), cumulative milestones, and weekly season cap schedule (`SEASON_CAPS`).
  - Added `GetRankFromTotalPoints()` and `SyncRankFromTotalPoints()` so `rankNumber`, `rankCurrent`, and `rankMax` synchronize accurately from `totalPoints` (while live Blizzard PvP UI scans continue to take priority and cache per-rank requirements).
  - Added `/wr ranks` (and `/wr rangos`) to print the complete Rank 1–14 point table in chat with your current rank highlighted, plus next cumulative milestone & unlock week in the `Next Rank` tooltip.
- **Dynamic Per-Quest Rank Point Detection (`250p`, `500p`, `750p`, `1000p`, `1500p`, etc.):**
  - Removed the hardcoded `500p` reward assumption across `Core.lua`, `Scanner.lua`, `UI.lua`, `EmbedPvP.lua`, and `Locale.lua`.
  - Added 4-tier per-quest Rank Point extraction: quest log currency APIs (`C_QuestLog.GetQuestRewardCurrencies`, `C_QuestInfoSystem`, `GetQuestLogRewardCurrencyInfo`), reputation reward APIs (`C_QuestLog.GetQuestRewardReputations` for Faction `2800`), cached quest hyperlink tooltips (`C_TooltipInfo.GetHyperlink`), and live quest-giver / turn-in window inspection (`QUEST_DETAIL`, `QUEST_PROGRESS`, `QUEST_COMPLETE`) + chat reward learning.
  - Added `TrySyncFromReputationAPI()` for WoW Forever Faction ID `2800` (`Puntos de rango JcJ`) and `CHAT_MSG_COMBAT_FACTION_CHANGE` tracking with cross-event deduplication.

## v4.2.1
- **Official Rebrand: WarlordRank Forever:**
  - Updated addon title, panel headers, chat prefix, tooltips, and localized strings to **WarlordRank Forever** (while keeping the `WarlordRank/` folder, `WarlordRankDB` SavedVariables, and `/wr` commands 100% compatible).
  - Generated a custom **Forever Infinity (`∞`) Warlord Rank 14** emblem icon (`Media/Icon.png` `400x400` + `Media/Icon.tga` `128x128`) matching the WoW Forever addon family aesthetic.
  - Added native Blizzard **Addon Compartment** integration (`WarlordRank_OnAddonCompartmentClick`, `Enter`, `Leave`) for quick access from the minimap addon drawer.

## v4.2.0
- **Rank-Up Point Requirement Overhaul (`Core.lua`, `Scanner.lua`, `BattlegroundTracker.lua`):**
  - Excluded `NS.embedFrame` (`WarlordRankPvPEmbed`) and `NS.minimapBtn` via `IsOwnAddonFrame()` so the PvP UI scanner can never read its own stale embedded bars back.
  - Fixed `ScanPvPUI` early-exit bug: now continues scanning until **both** `totalPoints/weeklyCap` AND `rankCurrent/rankMax` are extracted (and allows full enumeration if `rankMax` is not yet verified for the current rank).
  - Replaced naive `rankCurrent % rankMax` wrapping with `AdvanceRankPoints()`, automatically propagating rank-ups, learning/caching per-rank point requirements (`rankMaxByRank`), and updating `rankMax` across `R0–R14` even before opening the Honor panel.
  - Synced `C_CurrencyInfo` total deltas into `AdvanceRankPoints()` and reset auto-scan guards immediately after rank changes, chat point rewards, quest turn-ins, and BG completions.
  - Enhanced `/wr dump` output with live rank cap verification diagnostics.
- **Custom WarlordRank Brand Icon (`Media/Icon.tga`, `Media/Icon.png`):**
  - Generated native WoW `128x128` 32-bit TGA texture (`## IconTexture: Interface\AddOns\WarlordRank\Media\Icon`, fallback crest & minimap icon) and `400x400` PNG emblem for CurseForge & GitHub.

## v4.1.0
- **Native Next Rank Bar in PvP Embed:** Added `Next Rank` progress bar directly above `Weekly Cap` and `Rank 14 Goal` inside Blizzard's Honor/PvP panel (`EmbedPvP.lua`).
- **Visible Total (Lifetime) HKs & PvP Career Stats:**
  - Header badge now displays `HK: Lifetime (+Today)`.
  - Embedded PvP cards now show Lifetime, Today, Yesterday, and Weekly HKs + Highest Rank achieved.
  - Added Career HK Strip in `Overview` tab and full 6-metric Career Stats Card in `History` tab (`GetPVPLifetimeStats`, `GetPVPYesterdayStats`, `GetPVPLastWeekStats`, `GetStatistic(588)` fallback).
- **Full 7-Language Localization (`Locale.lua`):** Live-switchable UI and multilingual auto-sync scanner supporting English (`enUS`/`enGB`), Spanish (`esES`/`esMX`), Portuguese (`ptBR`), German (`deDE`), French (`frFR`), Russian (`ruRU`), and Simplified Chinese (`zhCN`).
- **CurseForge & GitHub Release Polish:** Added MIT `LICENSE`, `.pkgmeta`, CurseForge metadata in `.toc`, bilingual `README.md`, `/wr about`, and code integrity hardening (`GameTooltip` nil guards, format argument fixes, 100% locale key parity).

## v4.0.0
- Redesigned modern 3-tab dashboard (`Overview`, `History`, `Settings`) using gradient cards, smooth `Lerp` progress bars, class-themed crest frame, and queue/match telemetry.
- Added native integration directly inside Blizzard's PvP frame (`EmbedPvP.lua`) with interactive `Norm/Bonus`, `Panel >`, and `Sync` buttons.
- Added `/wr embed`, `/wr share [bg|party]`, and Alterac Valley zero-point filtering.

## v3.2.0
- Fixed WoW 12.0/Forever named color escape parsing (`|cn...:`) in `NS.StripColors` for real `Progreso de rango total` / `Puntos de rango` auto-sync.
- Eliminated per-scan closures/tables and idle `OnUpdate` overhead.
- Added draggable standalone Minimap button (`/wr minimap`) with live pulse queue/weekly status badge.

## v3.0.0
- Initial automatic rank/cap scanner, weekly PvP quest tracker (`+500p`), real winrate & queue sample telemetry, and ETA calculator to Rank 14.
