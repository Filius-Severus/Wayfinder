<p align="center">
  <img src="assets/wayfinder_logo.png" alt="Wayfinder — Make it your way" width="520" />
</p>

<h3 align="center">100% Standalone In-Site Zone Leveling Guide for World of Warcraft: Forever</h3>

<p align="center">
  <img src="https://img.shields.io/badge/Version-1.0.0--beta-2ECC71?style=for-the-badge" alt="Version 1.0.0-beta" />
  <img src="https://img.shields.io/badge/WoW_Forever-Interface_16001-E0B450?style=for-the-badge" alt="WoW Forever 16001" />
  <img src="https://img.shields.io/badge/Dependencies-None-34D399?style=for-the-badge" alt="Zero Dependencies" />
  <img src="https://img.shields.io/badge/Languages-10_Built--in-F59E0B?style=for-the-badge" alt="10 Languages" />
  <img src="https://img.shields.io/badge/Price-100%25_Free-22C55E?style=for-the-badge" alt="100% Free" />
</p>

---

**Wayfinder** is a completely standalone, lightweight (~2.4 MB) **In-Site Zone Leveling Guide** built from scratch for **World of Warcraft: Forever**. Pick any zone you want to level in — Wayfinder dynamically routes every quest inside that zone with zero pointless cross-zone travel, curved terrain & road pathfinding, native 3D + HD arrow navigation, smart automation, and 8 artistic themes.

<p align="center">
  <img src="assets/wayfinder_promo_en.png" alt="Wayfinder Promotional Showcase" width="820" />
</p>

---

## Key Features

### In-Site Dynamic Questing Engine
- **Zero Cross-Zone Travel:** Stay in the zone you choose. Wayfinder routes hub accepts, turn-ins, field objectives, and *"While you're here"* shortcuts strictly inside your active zone.
- **Live Map Radar (`/wf`):** Ranks every leveling zone from most available quests to fewest, with glowing difficulty counters, active quest pills, and **My Continent First** sorting.
- **Smart Difficulty & Safety Filters:** Choose between **Green + Yellow**, **+ Orange (+4)**, or **Completionist (+Grey)**, toggle **Opt / Elites**, and keep **My-level mobs** enabled to avoid high-level spawn camps on multi-area quests.
- **Future-Proof Quest Discovery:** Automatically picks up newly added or patched Blizzard quests via live WoW APIs.

### Hybrid 3D Navigation & Embedded Atlas NavMesh
- **Built-in Atlas Terrain & Road Pathfinding:** Embedded lightweight navigation mesh across Eastern Kingdoms and Kalimdor — follows real roads, crosses bridges, and skirts cliffs and mountains without needing any external navmesh addon.
- **Blizzard 3D Waypoint + HD Directional Arrow:** Use Blizzard's native 3D floating diamond, Wayfinder's razor-sharp resizable HD arrow (`60%–200%`), or both together.
- **4 Live Minimap Route Styles:** Switch instantly between **Chevrons »**, **Laser Line**, **Crystals**, and **Tactical —** (compatible with both circular and square minimaps).
- **Interactive World Map (`M`):** Theme-colored HD quest pins, translucent objective area circles, curved Atlas route trail, rich hover tooltips, **Left-click** any marker to guide straight there, and **Right-click** to return to your route. Compatible with both Blizzard's World Map and **OpenMap**.

### Make It Your Way — 8 Artistic Themes
Switch themes and transparency live with zero `/reload`:
- **Nebula Void** • **Toxic Fel** • **Inferno Core** • **Frostbite** • **Celestial Sky** • **Eternal Night** • **Ghost Clear** • **Pure HUD**
- Live **Background Opacity** (`0%–100%`) and **Arrow Size** (`60%–200%`) sliders, rounded anti-aliased frames, and a compact horizontal tactical HUD capped at 3 upcoming steps.

### Smart Automation, Services & Quality of Life
- **Auto-Accept & Auto-TurnIn:** Hold `Shift` to pause. Never auto-picks multi-choice rewards (instead tags the highest vendor-value reward with **`+Gold`**). Warns you before accepting over-level quests outside your filter.
- **1-Click Town Services + Auto-Return:** Need Repair, Vendor, Innkeeper, Bank, Auction House, Flight Master, Class Trainer, or any of the 12 Profession Trainers? Click once in the **Services** tab — Wayfinder guides you to the nearest friendly NPC, **auto-repairs & sells grey junk**, and automatically returns to your leveling guide when you close the window.
- **Corpse Run & Proactive Alerts:** Automatically routes you back to your body when dead, and notifies you when durability is low, bags are nearly full, or you hit an even level for Class Trainer skills.
- **Smart Auction House Preview:** Hover any zone in Map Radar to see tradeable quest items worth grabbing on the AH (automatically subtracts items in your **bags + bank**, excludes vendor items, and hides on Self-Found characters).
- **Pre-Farm & Bag Item Protection:** Mouseover mob tooltips (with optional **Plater** highlight) for active objectives and true tradeable pre-farm drops (never false kills), plus friendly bag tooltips for quest items and quest-starter items.
- **1-Click Quest Item Button & `Turn in ready` Bar:** Combat-safe action button anchored next to your HUD for quests that require using an item, plus a 1-click green **`Turn in ready (N)`** shortcut in the **Active** tab.
- **Dynamic 10-Language Support:** Automatically adapts at login to `enUS/enGB`, `esES`, `esMX`, `deDE`, `frFR`, `ptBR`, `ruRU`, `koKR`, `zhCN`, and `zhTW`.
- **100% Combat-Safe & Conflict-Aware:** Zero taint, zero dungeon/instance errors, and automatic tracker conflict detection (*Kaliel's Tracker*, *Questie*, *MonkeyQuest*, *Butter Quest Tracker*, *Sorha Quest Log*, *HideQuestTracker*, *Polestar*).

---

## Installation

1. Download the latest release (or click **Code → Download ZIP**).
2. Extract the folder and make sure it is named exactly **`Wayfinder`** (containing `Wayfinder.toc` directly inside).
3. Place it into your WoW Forever AddOns directory:
   ```text
   World of Warcraft\_forever_\Interface\AddOns\Wayfinder
   ```
4. Launch **World of Warcraft: Forever** and type **`/wf`** in chat!

---

## Slash Commands

| Command | Action |
| :--- | :--- |
| `/wf` | Open or close the **Wayfinder Radar & Control Deck** |
| `/wf guide` | Show or hide the compact **Tactical HUD** |
| `/wf minimap` | Show or hide the draggable **`WF`** minimap button |
| `/wf reset` | Reset window & HUD positions to default |
| `/wf help` | Print command help in chat |

---

## Free & Community Support

**Wayfinder is 100% free** for every World of Warcraft: Forever player.  
If you enjoy using it, starring the repository, reporting bugs, or sharing it with your guild helps a ton!

---

<p align="center">
  <strong>Wayfinder — Make it your way.</strong><br/>
  Created by <a href="https://github.com/Filius-Severus">Filius-Severus</a>
</p>
