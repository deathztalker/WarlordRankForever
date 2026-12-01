<p align="center">
  <img src="Media/Icon.png" width="128" height="128" alt="WarlordRank Forever Icon" />
</p>

# WarlordRank Forever

![Version](https://img.shields.io/badge/version-4.2.1-cc2222)
![Interface](https://img.shields.io/badge/WoW_Forever-16001%20%7C%2030300-f2b705)
![Languages](https://img.shields.io/badge/languages-7-2ea44f)
![License](https://img.shields.io/badge/license-MIT-blue)

**WarlordRank Forever** is a lightweight, zero-dependency PvP Rank 14 tracker designed for **World of Warcraft Forever** (and classic honor-cap progression servers). It embeds cleanly inside Blizzard's Player vs. Player window, provides a modern 3-tab dashboard, tracks career Honorable Kills (HKs), samples real queue & BG durations, detects weekly `+500p` PvP quests, integrates with the Addon Compartment, and speaks **7 languages** natively.

> *[Leer en Español más abajo / Spanish documentation below](#español)*

---

## Features (English)

- **Native In-PvP Embedding:** Adds two sleek cards at the bottom of Blizzard's PvP frame showing:
  - **Left card:** Live animated progress bars for **Next Rank**, **Weekly Cap**, and **Rank 14 Goal**, weekly quest status, winrate, queue/BG averages, and **Lifetime / Today / Weekly HKs** + **Highest Rank**.
  - **Right card:** Live BG/Queue timer dot, current session (`W-L`, `+pts`), points/hour pace, Lifetime/Today/Yesterday/Weekly HK breakdown, weekly cap increase (`+1650/wk`), and quick buttons (`Norm/Bonus`, `Panel >`, `Sync`).
- **Modern 3-Tab Dashboard (`/wr`):**
  1. **Overview:** Live queue/BG pill with pop pulse alert, `Next Rank` / `Weekly Cap` / `Rank 14` Lerp bars, weekly quest tracker (`+500p` auto-deduction), 2x2 KPI grid, Career HK bar, and ETA projection (`BGs`, `Hours`, `Days`).
  2. **History & Career:** Full career HK summary (`Lifetime`, `Today`, `Yesterday`, `This Week`, `Last Week`, `Highest Rank`, `Total BGs`, `PvP Playtime`), per-map winrate breakdown, recent matches, and chat summary sharing.
  3. **Settings:** Normal (`100/25`) vs. Weekly Bonus (`150/35`) auto-detection, Real vs. Manual overrides, In-PvP Embed toggle, Minimap Icon toggle, and live **Language switcher**.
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
| `/wr scan` | Force scan PvP window, `C_CurrencyInfo`, HK stats & weekly quests |
| `/wr lang <auto\|en\|es\|pt\|de\|fr\|ru\|zh>` | Switch UI language live |
| `/wr embed` | Toggle native in-PvP frame integration |
| `/wr minimap` | Show / hide the minimap button |
| `/wr dock` / `/wr float` | Dock alongside PvP window or switch to movable floating mode |
| `/wr share [bg\|party\|raid\|guild]` | Share PvP summary in chat |
| `/wr status` | Print current rank, R14 %, HKs, and reset countdown |
| `/wr weekly` | Print weekly PvP quest completion status |
| `/wr auto` | Restore 100% automatic tracking mode |
| `/wr about` | Display author & character credits |

---

## Installation

1. Download the latest release ZIP from CurseForge or GitHub Releases.
2. Extract the `WarlordRank` folder into your WoW `Interface/AddOns/` directory so the path is `.../Interface/AddOns/WarlordRank/WarlordRank.toc`.
3. Launch the game or run `/reload`.

---

<a name="español"></a>
## Español

**WarlordRank Forever** es un addon ligero (sin librerías externas) para rastrear tu subida a **Rango 14 PvP en World of Warcraft Forever**. Se integra directamente dentro de la ventana oficial de **Jugador contra Jugador**, incluye un panel moderno en 3 pestañas, muestra tus **Muertes con Honor (HK) Totales** y de carrera, mide tiempos reales de cola/BG, detecta misiones semanales PvP (`+500p`) y funciona en **7 idiomas**.

### Características principales
- **Integrado en Jugador contra Jugador:**
  - **Tarjeta izquierda:** Barras animadas de **Siguiente Rango**, **Cap Semanal** y **Meta Rango 14**, reinicio semanal, winrate, medias de cola/BG y **HK Totales / Hoy / Semana** + **Máximo Rango**.
  - **Tarjeta derecha:** Estado y cronómetro en vivo de cola o BG, sesión actual, ritmo (`pts/h`), desglose de **HK Totales / Hoy / Ayer / Semana**, aumento semanal del cap y botones rápidos (`Norm/Bono`, `Panel >`, `Sync`).
- **Panel Completo en 3 Pestañas (`/wr`):** Resumen con proyección en BGs/horas/días, Historial con tarjeta de carrera PvP + rendimiento por mapa, y Ajustes con selector de idioma en vivo.
- **Multidioma real (7 idiomas):** Español, English, Português, Deutsch, Français, Русский y 简体中文.

---

## Author & Credits / Autor y Créditos

- **Author:** **John Matias Ortiz Peñailillo**
- **BattleTag:** `Deathztalker#1444`
- **Dedicated In-Game Character:** **Augustø Pynøchet** *(Level 60 Shaman)*
- **Repository:** [github.com/deathztalker/WarlordRank](https://github.com/deathztalker/WarlordRank)
- **License:** [MIT License](LICENSE)
