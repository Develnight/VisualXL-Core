-- VisualXL Core - VxWardrobe (M3) : slots, variantes, ce qui est equipe. Generique : aucune notion d'oeil.
--   W.slots[nom]    = {impl, provider, def, variants = {nom = def}, ours = {mesh = true}, orig, paused, applies}
--   W.equipped[nom] = nom de variante (le choix du joueur, persiste par VxStore)
--   Equip(slot, variante) / Unequip(slot) / Get(slot) / List(slot)
-- Sync(slot) met le monde d'accord avec la variante voulue (W.Want = Resolver) ; le Watchdog l'appelle.
local Store = require("vx_store")
local Providers = require("vx_providers")
local SlotPart = require("vx_slot_part")
local Actor = require("vx_actor")
local SlotAppearance = require("vx_slot_appearance")

local W = { slots = {}, equipped = {}, extra = {}, in_scene = false }
-- Autres entrees du profil (choix par etat "etat@slot"), fournies par le Resolver au moment d'ecrire.
W.ExtraProfile = function(out) return out end
W.clock = function() return 0 end   -- fourni par le Watchdog (secondes depuis le demarrage)
-- Variante a montrer pour un slot et pourquoi ; remplacee par le Resolver (etat > joueur > defaut).
W.Want = function(slot) return W.equipped[slot], "joueur" end

local KINDS = { part_mesh = SlotPart, appearance = SlotAppearance }
local GUARD_MAX, GUARD_WINDOW = 20, 30   -- poses en 30 s au-dela desquelles le slot se met en pause

local function lower(s) return tostring(s or ""):lower() end
local function log(msg) print("[VisualXL] " .. msg) end

-- ---- declaration ------------------------------------------------------------------------------------------------
local function same_def(a, b)
  if a.kind ~= b.kind or a.actor ~= b.actor or lower(a.canonical) ~= lower(b.canonical) or #a.match ~= #b.match then
    return false
  end
  for i = 1, #a.match do if lower(a.match[i]) ~= lower(b.match[i]) then return false end end
  return true
end

-- def = {provider, kind = "part_mesh", target = "player", actor = "geralt", match = {...}, canonical = "...",
--        menu = false (facultatif : le fournisseur a son propre onglet, le slot sort du menu general)}
function W.RegisterSlot(name, def)
  local pid, err = Providers.Check(def, "slot " .. tostring(name))
  if not pid then return nil, err end
  def.kind = def.kind or "part_mesh"
  def.actor = def.actor or Actor.DEFAULT
  def.match = def.match or {}
  if def.yield ~= nil and type(def.yield) ~= "function" then return nil, "slot " .. tostring(name) .. " : yield doit etre une fonction" end
  if def.menu ~= nil and type(def.menu) ~= "boolean" then return nil, "slot " .. tostring(name) .. " : menu doit etre true ou false" end
  local kind = KINDS[def.kind]
  if not kind then return nil, "type de slot inconnu : " .. tostring(def.kind) end
  local old = W.slots[name]
  if old then
    if old.provider == pid or same_def(old.def, def) then
      if def.menu == false then old.def.menu = false end -- un fournisseur qui a son propre onglet le retire du menu general
      return true, "deja declare par " .. old.provider
    end
    log(string.format("slot %s : %s le declare autrement que %s -> refuse", name, pid, old.provider))
    return nil, "slot " .. name .. " deja declare par " .. old.provider .. " avec une autre definition"
  end
  local impl, ierr = kind.new(name, def)
  if not impl then return nil, ierr end
  W.slots[name] = { impl = impl, provider = pid, def = def, variants = {}, ours = {}, orig = nil, paused = false,
                    applies = {}, warned = {}, failed = {} }
  Providers.Count(pid, "slots")
  return true
end

-- Retire un slot (autotest seulement).
function W.RemoveSlot(name) W.slots[name] = nil end

-- def = {provider, mesh = "chemin.w2mesh", label = "texte"}   (slot "appearance" : appearance = "nom" a la place de mesh)
function W.RegisterVariant(slot, name, def)
  local s = W.slots[slot]
  if not s then return nil, "slot inconnu : " .. tostring(slot) end
  local pid, err = Providers.Check(def, "variante " .. tostring(name))
  if not pid then return nil, err end
  def.mesh = def.mesh or def.appearance
  if type(def.mesh) ~= "string" then return nil, "variante sans mesh ni apparence : " .. tostring(name) end
  local old = s.variants[name]
  if old and old.provider ~= pid then
    log(string.format("%s : variante '%s' de %s refusee (deja fournie par %s)", slot, name, pid, old.provider))
    return nil, "nom deja pris par " .. old.provider
  end
  s.variants[name] = { name = name, mesh = def.mesh, label = def.label or name, provider = pid }
  -- Le mesh d'origine du jeu n'est pas "a nous" : il ne doit jamais etre pris pour une variante a retirer.
  if lower(def.mesh) ~= lower(s.impl.canonical) then s.ours[lower(def.mesh)] = true end
  if not old then Providers.Count(pid, "variants") end
  return true
end

-- ---- lecture ----------------------------------------------------------------------------------------------------
function W.Get(slot) return W.equipped[slot] end

