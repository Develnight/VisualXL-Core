# VisualXL Core

Appearance framework for **The Witcher 3: Wild Hunt**, written in Lua on top of
[TW3SE](https://www.nexusmods.com/witcher3/mods/1383).

VisualXL Core ships **no assets, no meshes and no content-specific logic**. It only provides the building
blocks that content packs plug into: providers, slots, variants, states, profiles, a resolver, a store and a
watchdog. Everything you see in game comes from packs (for example VisualXL EyesPack).

Published on Nexus Mods: [VisualXL Core](https://www.nexusmods.com/witcher3/mods/15909).

## Rules

- Priority: active state (through its profile) > player's choice > default (original look).
- Nothing is written to the save; no game file is replaced.
- An object owned by another mod is never overwritten.
- A slot belongs to one character (`actor`, default `"geralt"`; `"any"` for every character). The character being
  played is read live, so switching to playable Ciri without a load never touches Geralt's slots, and the reverse.
- A name (a slot variant, a state profile) belongs to a single provider; a state can be shared when it has the
  same condition.

## API for packs

```lua
local vxl = w3.use("modVisualXL_Core")

vxl.register_provider(id, {name, version, author, mod})
vxl.register_slot(name, {provider, kind = "part_mesh", target = "player", actor = "geralt", match = {...}, canonical = "..."})
vxl.register_actor(class, id)          -- W3PlayerWitcher = "geralt", W3ReplacerCiri = "ciri" are built in
vxl.actor()                            -- id, class of the character being played
vxl.register_slot(name, {provider, kind = "appearance", actor = "ciri", canonical = "ciri_player", yield = fn})
vxl.register_variant(slot, name, {provider, appearance = "ciri_dlc", label})
vxl.register_outfit(name, {provider, label, actor, parts = {slot = variant, ...}})
vxl.wear(name | "none") / vxl.outfits([actor]) / vxl.outfit([actor])
vxl.slots() / vxl.slots("all")         -- slots of the general menu / every slot (menu = false hides one)
vxl.register_variant(slot, name, {provider, mesh, label})
vxl.register_state(name, {provider, label, priority, when = {value, enter, exit}})
vxl.register_profile(state, name, {provider, label, weight, <slot> = variant, ...})

vxl.equip(slot, variant) / vxl.unequip(slot)
vxl.get(slot) / vxl.shown(slot) / vxl.list(slot) / vxl.slots() / vxl.providers()
vxl.states() / vxl.profiles(state) / vxl.profile(state)
vxl.set_profile(state, name | "none") / vxl.set_profile_mode(state, "auto" | "manual" | "random")
vxl.value(key) / vxl.push(key, v) / vxl.force(key, v) / vxl.unforce([key]) / vxl.set_game_value(key, 0..1)
vxl.status() / vxl.selftest()
```

From the TW3SE console: `return vxl.status()`.

## Layout

```
tw3se/
  init.lua          entry point and public API
  vx_providers.lua  providers
  vx_wardrobe.lua   slots and variants
  vx_profiles.lua   states and profiles
  vx_resolver.lua   who wins
  vx_feed.lua       game values fed to states
  vx_slot_part.lua  part-mesh slots
  vx_store.lua      settings
  vx_watchdog.lua   self-checks (character switch, appearance changes)
  vx_actor.lua      who is being played
  vx_slot_appearance.lua  appearance slots (virtual outfits)
  vx_outfits.lua    outfits (several slots worn together)
```

## Installation

Copy `modVisualXL_Core` into `The Witcher 3/mods/`. Requires TW3SE.

## Related

- [VisualXL Menu](https://gitlab.com/ecosystemxl/visualxl-menu): the in-game menu (F2) for slots, profiles and
  providers.
- Part of the **EcosystemXL** group.

## License

MIT, see [LICENSE](LICENSE).
