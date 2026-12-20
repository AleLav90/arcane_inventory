# 🎒 Arcane Inventory (`v2.1`) — Universal Standalone & Multi-Framework Inventory

A modern, survival/RPG-grade **FiveM Inventory System** featuring **Tarkov-style free-floating equipment stashes**, **direct-feed tactical ammo pouches**, **real-time 3D weapon customization studio**, **anatomical equipment slots**, and **persistent SQL vehicle/world storage**.

Runs **100% Standalone** out of the box and includes a built-in **Universal Auto-Bridge** that automatically integrates with **QBCore (`qb-core`)**, **Qbox (`qbx_core`)**, **ESX (`es_extended`)**, and **Arcane Core (`arcane_core`)** — with full multicharacter support.

---

## ✨ Key Features

- **Fully Draggable & Lockable Modular HUD Workspace**: Every single panel (**Top Bar**, **External Container / Search Panel**, **Survivor Backpack & Hotbar**, **Anatomical Equipment**, **Skills**, plus all **Tarkov Floating Stashes**) is freely draggable and positionable from its header, with a **`🔓 / 🔒` Lock Layout** toggle to prevent accidental combat shifts, a **`↺` Reset Layout** button, resolution-adaptive percentage coordinates, and **Hybrid Instant Persistence** (FiveM `ResourceKVP` client cache + automatic MySQL `arcane_ui_layouts` sync).
- **7 HUD themes**. Classic Arcane, Tactical Extraction, Obsidian Glass RP, Wasteland Survivor, Arcane Crystal, Arcane Field Journal and Arcane Tactical Pro. The equipment panel offers 3D, Statico and Sagoma. The live preview pauses inside vehicles.
- **Framework-Safe Tangible Pocket Currencies (`💵 Cash`, `🩸 Dirty Money`, `🔩 Scrap` — Bank Always Protected)**: Currencies remain 100% native framework accounts in the top bar (zero backpack slots used, zero conflicts with ESX/QBCore/Arcane shops & banking), while becoming physically lootable on death (`dropOnDeathPct`) and live RP body searches via zero-weight auto-converting container tokens — plus clickable top-bar currency badges to **Give Hand-to-Hand**, **Deposit into Chests/Trunks**, **Drop to Ground**, and **Offer in Bilateral Safe Trade**.
- **3-Column Non-Blocking Workspace**: Transparent world background keeps surroundings visible while managing gear, hotbar (`1–5`), backpack, and external containers.
- **Tarkov-Style Draggable Floating Stashes**: Open your **Equipped Backpack**, **Persistent Vehicle Keyring (10 slots)**, and **Tactical Ammo Pouch / Rig** all at the same time in independent, freely movable, collapsible (`—`) floating windows that remember their screen positions and never squash external loot grids.
- **Direct-Feed Ammo Pouch / Tactical Rig**: Weapons automatically count, consume, and reload (`R`) ammo directly from your equipped Ammo Pouch (`ammo_pouch_small` / `ammo_pouch_military`), keeping your hotbar and main backpack clutter-free.
- **3D Weapon Customization & Item Inspection Studio**: Right-click any weapon or item to inspect and rotate its 3D model at 360° (with mouse-wheel zoom) and live-mount/unmount attachments (**Suppressor, Extended Clip, Foregrip, Holographic Scope, Tactical Flashlight**) directly synced to the player ped.
- **Right-Click Context Menu & Material Dismantling**: Use/Equip, Customize 3D, **Give to Nearby Player** (with hand-to-hand animation & weight checks), Quick-Move to Backpack/Ammo Rig, Drop to Ground, or **Dismantle into Crafting Materials** (Weapons, Clothing, and Vehicle Parts).
- **Anti-Scam Bilateral Safe Trading & Zero-Metagame RP Selector (`🔄 SCAMBIA` / `/trade`)**: Live two-way trading table with item durability/attachment inspection, automatic confirmation reset whenever either offer changes, and atomic execution. Nearby players are displayed anonymously (`Stranger [#ID]` / `Masked Individual [#ID]` via `InvConfig.PlayerPrivacyMode = 'anonymous' | 'masked_only' | 'show_names'`) with **relative direction tags** (`In front`, `Left`, `Right`) and a **real-time 3D world highlight marker** over the selected character — plus a built-in **`/tradetest` Solo Admin Bot**.
- **Tarkov-Style Equipment Death Loot & Live RP Body Search (`TAB` / `/search`)**:
  - **Tarkov Nested Container Loot**: On death/search, worn **Backpacks** and **Tactical Ammo Rigs** carry their persistent SQL `bagStashId` / `ammoStashId` — looting a player's backpack or ammo pouch transfers **every single item stored inside it** intact! Vehicle **Keyrings (`keys`)** remain protected, and civil `StarterEquipment` is automatically restored on respawn so players don't spawn naked on RP servers.
  - **Strict RP Live Search Conditions**: Press `TAB` (or `/search` / `/perquisisci`) near a player within `2.6m` to trigger an animated body search **only** when RP conditions are met: **Downed/Dead**, **Hands Up** (built-in `[X]` keybind included), or **Handcuffed** (supports police cuffs, animations & `LocalPlayer.state` bags). Taking worn clothes, vests, helmets, or weapons strips/disarms the target in real time and sends an anonymous warning (`"⚠️ Someone is searching you!"`).
