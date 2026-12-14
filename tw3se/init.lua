-- VisualXL Core - 1.2.0 (identite du personnage ; garde-robe de tenues virtuelle : slot "appearance", tenues). AUCUN asset, AUCUN mesh, AUCUNE logique propre aux yeux ni a la toxicite.
-- Seulement : Provider, Slot, Variant, State, Profile, Resolver, Store, Watchdog. Tout le contenu vient des packs.
--
-- API (packs : local vxl = w3.use("modVisualXL_Core") ; console TW3SE : return vxl.status()) :
--   vxl.register_provider(id, {name, version, author, mod})            -> id
--   vxl.register_slot(nom, {provider, kind = "part_mesh", target = "player", actor = "geralt", match = {...},
--                           canonical = "..."})                   actor : "geralt" (defaut), "ciri", "any"...
--   vxl.register_actor(classe, identite)                             ex. ("W3ReplacerCiri", "ciri") deja connue
--   vxl.actor()                                                       -> identite, classe du joueur actuel
--   slot kind = "appearance" : variante {provider, appearance = "nom", label} ; slot `yield` = function -> raison
--   vxl.register_outfit(nom, {provider, label, actor, parts = {slot = variante, ...}})
--   vxl.wear(nom | "none") / vxl.outfits([actor]) / vxl.outfit([actor])     tenue = pieces equipees ensemble
--   vxl.register_variant(slot, nom, {provider, mesh, label})
--   vxl.register_state(nom, {provider, label, priority, when = {value, enter, exit}})
--   vxl.register_profile(etat, nom, {provider, label, weight, <slot> = variante, ...})   (composable entre packs)
--   vxl.equip(slot, variante) / vxl.unequip(slot)                     -> true, etat | nil, erreur
--   vxl.get(slot) / vxl.shown(slot) / vxl.list(slot) / vxl.slots() / vxl.providers()
--   vxl.states() / vxl.profiles(etat) / vxl.profile(etat)
--   vxl.set_profile(etat, nom | "none") / vxl.set_profile_mode(etat, "auto" | "manual" | "random")
--   vxl.value(cle) / vxl.push(cle, v) / vxl.force(cle, v) / vxl.unforce([cle]) / vxl.set_game_value(cle, 0..1)
--   vxl.status() / vxl.selftest()
-- Regles : etat actif (via son profil) > choix du joueur > defaut (origine) ; rien dans la sauvegarde ; aucun fichier
-- du jeu remplace ; l'objet d'un autre mod n'est jamais ecrase ; un nom (variante d'un slot, profil d'un etat)
-- appartient a un seul fournisseur ; un etat se partage s'il a la meme condition.
local Store = require("vx_store")
local P = require("vx_providers")
local W = require("vx_wardrobe")
local WD = require("vx_watchdog")
local F = require("vx_feed")
local R = require("vx_resolver")
local PR = require("vx_profiles")
local Actor = require("vx_actor")
local O = require("vx_outfits")

local VERSION = "1.2.0"

W.LoadProfile()
O.W = W
PR.FromProfile(W.extra)
W.ExtraProfile = PR.ToProfile

local function has(slot, v)
  local s = W.slots[slot]
  return s ~= nil and s.variants[v] ~= nil
end
R.has = has

-- Resolver : etat > joueur > defaut
W.Want = function(slot)
  local s = W.slots[slot]
  return R.Pick(slot, s and s.variants or {}, W.equipped[slot])
end
-- A chaque pas du Watchdog : lire les valeurs, reevaluer les etats, reposer tout de suite ce qui change.
WD.on_step = function(dt)
  if not F.step(dt) then return end
  local touched = R.Evaluate(F)
  local any = false
  for slot in pairs(touched) do any = true W.Sync(slot, "changement d'etat") end
  if any then WD.burst(1, "changement d'etat") end
end
WD.start(W)

local vxl = { version = VERSION }

function vxl.register_provider(id, info) return P.Register(id, info) end
function vxl.register_slot(name, def) return W.RegisterSlot(name, def) end
function vxl.register_actor(class, id) return Actor.register(class, id) end
function vxl.actor()
  local id, cls = Actor.current()
  return id, cls
end
function vxl.register_outfit(name, def) return O.Register(name, def) end
function vxl.wear(name)
  local ok, msg = O.Wear(name)
  print("[VisualXL] " .. tostring(msg))
  return ok, msg
