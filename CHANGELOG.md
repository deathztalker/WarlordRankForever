# Changelog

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
