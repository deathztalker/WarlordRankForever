# Changelog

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