end
function vxl.outfits(actor) return O.List(actor) end
function vxl.outfit(actor) return O.Worn(actor or (Actor.current())) end
function vxl.register_variant(slot, name, def) return W.RegisterVariant(slot, name, def) end
function vxl.register_state(name, def) return R.Register(name, def) end
function vxl.register_profile(state, name, def) return PR.Register(state, name, def) end
function vxl.equip(slot, variant) return W.Equip(slot, variant) end
function vxl.unequip(slot) return W.Unequip(slot) end
function vxl.get(slot) return W.Get(slot) end
function vxl.shown(slot) return W.Want(slot) end
function vxl.list(slot) return W.List(slot) end
function vxl.value(key) return F.get(key) end
function vxl.force(key, v) F.force(key, v) end
function vxl.unforce(key) F.unforce(key) end
function vxl.push(key, v) F.push(key, v) end
-- Change la vraie valeur dans le jeu (statistique du joueur), ex. vxl.set_game_value("toxicity", 0.8)
function vxl.set_game_value(key, frac)
  local ok, msg = F.set_game(key, frac)
  print("[VisualXL] " .. tostring(msg))
  return ok, msg
end

-- ---- etats et profils -------------------------------------------------------------------------------------------
-- { {name, label, provider, priority, value, enter, exit, active}, ... } par priorite decroissante
function vxl.states()
  local out = {}
  for name, st in pairs(R.states) do
    out[#out + 1] = { name = name, label = st.label, provider = st.provider, priority = st.priority, value = st.key,
                      enter = st.enter, exit = st.exit, active = R.active[name] == true }
  end
  table.sort(out, function(a, b) return a.priority > b.priority end)
  return out
end

-- Profils d'un etat : { {name, label, provider, equip, weight, available}, ... } (le meilleur d'abord)
function vxl.profiles(state) return PR.List(state, has) end

-- {mode, selected, current, why, auto} : mode du joueur, profil choisi, profil utilise maintenant, meilleur dispo
function vxl.profile(state)
  local cur, why = PR.Current(state, has)
  local auto = PR.Auto(state, has)
  return { mode = PR.mode[state] or "auto", selected = PR.sel[state], current = cur and cur.name, why = why,
           auto = auto and auto.name }
end

local function after_profile(state, what)
  W.Save()
  print("[VisualXL] " .. state .. " : " .. what)
  if not R.active[state] then return true, what .. " (etat inactif : sera utilise a la prochaine activation)" end
  if PR.mode[state] == "random" then PR.Roll(state, has) end
  for slot in pairs(PR.SlotsOf(state)) do W.Sync(slot, "profil") end
  -- un profil qui ne touche plus un slot : rendre ce slot au choix du joueur / a l'origine
  for slot in pairs(W.slots) do W.Sync(slot, "profil") end
  return true, what
end

-- nom = un profil de l'etat, ou "none" (l'etat ne change rien) ; passe le mode a "manual"
function vxl.set_profile(state, name)
  if not R.states[state] then return nil, "etat inconnu : " .. tostring(state) end
  if name ~= PR.NONE and not (PR.by_state[state] or {})[name] then
    return nil, "profil inconnu pour " .. state .. " : " .. tostring(name)
  end
  PR.Set(state, name)
  return after_profile(state, "profil " .. name .. " (manuel)")
end

function vxl.set_profile_mode(state, mode)
  if not R.states[state] then return nil, "etat inconnu : " .. tostring(state) end
  local ok, err = PR.SetMode(state, mode)
  if not ok then return nil, err end
  return after_profile(state, "mode " .. mode)
end

-- Slots du menu general ; vxl.slots("all") : tous, y compris ceux declares menu = false.
function vxl.slots(which)
  local out = {}
  for name, s in pairs(W.slots) do
    if which == "all" or s.def.menu ~= false then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

