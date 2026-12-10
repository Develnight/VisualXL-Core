-- VisualXL Core - VxProfileRegistry (M3.4) : les REPONSES possibles a un etat, au choix du joueur.
-- Un profil = un nom + ce qu'il montre dans un ou plusieurs slots quand l'etat est actif :
--   vxl.register_profile("toxic", "witcher4", {provider = "LegionEyes", label = "Witcher 4", weight = 100,
--                                              eyes = "w4_black"})
--   plus tard, un autre pack complete le MEME profil : {provider = "EyeGlow", eye_glow = "w4_green_glow"}
--   formes acceptees aussi : equip = {eyes = ...} ; slot = "eyes", variant = "...".
-- Generique : le coeur ne sait pas ce qu'est la toxicite ; tout etat declare peut recevoir des profils.
--
-- Modes (par etat, persistes dans profile.json : "toxic@mode", "toxic@profile") :
--   auto   : le profil disponible de plus fort poids (defaut) ;
--   manual : le profil choisi par le joueur ("none" = l'etat ne change rien) ; s'il n'est plus installe -> auto ;
--   random : un profil disponible tire au sort a chaque activation de l'etat (pour les tests).
-- Disponible = au moins une de ses variantes est installee (has(slot, variante) fourni par le coeur).
local Providers = require("vx_providers")
local PR = { by_state = {}, sel = {}, mode = {}, rolled = {}, warned = {} }
PR.NONE = "none"
PR.MODES = { auto = true, manual = true, random = true }
local order = 0

local function log(msg) print("[VisualXL] " .. msg) end

-- Cles reservees d'une definition ; toute autre cle texte = slot -> variante (forme a plat : {eyes = "w4_black"}).
local RESERVED = { provider = true, label = true, weight = true, slot = true, variant = true, equip = true,
                   description = true }

local function collect_equip(def)
  local equip = {}
  if type(def.equip) == "table" then for k, v in pairs(def.equip) do equip[k] = v end end
  if def.slot and def.variant then equip[def.slot] = def.variant end
  for k, v in pairs(def) do
    if type(k) == "string" and not RESERVED[k] and type(v) == "string" then equip[k] = v end
  end
  return equip
end

-- Un profil se COMPOSE : plusieurs fournisseurs peuvent declarer le meme nom, chacun y ajoute ses slots
-- (Legion Eyes : eyes ; Eye Glow Pack : eye_glow ; Face Overlay Pack : face_overlay). Regles :
--   - un slot appartient au premier fournisseur qui l'a donne ; un autre qui le donne a l'identique est accepte,
--     autrement il est refuse (avertissement), les autres slots de sa declaration sont gardes ;
--   - label : celui du premier fournisseur ; poids : le plus fort.
function PR.Register(state, name, def)
  if type(state) ~= "string" or state == "" then return nil, "profil sans etat" end
  if type(name) ~= "string" or name == "" or name == PR.NONE or name:find("[@%s]") then
    return nil, "nom de profil invalide : " .. tostring(name)
  end
  local pid, err = Providers.Check(def, "profil " .. tostring(name))
  if not pid then return nil, err end
  local equip = collect_equip(def)
  if next(equip) == nil then return nil, "profil " .. name .. " sans slot (ex. {eyes = \"variante\"})" end
  local list = PR.by_state[state]
  if not list then list = {} PR.by_state[state] = list end
  local p = list[name]
  if not p then
    order = order + 1
    p = { name = name, state = state, provider = pid, label = def.label or name, equip = {}, from = {},
          providers = {}, weight = tonumber(def.weight) or 0, order = order }
    list[name] = p
  elseif def.weight and tonumber(def.weight) and (p.provider == pid or tonumber(def.weight) > p.weight) then
    p.weight = tonumber(def.weight)
  end
  if p.provider == pid and def.label then p.label = def.label end
  local added, refused = 0, {}
  for slot, v in pairs(equip) do
    local owner = p.from[slot]
    if owner and owner ~= pid and p.equip[slot] ~= v then
      refused[#refused + 1] = slot
      log(string.format("%s/%s : slot %s = %s de %s refuse (deja %s par %s)", state, name, slot, v, pid,
        p.equip[slot], owner))
    else
      if not owner or owner == pid then p.equip[slot], p.from[slot] = v, pid end
      added = added + 1
    end
  end
  if added > 0 and not p.providers[pid] then
    p.providers[pid] = true
    Providers.Count(pid, "profiles")
  end
  if added == 0 then return nil, "profil " .. name .. " : tous les slots deja pris (" .. table.concat(refused, ", ") .. ")" end
  if #refused > 0 then return true, "slots refuses : " .. table.concat(refused, ", ") end
  return true
end

-- Disponible = au moins un de ses slots a sa variante installee ; seules les parties installees s'appliquent.
function PR.Parts(p, has)
  local n, total = 0, 0
  for slot, v in pairs(p.equip) do
    total = total + 1
    if has(slot, v) then n = n + 1 end
  end
  return n, total
end

function PR.Available(p, has) return (PR.Parts(p, has)) > 0 end

-- Profils d'un etat, tries par poids decroissant puis ordre d'enregistrement : copies avec .available
function PR.List(state, has)
  local out = {}
  for _, p in pairs(PR.by_state[state] or {}) do
    local n, total = PR.Parts(p, has)
    local provs = {}
    for id in pairs(p.providers) do provs[#provs + 1] = id end
    table.sort(provs)
    out[#out + 1] = { name = p.name, label = p.label, provider = p.provider, providers = provs, equip = p.equip,
                      from = p.from, weight = p.weight, order = p.order, available = n > 0, installed = n, parts = total }
  end
  table.sort(out, function(a, b)
    if a.weight ~= b.weight then return a.weight > b.weight end
    return a.order < b.order
  end)
  return out
end

function PR.Auto(state, has)
  for _, p in ipairs(PR.List(state, has)) do if p.available then return PR.by_state[state][p.name] end end
  return nil
end

-- Profil utilise maintenant : profil (ou nil), raison.
function PR.Current(state, has)
  local mode = PR.mode[state] or "auto"
  local list = PR.by_state[state] or {}
  if mode == "manual" then
    local sel = PR.sel[state]
    if sel == PR.NONE then return nil, "aucun (manuel)" end
    local p = sel and list[sel]
    if p and PR.Available(p, has) then return p, "manuel" end
    if sel and not PR.warned[state .. "@" .. sel] then
      PR.warned[state .. "@" .. sel] = true
      log(state .. " : profil '" .. sel .. "' non installe -> automatique")
    end
    local a = PR.Auto(state, has)
    return a, "auto (choix absent)"
  end
  if mode == "random" then
    local r = PR.rolled[state] and list[PR.rolled[state]]
    if r and PR.Available(r, has) then return r, "aleatoire" end
  end
  return PR.Auto(state, has), "auto"
end

-- Tirage au sort parmi les profils disponibles (mode random, a chaque activation).
function PR.Roll(state, has, rnd)
  local pool = {}
  for _, p in ipairs(PR.List(state, has)) do if p.available then pool[#pool + 1] = p.name end end
  PR.rolled[state] = #pool > 0 and pool[(rnd or math.random)(#pool)] or nil
  return PR.rolled[state]
end

-- Slots que les profils d'un etat peuvent toucher.
function PR.SlotsOf(state)
  local out = {}
  for _, p in pairs(PR.by_state[state] or {}) do for slot in pairs(p.equip) do out[slot] = true end end
  return out
end

-- Choix du joueur
function PR.Set(state, name)
  PR.sel[state] = name
  PR.mode[state] = "manual"
end

function PR.SetMode(state, mode)
  if not PR.MODES[mode] then return nil, "mode inconnu : " .. tostring(mode) .. " (auto, manual, random)" end
  PR.mode[state] = mode ~= "auto" and mode or nil
  return true
end

-- Profil : "etat@mode" (si pas auto), "etat@profile"
function PR.ToProfile(out)
  for state, m in pairs(PR.mode) do out[state .. "@mode"] = m end
  for state, n in pairs(PR.sel) do out[state .. "@profile"] = n end
  return out
end

function PR.FromProfile(t)
  PR.sel, PR.mode = {}, {}
  for k, v in pairs(t) do
    local state, what = k:match("^([^@]+)@(.+)$")
    if what == "profile" then PR.sel[state] = v log("profil : " .. state .. " -> " .. v)
    elseif what == "mode" and PR.MODES[v] then PR.mode[state] = v ~= "auto" and v or nil log("profil : " .. state .. " mode " .. v) end
  end
end

return PR