-- Variantes d'un slot, "vanilla" d'abord puis par nom : { {name, label, provider, mesh}, ... }
function W.List(slot)
  local s = W.slots[slot]
  if not s then return {} end
  local out = {}
  for _, v in pairs(s.variants) do out[#out + 1] = v end
  table.sort(out, function(a, b)
    if a.name == "vanilla" then return b.name ~= "vanilla" end
    if b.name == "vanilla" then return false end
    return a.name < b.name
  end)
  return out
end

-- ---- monde ------------------------------------------------------------------------------------------------------
local function guard_ok(s, slot)
  local now, keep = W.clock(), {}
  for _, t in ipairs(s.applies) do if now - t < GUARD_WINDOW then keep[#keep + 1] = t end end
  s.applies = keep
  if #keep >= GUARD_MAX then
    if not s.paused then log(slot .. " : le jeu remet sans cesse l'origine (" .. GUARD_MAX .. " poses en " ..
                             GUARD_WINDOW .. " s) -> pause jusqu'au prochain Equip ou chargement") end
    s.paused = true
    return false
  end
  keep[#keep + 1] = now
  return true
end

local function remember_origin(s, cur)
  if cur and cur ~= "" and not s.ours[cur] then s.orig = cur end
end

-- Le pack peut faire ceder le slot (ex. une tenue BKS equipee par objet reste prioritaire) : def.yield() -> raison.
local function yielded(s)
  if not s.def.yield then return nil end
  local ok, why = pcall(s.def.yield)
  if ok and why then return tostring(why) end
  return nil
end

-- Rend l'origine si une de NOS variantes est encore montree alors que plus rien n'est voulu.
local function release(s, slot, why, reason)
  local y = yielded(s)
  if y then return "cede (" .. y .. ")" end
  if s.impl.avoid_scene and W.in_scene then return "scene" end
  local part, cur, why_not = s.impl.find(s.ours)
  if not part then return why_not or "libre" end
  remember_origin(s, cur)
  if not s.ours[cur] then return "libre" end
  local back = s.orig or s.impl.canonical
  if not back then return "libre" end
  local ok, err = s.impl.apply(part, back)
  if not ok then log(slot .. " : retour a l'origine refuse : " .. tostring(err)) return "erreur" end
  log(string.format("%s = origine (%s, %s) ancien=%s", slot, why or "defaut", reason or "?", cur))
  return "origine"
end

-- Met le monde d'accord avec la variante voulue. Etats : "libre", "ok", "pose", "origine", "pas de partie",
-- "autre personnage", "cede (...)", "scene", "variante inconnue", "pause", "erreur".
function W.Sync(slot, reason)
  local s = W.slots[slot]
  if not s then return "slot inconnu" end
  local want, why = W.Want(slot)
  if not want then return release(s, slot, why, reason) end
  local v = s.variants[want]
  if not v then
    if W.clock() > 5 and not s.warned[want] then
      s.warned[want] = true
      log(slot .. " : variante '" .. want .. "' non fournie (pack absent ?) - le choix est garde dans le profil")
    end
    return "variante inconnue"
  end
  local y = yielded(s)
  if y then return "cede (" .. y .. ")" end
  if s.impl.avoid_scene and W.in_scene then return "scene" end
  local part, cur, why_not = s.impl.find(s.ours)
  if not part then return why_not or "pas de partie" end
  remember_origin(s, cur)
  local target = lower(v.mesh)
  if cur == target then return "ok" end
  if s.paused then return "pause" end
  if not guard_ok(s, slot) then return "pause" end
  if s.failed[want] then return "erreur" end
  local ok, err = s.impl.apply(part, v.mesh)
  if not ok then
    -- une seule fois : pas de nouvel essai avant le prochain Equip ou chargement (mesh absent = pack mal installe)
    s.failed[want] = true
    log(slot .. " : pose de " .. want .. " refusee : " .. tostring(err) .. " (pas de nouvel essai avant Equip/chargement)")
    return "erreur"
  end
  log(string.format("%s = %s (%s, %s) ancien=%s", slot, want, why or "joueur", reason or "?", cur))
  return "pose"
end

-- ---- actions du joueur ------------------------------------------------------------------------------------------
function W.Equip(slot, variant)
  local s = W.slots[slot]
  if not s then return nil, "slot inconnu : " .. tostring(slot) end
  if not s.variants[variant] then return nil, "variante inconnue pour " .. slot .. " : " .. tostring(variant) end
  W.equipped[slot] = variant
  s.paused, s.applies, s.failed = false, {}, {}
  W.Save()
  local shown, why = W.Want(slot)
  if shown ~= variant then return true, "choix garde, " .. tostring(why) .. " prioritaire (" .. tostring(shown) .. ")" end
  return true, W.Sync(slot, "equip")
end

function W.Unequip(slot)
  local s = W.slots[slot]
  if not s then return nil, "slot inconnu : " .. tostring(slot) end
  W.equipped[slot] = nil
  s.paused, s.applies, s.failed = false, {}, {}
  W.Save()
  local shown, why = W.Want(slot)
  if shown then return true, "choix retire, " .. tostring(why) .. " prioritaire (" .. tostring(shown) .. ")" end
  return true, W.Sync(slot, "unequip")
end

-- ---- profil -----------------------------------------------------------------------------------------------------
-- Un seul fichier : {"eyes": "blue", "toxic@eyes": "vanilla"} ; les cles "a@b" sont rendues par W.extra.
function W.LoadProfile()
  local all = Store.load()
  W.equipped, W.extra = {}, {}
  local n = 0
  for k, v in pairs(all) do
    n = n + 1
    if k:find("@", 1, true) then W.extra[k] = v
    else W.equipped[k] = v log("profil : " .. k .. " = " .. v) end
  end
  if n == 0 then log("profil vide (" .. tostring(Store.path()) .. ")") end
end

function W.Save()
  local out = {}
  for k, v in pairs(W.equipped) do out[k] = v end
  return Store.save(W.ExtraProfile(out))
end

-- Nouvel acteur (chargement, nouvelle partie, changement de personnage) : on oublie l'origine, le garde-fou et les
-- avertissements ; le Watchdog reposera.
function W.ResetActor()
  for _, s in pairs(W.slots) do s.orig, s.paused, s.applies, s.failed, s.warned = nil, false, {}, {}, {} end
end

return W