function vxl.providers()
  local out = {}
  for _, id in ipairs(P.order) do out[#out + 1] = P.list[id] end
  return out
end

function vxl.status()
  local aid, acls = Actor.current()
  local lines = {
    "VisualXL Core " .. VERSION .. " | profil " .. tostring(Store.path()) .. " | personnage " .. tostring(aid or "-") ..
      " (" .. tostring(acls or "-") .. ")",
    "fournisseurs : " .. P.describe(),
    "valeurs : " .. F.describe() .. " | etats : " .. R.describe(),
  }
  for _, name in ipairs(vxl.slots()) do
    local s = W.slots[name]
    local part, cur, why_not = s.impl.find(s.ours)
    local shown, why = W.Want(name)
    local names = {}
    for _, v in ipairs(W.List(name)) do names[#names + 1] = v.name .. "@" .. v.provider end
    lines[#lines + 1] = string.format("%s [%s, %s] : montre=%s (%s) choix=%s actuel=%s composant=%s origine=%s%s | %s",
      name, s.provider, tostring(s.impl.actor), tostring(shown or "origine"), tostring(why),
      tostring(W.equipped[name] or "-"), tostring(cur or why_not or "?"), tostring(part and part.name or "-"),
      tostring(s.orig or s.impl.canonical or "?"), s.paused and " PAUSE" or "", table.concat(names, ", "))
  end
  if #lines == 3 then lines[#lines + 1] = "aucun slot : installer un pack (ex. modVisualXL_EyesPack)" end
  for _, o in ipairs(O.List()) do
    local parts = {}
    for slot, v in pairs(o.parts) do parts[#parts + 1] = slot .. "=" .. v end
    table.sort(parts)
    lines[#lines + 1] = string.format("tenue %s [%s, %s]%s%s : %s", o.name, o.provider, o.actor, o.worn and " PORTEE" or "",
      o.available and "" or (" incomplete (" .. table.concat(o.missing, ", ") .. ")"), table.concat(parts, ", "))
  end
  lines[#lines + 1] = "scene : " .. (W.in_scene and "oui" or "non")
  for _, st in ipairs(vxl.states()) do
    local pr = vxl.profile(st.name)
    local names = {}
    for _, p in ipairs(vxl.profiles(st.name)) do
      names[#names + 1] = p.name .. "@" .. p.provider .. "(" .. p.weight .. (p.available and "" or ", absent") .. ")"
    end
    lines[#lines + 1] = string.format("etat %s [%s, prio %d]%s : mode=%s choisi=%s utilise=%s (%s) | %s", st.name,
      st.provider, st.priority, st.active and " ACTIF" or "", pr.mode, tostring(pr.selected or "-"),
      tostring(pr.current or "rien"), tostring(pr.why), #names > 0 and table.concat(names, ", ") or "aucun profil")
  end
  for _, l in ipairs(lines) do print("[VisualXL] " .. l) end
  return table.concat(lines, "\n")
end

-- Autotest du COEUR seul : fonctions pures + registres temporaires qui ne touchent jamais le jeu.
function vxl.selftest()
  local res = {}
  local function check(name, cond) res[#res + 1] = (cond and "PASS " or "FAIL ") .. name end
  -- Store
  local t = Store._decode(Store._encode({ slot_x = "var", x = 'a"b', ["e@profile"] = "p" }))
  check("json aller-retour", t.slot_x == "var" and t.x == 'a"b')
  check("json : cle etat@profile", t["e@profile"] == "p")
  check("dossier Documents", Store.path() ~= nil)
  -- Fournisseurs et registres
  check("fournisseur : id invalide refuse", P.Register("a b") == nil)
  P.Register("__vxl_test_a", { name = "test A" })
  P.Register("__vxl_test_b", { name = "test B" })
  local SLOT = "__vxl_selftest"
  local sdef = { provider = "__vxl_test_a", match = { "\\__vxl_jamais__" }, canonical = "x\\orig.w2mesh" }
  check("slot sans fournisseur refuse", W.RegisterSlot(SLOT, { match = { "x" } }) == nil)
  check("slot declare", W.RegisterSlot(SLOT, sdef) == true)
  check("slot redeclare a l'identique par un autre fournisseur",
        W.RegisterSlot(SLOT, { provider = "__vxl_test_b", match = { "\\__vxl_jamais__" }, canonical = "x\\orig.w2mesh" }) == true)
  check("slot redeclare autrement refuse",
        W.RegisterSlot(SLOT, { provider = "__vxl_test_b", match = { "\\autre" }, canonical = "x\\orig.w2mesh" }) == nil)
  check("variante sans fournisseur refusee", W.RegisterVariant(SLOT, "v1", { mesh = "x\\v1.w2mesh" }) == nil)
  check("variante fournisseur inconnu refusee",
        W.RegisterVariant(SLOT, "v1", { provider = "__inconnu", mesh = "x\\v1.w2mesh" }) == nil)
  check("variante declaree", W.RegisterVariant(SLOT, "v1", { provider = "__vxl_test_a", mesh = "x\\v1.w2mesh" }) == true)
  check("meme fournisseur peut redeclarer",
        W.RegisterVariant(SLOT, "v1", { provider = "__vxl_test_a", mesh = "x\\v1.w2mesh" }) == true)
  check("autre fournisseur, meme nom : refuse",
        W.RegisterVariant(SLOT, "v1", { provider = "__vxl_test_b", mesh = "x\\v1b.w2mesh" }) == nil)
  W.RegisterVariant(SLOT, "vanilla", { provider = "__vxl_test_a", mesh = "x\\orig.w2mesh" })
  check("mesh d'origine pas compte comme a nous", W.slots[SLOT].ours["x\\orig.w2mesh"] == nil)
  check("equip refuse une variante inconnue", W.Equip(SLOT, "n_existe_pas") == nil)
  check("equip refuse un slot inconnu", W.Equip("slot_absent", "v1") == nil)
  W.RemoveSlot(SLOT)
  -- Identite du personnage (1.1) : un slot d'un autre personnage ne pose rien et ne retient aucune origine
  check("actor : defaut geralt", W.RegisterSlot(SLOT, { provider = "__vxl_test_a", match = { "\\__vxl_jamais__" },
        canonical = "x\\orig.w2mesh" }) == true and W.slots[SLOT].impl.actor == "geralt")
  check("actor : meme slot pour un autre personnage refuse", W.RegisterSlot(SLOT, { provider = "__vxl_test_b",
        actor = "ciri", match = { "\\__vxl_jamais__" }, canonical = "x\\orig.w2mesh" }) == nil)
  check("actor : identite invalide refusee", W.RegisterSlot("__vxl_selftest_b", { provider = "__vxl_test_a",
        actor = "a b", match = { "x" } }) == nil)
  check("actor : classe deja associee refusee", Actor.register("W3PlayerWitcher", "ciri") == nil)
  check("actor : any vise tout personnage", Actor.matches("any", "ciri") and not Actor.matches("geralt", "ciri"))
  W.RegisterVariant(SLOT, "v1", { provider = "__vxl_test_a", mesh = "x\\v1.w2mesh" })
  local real_current, real_eq = Actor.current, W.equipped[SLOT]
  Actor.current = function() return "ciri", "W3ReplacerCiri", {} end
  W.equipped[SLOT] = "v1"
  check("actor : Sync sur un autre personnage = rien", W.Sync(SLOT, "autotest") == "autre personnage")
  W.equipped[SLOT] = nil
  check("actor : release sur un autre personnage = rien", W.Sync(SLOT, "autotest") == "autre personnage")
  check("actor : aucune origine retenue", W.slots[SLOT].orig == nil)
  Actor.current, W.equipped[SLOT] = real_current, real_eq
  -- Garde-robe virtuelle (1.2) : yield, scene, slot "appearance", tenues
  local yield_why = "objet BKS"
  W.slots[SLOT].def.yield = function() return yield_why end
  Actor.current = function() return "geralt", "W3PlayerWitcher", {} end
  W.equipped[SLOT] = "v1"
  check("yield : le slot cede", W.Sync(SLOT, "autotest") == "cede (objet BKS)")
  yield_why = nil
  W.slots[SLOT].def.yield = nil
  W.equipped[SLOT] = nil
  Actor.current = real_current
  local ASLOT = "__vxl_selftest_app"
  check("appearance : slot declare", W.RegisterSlot(ASLOT, { provider = "__vxl_test_a", kind = "appearance",
        actor = "ciri", canonical = "ciri_player" }) == true and W.slots[ASLOT].impl.kind == "appearance")
  check("appearance : variante par nom d'apparence", W.RegisterVariant(ASLOT, "dlc", { provider = "__vxl_test_a",
        appearance = "ciri_dlc" }) == true and W.slots[ASLOT].ours["ciri_dlc"] == true)
  check("menu : valeur non booleenne refusee", W.RegisterSlot("__vxl_selftest_m", { provider = "__vxl_test_a",
        kind = "appearance", menu = "non" }) == nil)
  W.slots[ASLOT].def.menu = nil
  check("menu : slot liste par defaut", (function() for _, n in ipairs(vxl.slots()) do if n == ASLOT then return true end end end)())
  check("menu = false : redeclaration identique le retire du menu general", W.RegisterSlot(ASLOT, { provider = "__vxl_test_b",
        kind = "appearance", actor = "ciri", canonical = "ciri_player", menu = false }) == true
        and (function() for _, n in ipairs(vxl.slots()) do if n == ASLOT then return false end end return true end)()
        and (function() for _, n in ipairs(vxl.slots("all")) do if n == ASLOT then return true end end end)())
  check("appearance : yield non fonction refuse", W.RegisterSlot("__vxl_selftest_y", { provider = "__vxl_test_a",
        kind = "appearance", yield = "oui" }) == nil)
  W.in_scene = true
  W.equipped[ASLOT] = "dlc"
  check("appearance : rien pendant une scene", W.Sync(ASLOT, "autotest") == "scene")
  W.in_scene = false
  W.equipped[ASLOT] = nil
  check("tenue : sans pieces refusee", O.Register("__vxl_t0", { provider = "__vxl_test_a", parts = {} }) == nil)
  check("tenue : 'none' reserve", O.Register("none", { provider = "__vxl_test_a", parts = { x = "y" } }) == nil)
  check("tenue : declaree", O.Register("__vxl_t1", { provider = "__vxl_test_a", actor = "ciri",
        parts = { [SLOT] = "v1", [ASLOT] = "dlc" } }) == true)
  check("tenue : autre fournisseur, meme nom refuse", O.Register("__vxl_t1", { provider = "__vxl_test_b",
        parts = { [SLOT] = "v1" } }) == nil)
  check("tenue : piece absente -> incomplete", O.Register("__vxl_t2", { provider = "__vxl_test_a",
        parts = { slot_absent = "v" } }) == true and O.Wear("__vxl_t2") == nil)
  local saved_eq = { [SLOT] = W.equipped[SLOT], [ASLOT] = W.equipped[ASLOT] }
  local real_save = W.Save
  W.Save = function() return true end     -- l'autotest n'ecrit jamais le profil
  Actor.current = function() return "ciri", "W3ReplacerCiri", {} end
  check("tenue : portee = pieces equipees", O.Wear("__vxl_t1") == true and W.equipped[SLOT] == "v1"
        and W.equipped[ASLOT] == "dlc" and O.Worn("ciri") == "__vxl_t1")
  check("tenue : none retire les pieces", O.Wear("none") == true and W.equipped[SLOT] == nil
        and W.equipped[ASLOT] == nil and O.Worn("ciri") == nil)
  Actor.current, W.Save = real_current, real_save
  W.equipped[SLOT], W.equipped[ASLOT] = saved_eq[SLOT], saved_eq[ASLOT]
  for _, n in ipairs({ "__vxl_t1", "__vxl_t2" }) do O.list[n] = nil end
  for i = #O.order, 1, -1 do if O.order[i]:find("^__vxl_") then table.remove(O.order, i) end end
  W.RemoveSlot(ASLOT)
  W.slots[SLOT].warned = { x = true }
  W.ResetActor()
  check("ResetActor vide les avertissements", next(W.slots[SLOT].warned) == nil)
  W.RemoveSlot(SLOT)
  -- Resolver (fonctions pures)
  check("hysteresis : entre a 0.50", R.step(false, 0.50, 0.50, 0.45) == true)
  check("hysteresis : reste actif a 0.47", R.step(true, 0.47, 0.50, 0.45) == true)
  check("hysteresis : sort a 0.44", R.step(true, 0.44, 0.50, 0.45) == false)
  local vars = { var_joueur = true, var_etat = true }
  local sts = { haut = { name = "haut", priority = 50 }, bas = { name = "bas", priority = 10 } }
  local pfs = { haut = { name = "ph", equip = { slot_x = "var_etat" } }, bas = { name = "pb", equip = { slot_x = "var_joueur" } } }
  local function pick(v, c, act) return R.Pick("slot_x", v, c, sts, act, function(n) return pfs[n] end) end
  check("etat actif > joueur", pick(vars, "var_joueur", { haut = true }) == "var_etat")
  check("priorite entre etats", pick(vars, nil, { haut = true, bas = true }) == "var_etat")
  check("joueur sans etat", pick(vars, "var_joueur", {}) == "var_joueur")
  check("defaut = origine", pick(vars, nil, {}) == nil)
  check("etat ignore si variante absente", pick({ var_joueur = true }, "var_joueur", { haut = true }) == "var_joueur")
  check("etat sans profil : choix du joueur",
        R.Pick("slot_x", vars, "var_joueur", sts, { haut = true }, function() return nil end) == "var_joueur")
  -- Profils (M3.4) sur un etat temporaire
  local ST = "__vxl_etat"
  local cond = { value = "__vxl_val", enter = 0.5, exit = 0.45 }
  local inst = { var_a = true, var_b = true }
  local function h(_, v) return inst[v] == true end
  check("etat declare sans equip", R.Register(ST, { provider = "__vxl_test_a", when = cond }) == true)
  check("etat partage : meme condition acceptee", R.Register(ST, { provider = "__vxl_test_b", when = cond }) == true)
  check("etat partage : autre condition refusee",
        R.Register(ST, { provider = "__vxl_test_b", when = { value = "__vxl_val", enter = 0.9 } }) == nil)
  check("profil sans equip refuse", PR.Register(ST, "p0", { provider = "__vxl_test_a" }) == nil)
  check("profil 'none' refuse (reserve)", PR.Register(ST, "none", { provider = "__vxl_test_a", slot = "s", variant = "var_a" }) == nil)
  check("profil a (raccourci slot/variant)",
        PR.Register(ST, "pa", { provider = "__vxl_test_a", slot = "slot_x", variant = "var_a", weight = 0 }) == true)
  check("profil b (equip)",
        PR.Register(ST, "pb", { provider = "__vxl_test_b", equip = { slot_x = "var_b" }, weight = 100 }) == true)
  check("profil : meme slot, autre variante, autre fournisseur refuse",
        PR.Register(ST, "pa", { provider = "__vxl_test_b", slot_x = "var_b" }) == nil)
  check("profil compose : un autre fournisseur ajoute un slot (forme a plat)",
        PR.Register(ST, "pa", { provider = "__vxl_test_b", slot_y = "var_c" }) == true
        and PR.by_state[ST].pa.equip.slot_y == "var_c" and PR.by_state[ST].pa.equip.slot_x == "var_a")
  local n, tot = PR.Parts(PR.by_state[ST].pa, h)
  check("profil compose : disponible en partie (1 slot sur 2 installe)", n == 1 and tot == 2
        and PR.Available(PR.by_state[ST].pa, h))
  check("auto = plus fort poids disponible", (PR.Current(ST, h) or {}).name == "pb")
  inst.var_b = nil
  check("auto ignore un profil non installe", (PR.Current(ST, h) or {}).name == "pa")
  inst.var_b = true
  PR.Set(ST, "pa")
  check("manuel > auto", (PR.Current(ST, h) or {}).name == "pa")
  PR.Set(ST, "none")
  check("manuel 'none' : l'etat ne montre rien", PR.Current(ST, h) == nil)
  PR.Set(ST, "p_disparu")
  check("manuel absent -> auto", (PR.Current(ST, h) or {}).name == "pb")
  PR.SetMode(ST, "random")
  inst.var_b = nil
  check("aleatoire : tire parmi les disponibles", PR.Roll(ST, h, function(n) return n end) == "pa"
        and (PR.Current(ST, h) or {}).name == "pa")
  check("mode inconnu refuse", PR.SetMode(ST, "n_importe") == nil)
  local out = PR.ToProfile({})
  check("profil persiste (etat@mode, etat@profile)", out[ST .. "@mode"] == "random" and out[ST .. "@profile"] == "p_disparu")
  R.states[ST], PR.by_state[ST], PR.sel[ST], PR.mode[ST], PR.rolled[ST] = nil, nil, nil, nil, nil
  P.Remove("__vxl_test_a")
  P.Remove("__vxl_test_b")
  -- Contenu installe (informatif : ne depend pas du coeur)
  check("au moins un slot fourni par un pack", #vxl.slots() > 0)
  local text = table.concat(res, "\n")
  for _, l in ipairs(res) do print("[VisualXL] " .. l) end
  return text
end

rawset(_G, "vxl", vxl)
print("[VisualXL] Core " .. VERSION .. " pret (aucun contenu : les packs declarent slots, variantes, etats, profils)")
return vxl