- **Numbered Stack Split & Transfer (`CTRL + Left Click / Drag`)**: Interactive quantity modal with slider, stepper, and `1`, `1/4`, `Half`, `All` presets.
- **Smart Auto-Sort (`⇅`), Instant Search, Category Filters & Favorite Slot Lock (`🔒`)**:
  - **One-Click Smart Auto-Sort (`⇅ ORDINA`)**: Compacts compatible stacks and sorts items by tactical survival priority (*Weapons → Ammo → Medical → Food/Drink → Clothing → Gear → Materials*) on your **Main Backpack** (preserving Hotbar `1–5`!), **Persistent External Chests/Trunks**, and **Floating Backpacks/Ammo Rigs**.
  - **Live Search & Category Filter Bar**: Filter instantaneously across Backpack, Hotbar, External Chests, and Floating Stashes by name, caliber, serial number, license plate, or category (`🔒 Favorites`, `Weapons`, `Ammo`, `Medical`, `Food/Drink`, `Clothing`, `Gear`, `Materials`) without breaking slot indices.
  - **Favorite / Locked Slots (`ALT + Left Click` or Right-Click Menu)**: Pin favorite gear in place — locked items stay fixed during Auto-Sort and are protected against accidental `SHIFT+Click` transfers, ground dropping, dismantling, and trading.
- **Anatomical On-Body Equipment (11 Slots)**: Head, Face, Body, Hands, Back, Legs, Feet + 4 utility slots (**Map**, **Radio**, **10-Slot Keyring**, **Ammo Rig**). Equipped clothing does not take backpack slots and updates freemode ped components & 3D holstered/slung weapons.
- **Persistent Vehicle Trunk & Glovebox Storage**: Press `TAB` inside any vehicle to open its **Glovebox**, or press `TAB` behind any unlocked vehicle to open its **Trunk** (saved per license plate in MySQL with physical trunk door animation). Locked trunks require a matching `vehicle_key` in the inventory or keyring by default. An external `RegisterStashGuard` for `stash_trunk_` must handle lock and key checks. The glovebox requires being seated in the corresponding vehicle.

---

## 📦 Requirements

