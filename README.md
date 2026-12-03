<p align="center">
  <img src="Media/Icon.png" width="128" height="128" alt="WarlordRank Forever Icon" />
</p>

# WarlordRank Forever

![Version](https://img.shields.io/badge/version-4.9.2-cc2222)
![Interface](https://img.shields.io/badge/WoW_Forever-16001%20%7C%2030300-f2b705)
![Languages](https://img.shields.io/badge/languages-7-2ea44f)
![License](https://img.shields.io/badge/license-MIT-blue)

**WarlordRank Forever** is a lightweight, zero-dependency PvP Rank 14 tracker designed for **World of Warcraft Forever** (and classic honor-cap progression servers). It embeds cleanly inside Blizzard's Player vs. Player window, provides a modern 3-tab dashboard, tracks career Honorable Kills (HKs), samples real queue & BG durations, dynamically detects real Rank Point rewards per PvP quest (`500p`, `750p`, `1000p`, `1500p`, etc.), uses the exact 14-rank progression table (`24,750` total), integrates with the Addon Compartment, and speaks **7 languages** natively.

> *[Leer en Español más abajo / Spanish documentation below](#español)*

---

## Features (English)

- **Native In-PvP Embedding:** Adds two sleek cards at the bottom of Blizzard's PvP frame showing:
  - **Left card:** Clickable header title revealing the **14-Rank Progression Roadmap**, live animated progress bars with glow sparks and golden pending-quest bonus projection for **Next Rank**, **Weekly Cap**, and **Rank 14 Goal**, weekly quest status, interactive WR/Queue/BG summary, and **Lifetime / Today / Weekly HKs** + **Highest Rank**.
  - **Right card:** Live BG/Queue timer dot with interactive hover telemetry, current session (`W-L`, `+pts`), persistent **Today & This Week BG summaries**, points/hour pace, Lifetime/Today/Yesterday/Weekly HK breakdown, weekly cap increase (`+1800/wk`), and quick buttons (`Norm/Bonus` with Right-click auto-restore, `Panel >`, `Sync`).
- **Modern 3-Tab Dashboard (`/wr`):**
  1. **Overview:** Interactive **14-Rank Progression Roadmap** on the rank emblem (with **Rank-Up!** & **Weekly Cap Reached!** chat + flash celebrations), live queue/BG pill with persistent daily/weekly BG summaries & pop pulse alert, `Next Rank` / `Weekly Cap` / `Rank 14` Lerp bars with golden quest-bonus overlay & pace-to-cap check, automatic weekly quest point detection (`500p`, `750p`, `1000p+`), interactive 2x2 KPI grid, Career HK bar, and clickable ETA projections (`BGs`, `Hours`, `Days`).
  2. **History & Career:** Full career HK summary (`Lifetime`, `Today`, `Yesterday`, `This Week`, `Last Week`, `Highest Rank`, `Total BGs`, `PvP Playtime`) with accurate daily/weekly rollovers, scrollable & **clickable Map Breakdown** (tracks active Bonus BG, bonus match count, and filters Recent Matches on click with a one-click `[x] Filter` clear chip), scrollable **Recent Matches** (Right-click to toggle Normal `100/25` vs. Bonus `150/35`, `Shift+Right-click` individual deletion, full **Clear History**, and gold bonus accents), plus chat summary sharing.
  3. **Settings:** Automatic Weekly Bonus BG & split-payout (`+100/+50` win, `+25/+10` loss) detection alongside Normal (`100/25`) vs. Bonus (`150/35`), independent per-metric `Auto` / `Man` overrides (Winrate, Queue, Match, Hours/day) with `0.5m` / `0.5h` steps, mouse-wheel & `Shift+Click` fast adjust, clickable manual quest points (`500/750/1000`), **Live Simulation Preview**, In-PvP Embed toggle, Minimap Icon toggle, and live **Language switcher**.
- **7-Language Support (Live Switch + Multilingual Auto-Sync):**
  - **English** (`enUS`/`enGB`), **Español** (`esES`/`esMX`), **Português** (`ptBR`), **Deutsch** (`deDE`), **Français** (`frFR`), **Русский** (`ruRU`), **简体中文** (`zhCN`).
  - Automatically follows your game client locale (`Auto`) or switches instantly without `/reload`.
- **Standalone Draggable Minimap Icon:** Class-colored rank crest icon with color-coded queue/pop/weekly status dot and zero external libraries (`LibDBIcon` not required).
- **Custom Brand Icon & Zero-Churn Performance:** Features a custom high-craft Warlord Rank 14 icon (`Media/Icon.tga` / `Media/Icon.png`), reusable scan buffers, idle-hidden `OnUpdate` frames, and `pcall` + secret-value guards compatible with modern WoW 12.0+ / Forever engine (`16001`) and 3.3.5a (`30300`).

---

## Slash Commands

| Command | Description |
| :--- | :--- |
| `/wr` / `/r14` / `/warlord` | Toggle the 3-tab dashboard |
| `/wr ranks` | Print the exact WoW Forever Rank 1–14 point table (`24,750` total) |
| `/wr scan` | Force scan PvP window, `C_CurrencyInfo`, Faction `2800`, HK stats & PvP quests |
| `/wr lang <auto\|en\|es\|pt\|de\|fr\|ru\|zh>` | Switch UI language live |
| `/wr embed` | Toggle native in-PvP frame integration |
| `/wr minimap` | Show / hide the minimap button |
| `/wr dock` / `/wr float` | Dock alongside PvP window or switch to movable floating mode |
| `/wr share [bg\|party\|raid\|guild]` | Share PvP summary in chat |
| `/wr status` | Print current rank, R14 %, HKs, and reset countdown |
| `/wr weekly [reset]` | Print weekly PvP quest completion status (or `reset` quest registry) |
| `/wr auto` | Restore 100% automatic tracking mode |
| `/wr about` | Display author & character credits |

---

## WoW Forever Rank Progression Table

| Rank | Points Required | Cumulative Total | Earliest Week |
| :---: | :---: | :---: | :---: |
| R1 | 750 | 750 | Week 1 |
| R2 | 900 | 1,650 | Week 1 |
| R3 | 1,050 | 2,700 | Week 1 |
| R4 | 1,200 | 3,900 | Week 2 |
| R5 | 1,350 | 5,250 | Week 2 |
| R6 | 1,500 | 6,750 | Week 3 |
| R7 | 1,650 | 8,400 | Week 4 |
| R8 | 1,800 | 10,200 | Week 5 |
| R9 | 1,950 | 12,150 | Week 6 |
| R10 | 2,100 | 14,250 | Week 7 |
| R11 | 2,350 | 16,600 | Week 7 |
| R12 | 2,500 | 19,100 | Week 8 |
| R13 | 2,650 | 21,750 | Week 9 |
| R14 | 3,000 | **24,750** | Week 10 |

---

## Installation

1. Download the latest release ZIP from CurseForge or GitHub Releases.
2. Extract the `WarlordRank` folder into your WoW `Interface/AddOns/` directory so the path is `.../Interface/AddOns/WarlordRank/WarlordRank.toc`.
3. Launch the game or run `/reload`.

---

<a name="español"></a>
## Español

**WarlordRank Forever** es un addon ligero (sin librerías externas) para rastrear tu subida a **Rango 14 PvP en World of Warcraft Forever**. Se integra directamente dentro de la ventana oficial de **Jugador contra Jugador**, incluye un panel moderno en 3 pestañas, muestra tus **Muertes con Honor (HK) Totales** y de carrera, mide tiempos reales de cola/BG, usa la tabla exacta de 14 rangos (`24,750` pts), detecta dinámicamente los puntos reales de cada misión JcJ (`500p`, `750p`, `1000p`, `1500p`, etc.) y funciona en **7 idiomas**.

### Características principales
- **Integrado en Jugador contra Jugador:**
  - **Tarjeta izquierda:** Título interactivo con **Hoja de ruta de 14 Rangos**, barras animadas con destellos y segmento dorado de misiones pendientes en **Siguiente Rango**, **Cap Semanal** y **Meta Rango 14**, resumen interactivo de winrate y cola/BG, y **HK Totales / Hoy / Semana** + **Máximo Rango**.
  - **Tarjeta derecha:** Estado y cronómetro en vivo con tooltip interactivo, sesión actual, ritmo (`pts/h`), desglose de **HK Totales / Hoy / Ayer / Semana**, aumento semanal del cap y botones rápidos (`Norm/Bono` con clic derecho para restaurar auto, `Panel >`, `Sync`).
- **Panel Completo en 3 Pestañas (`/wr`):** Resumen con hoja de ruta de 14 rangos, resumen diario/semanal persistente de BGs, alertas visuales al subir de rango o alcanzar el cap semanal, proyección interactiva en BGs/horas/días y ritmo necesario pre-reset; Historial con tarjeta de carrera PvP + **Rendimiento por Mapa** interactivo (detecta BG con bono, cuenta partidas con bono y filtra **Últimas Partidas** al hacer clic con botón `[x]` para limpiar filtro) y partidas desplazables con rueda del ratón (`Clic der` alterna Normal/Bono, `Shift+Clic der` borra una partida); y Ajustes con auto-detección de **BG con Bono Semanal** (incluidos pagos divididos), controles independientes `Auto`/`Man`, rueda del ratón, **vista previa de simulación en vivo** y selector de idioma.
- **Multidioma real (7 idiomas):** Español, English, Português, Deutsch, Français, Русский y 简体中文.

---

## Author & Credits / Autor y Créditos

- **Author:** **John Matias Ortiz Peñailillo**
- **BattleTag:** `Deathztalker#1444`
- **Dedicated In-Game Character:** **Augustø Pynøchet** *(Level 60 Shaman)*
- **Repository:** [github.com/deathztalker/WarlordRank](https://github.com/deathztalker/WarlordRank)
- **License:** [MIT License](LICENSE)