Only **2** dependencies are required:
1. [`oxmysql`](https://github.com/overextended/oxmysql)
2. [`ox_lib`](https://github.com/overextended/ox_lib)

> **Zero manual SQL setup needed**: `arcane_stashes`, `arcane_player_inventories`, and `arcane_ui_layouts` are automatically created on first server startup (an optional schema file is also included in `sql/arcane_inventory.sql`).

---

## 🚀 Installation

1. Enable OneSync for server-side vehicle checks. Use unique license plates and install only one copy. Copy the `arcane_inventory` folder into your server's `resources/` directory.
2. Add it to your `server.cfg` **after** `oxmysql`, `ox_lib`, and your framework (if any):
   ```cfg
   ensure oxmysql
   ensure ox_lib
   # ensure qb-core / qbx_core / es_extended (optional)
   ensure arcane_inventory
   ```
3. *(Optional)* Grant `group.admin` ACE permissions in `server.cfg` to use `/giveitem`, `/clearinv`, and `/openstash`:
   ```cfg
   add_principal identifier.license:YOUR_LICENSE group.admin
   ```

---

## 🔌 Universal Auto-Bridge (`shared/config.lua`)

With `InvConfig.Framework = 'auto'` (default), the resource detects your server environment automatically:

| Mode | What It Integrates Automatically |
| :--- | :--- |
| **Standalone** *(no framework)* | Identifies players via FiveM `license:`, grants starter items & starter outfit on first join, plays built-in eating/drinking/medical animations, restores health/stamina, and auto-saves to MySQL. |
| **QBCore / Qbox** (`qb-core` / `qbx_core`) | Links per-character `citizenid` (**full multicharacter support**), RP First/Last Name, Job + Grade badge, `$ Cash`, dead/laststand checks, `hunger`/`thirst` metadata + HUD sync, and `player_vehicles` ownership. |
| **ESX** (`es_extended`) | Links per-character `xPlayer.identifier` (**multicharacter support**), RP Name, Job + Grade badge, `$ Cash`, `esx_status` (`hunger`/`thirst`), and `owned_vehicles` ownership. |
| **Arcane Core** (`arcane_core`) | Full native integration with Scrap currency, Factions, RPG Skills, and Survival Vitals. |

### Optional Built-in RPG Skills on Any Server
By default, the **Skills** tab (`Strength` +3.0 kg/level, `Medicine` +10% healing/level, `Survival`, `Athletics`) is hidden on ESX/QBCore/Standalone for a clean UI. To enable the built-in SQL-saved RPG Skills system on any server, edit `shared/config.lua`:
```lua
InvConfig.Standalone = {
    EnableBuiltinSkills = true, -- Enables built-in XP, Levels & Skills tab on Standalone / ESX / QBCore / Qbox!
}
```

### ⚔️ Configuring Tarkov Death Loot & RP Body Search (`shared/config.lua`)
Every RP server has different rules for death loot and player robberies — you can tailor everything inside `InvConfig.DeathAndSearch`:
```lua
InvConfig.DeathAndSearch = {
    DeathLootMode = 'tarkov',             -- 'tarkov' (Inventory + Tactical Gear & filled Backpacks/Ammo Rigs) | 'inventory_only' | 'keep_all'
    AutoDropOnRespawn = 'auto',           -- 'auto' (active in Standalone) | true (always drop bag on hospital respawn) | false (handled by ambulance script)
    RestoreStarterClothesOnDeath = true,  -- Restores civil StarterEquipment so players never respawn naked on RP servers
    EnableDirectSearch = true,            -- Press [TAB] or /search near a player within 2.6m
    AllowSearchWhenDownedOrDead = true,   -- Allow searching downed / unconscious / dead players
    AllowSearchWhenHandsUp = true,        -- Allow searching players with hands raised ([X])
    AllowSearchWhenCuffed = true,         -- Allow searching handcuffed / zip-tied players
    RequireWeaponForHandsUpSearch = false -- Set true to require holding a weapon to search someone with hands up
}
```

---

## ⌨️ Controls & Admin Commands

### Player Controls
| Input | Action |
| :--- | :--- |
| `TAB` or `F2` | Open/close inventory & automatically detect nearest searchable player (Downed/Hands-Up/Cuffed), container, drop, world locker, glovebox, or vehicle trunk. |
| `X` *(configurable)* | Raise / lower hands (`+arcane_handsup`) for RP robberies and body searches. |
| `1` – `5` | Use or equip/holster the item in the corresponding **Hotbar** slot. |
| `Left Drag` | Move items across Backpack, Hotbar, Equipment, Floating Stashes, and External Containers. |
| `Right Click` | Open the **Action Context Menu** (Use/Equip, 3D Studio, Move, Drop, Dismantle). |
| `Double Left Click` | Quickly use, equip/unequip clothing, or draw/holster weapons. |
| `SHIFT + Left Click` | Instant quick-transfer between containers (supports direct Floating Stash ↔ External Chest toggle). |
| `CTRL + Left Click / Drag` | Open the **Numbered Split / Transfer Modal** to move or split an exact quantity. |
| `ALT + Left Click` | Lock / unlock an item as **Favorite (`🔒`)** (pins slot during Auto-Sort and prevents accidental drop/dismantle/deposit). |
| `/search` *(or `/perquisisci`)* | Search the nearest player (when Downed/Dead, Hands Up, or Handcuffed) — also triggered automatically via `TAB`. |
| `/trade` *(or `/scambia`)* | Open the anonymous RP target selector to request a **Bilateral Safe Trade** with a nearby player. |

### Admin Commands (`group.admin`)
| Command | Usage | Description |
| :--- | :--- | :--- |
| `/giveitem` | `/giveitem [playerId] [itemName] [amount]` | Gives an item to a player (e.g. `/giveitem 1 ammo_pouch_military 1`). |
| `/clearinv` | `/clearinv [playerId]` | Clears all non-protected items from the target player's inventory. |
| `/openstash` | `/openstash [stashId] [slots] [maxKg]` | Creates (if needed) and opens any persistent SQL stash (e.g. `/openstash vip_vault 40 120`). |
| `/tradetest` | `/tradetest [handsup\|dead\|normal\|off]` | Spawns/switches a simulated survivor bot wearing a pre-filled **Tactical Backpack** + **Ammo Pouch** to test **RP Body Search**, **Tarkov Loot**, **Handoff**, and **Safe Trading** solo! |

---

## 🛠️ Developer Exports (Server)

```lua
-- Add / Remove / Query items (atomic multi-item removal with automatic rollback & single-sync batching)
local ok, err = exports['arcane_inventory']:AddItem(source, 'water', 3)
local addedCount, rejected = exports['arcane_inventory']:AddItemsBatch(source, {
    { name = 'bandage', count = 2 },
    { name = 'WEAPON_KNIFE', count = 1 }
})
local removed = exports['arcane_inventory']:RemoveItem(source, 'water', 1)
local okRecipe, missingMap = exports['arcane_inventory']:RemoveItems(source, { scrap_metal = 6, duct_tape = 2 })
local count = exports['arcane_inventory']:GetItemCount(source, 'ammo_9mm')
local canCarry = exports['arcane_inventory']:CanCarryItem(source, 'medkit', 1)
local canMerge = exports['arcane_inventory']:CanStackItems(itemA, itemB)

-- Create, query (read-only safe), or open a persistent MySQL stash (coalesced & versioned SQL save queue)
exports['arcane_inventory']:OpenCustomStash(source, 'stash_house_101', 'Storage Locker #101', 35, 80000)
local trunkCap = exports['arcane_inventory']:GetVehicleTrunkCapacity(vehClass, 'youga2')

-- Register a custom usable item from any external resource
exports['arcane_inventory']:RegisterUsableItem('lockpick', function(src, item)
    -- Your custom server logic here
end)

-- Check if a player carries a matching vehicle key (in backpack, equipment, or 10-slot keyring)
local hasKey = exports['arcane_inventory']:PlayerHasVehicleKey(source, 'ABC12345')

-- Drop player's inventory + Tarkov tactical equipment into a world loot bag on death/respawn (from ambulance scripts)
local dropId = exports['arcane_inventory']:DropPlayerLootOnDeath(source, deathCoords, false)
```

### 🎨 Customizing Server Logo & Branding
You can replace the top-left inventory logo and server brand title in seconds without editing any HTML or CSS:
1. **Server Logo**: Replace `html/assets/logo.png` with your own server logo (keep the filename `logo.png` — recommended square `128x128` or `256x256` transparent PNG).
2. **Server Brand Title**: Open `shared/config.lua` and edit `BrandTitle`:
   ```lua
   InvConfig.Standalone = {
       BrandTitle = 'YOUR SERVER // SURVIVAL GEAR',
   }
   ```
3. *(Optional)* **Anatomical Silhouette**: You can also customize the equipment silhouette image by replacing `html/assets/paperdoll_body.png`.

### 🖼️ Adding Custom Items & PNG Icons
1. Add your item entry in `shared/items.lua` inside `ArcaneItems`.
2. Drop a matching `<item_name>.png` (recommended `100x100` transparent PNG) into `html/assets/items/` — the UI automatically detects and loads `<item_name>.png` with emoji fallback.

---

## 📜 License (Free to Use — Anti-Resale)

This resource is released **FREE** for the FiveM community under the [Arcane Non-Commercial & Anti-Resale License](./LICENSE):
- ✅ **Allowed**: Free to download, use, and customize on your FiveM server.
- ❌ **Prohibited**: Selling, reselling on Tebex/Discord, bundling inside paid server packs, re-uploading as your own work, or removing author credits.


## Languages

Open the palette button in the inventory header and select a language. The choice is saved locally in a FiveM resource KVP on this client. The default for new clients is **English**. Set `InvConfig.Locale` and `InvConfig.FallbackLocale` in `shared/config.lua` to change the defaults. Missing entries use English, then the original Italian text. FiveM key mapping labels are registered at resource startup. Server command help uses the server default.

To add a language, copy `locales/en.json` to a new file such as `locales/pt.json`, translate the values only, then add `"pt": "Português"` to `locales/languages.json`. Restart the resource. Use UTF-8 and keep all placeholders (`%s`, `%d`, `%%`) in their original order. Keys are original Italian display strings. Keep item IDs and database values unchanged. For custom items add their original labels and descriptions to the catalogs.
