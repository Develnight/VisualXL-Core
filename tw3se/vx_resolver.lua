-- VisualXL Core - VxResolver (M2 ; fournisseurs M3 ; profils M3.4) : quelle variante montrer.
--     Etat actif (priorite la plus haute dont le profil montre quelque chose dans ce slot)
--       > Choix du joueur (vxl.equip, persiste dans profile.json)
--         > Defaut (rien : l'oeil d'origine du jeu)
-- Un etat ne touche JAMAIS au choix du joueur : quand il retombe, le choix revient tout seul.
-- Ce qu'un etat montre vient de son PROFIL (VxProfileRegistry) : auto / manuel / aleatoire, choisi par le joueur.
--
-- Declaration (equivalent YAML) :
--   state:
--     toxic: {provider: X, label: Toxicite, priority: 50, when: {value: toxicity, enter: 0.50, exit: 0.45}}
--   profile (toxic):
--     w4_black: {provider: X, label: Witcher 4, equip: {eyes: w4_black}, weight: 100}
-- `equip` dans register_state reste accepte : il devient un profil (nom = `profile` ou l'id du fournisseur).
-- Un etat peut etre declare par plusieurs fournisseurs s'ils donnent la MEME condition (valeur, seuils) ;
-- une autre condition sous le meme nom est refusee.
-- `exit` < `enter` = hysteresis : pas de clignotement autour du seuil (defaut : exit = enter - 0.05).
local Providers = require("vx_providers")
local PR = require("vx_profiles")
local R = { states = {}, active = {} }
-- has(slot, variante) : la variante est-elle installee ? (fourni par le coeur, lit la garde-robe)
R.has = function() return false end

local function log(msg) print("[VisualXL] " .. msg) end

function R.Register(name, def)
  if type(name) ~= "string" or name == "" or name:find("[@%s]") then return nil, "nom d'etat invalide : " .. tostring(name) end
  if type(def) ~= "table" or type(def.when) ~= "table" then return nil, "etat mal forme : " .. tostring(name) end
  local pid, perr = Providers.Check(def, "etat " .. tostring(name))
  if not pid then return nil, perr end
  local w = def.when
  if type(w.value) ~= "string" or not tonumber(w.enter) then return nil, "etat sans condition : " .. tostring(name) end
  local enter = tonumber(w.enter)
  local exit = tonumber(w.exit) or (enter - 0.05)
  local old = R.states[name]
  local why
  if old and old.provider ~= pid then
    if old.key ~= w.value or math.abs(old.enter - enter) > 1e-6 or math.abs(old.exit - exit) > 1e-6 then
      log(string.format("etat '%s' de %s refuse (deja fourni par %s avec une autre condition)", name, pid, old.provider))
      return nil, "etat " .. name .. " deja declare par " .. old.provider .. " avec une autre condition"
    end
    why = "rattache a " .. old.provider
  else
    if not old then Providers.Count(pid, "states") end
    R.states[name] = { name = name, provider = pid, label = def.label or (old and old.label) or name,
                       priority = tonumber(def.priority) or 0, key = w.value, enter = enter, exit = exit }
  end
  if type(def.equip) == "table" and next(def.equip) then
    local pname = def.profile or pid
    local ok, perr2 = PR.Register(name, pname, { provider = pid, equip = def.equip, weight = def.weight,
      label = def.profile_label or (Providers.list[pid] and Providers.list[pid].name) or pname })
    if not ok then return nil, perr2 end
  end
  return true, why
end

-- Hysteresis (fonction pure, testee par l'autotest) : nouvel etat actif a partir de l'ancien et de la valeur.
function R.step(active, value, enter, exit)
  if value == nil then return active end
  if active then return value >= exit end
  return value >= enter
end

-- Reevalue tous les etats. Retourne la liste des slots touches par un changement (pour les reposer tout de suite).
function R.Evaluate(feed)
  local touched = {}
  for name, st in pairs(R.states) do
    local was = R.active[name] == true
    local now = R.step(was, feed.get(st.key), st.enter, st.exit)
    if now ~= was then
      R.active[name] = now or nil
      local extra = ""
      if now and PR.mode[name] == "random" then extra = ", tirage : " .. tostring(PR.Roll(name, R.has) or "rien") end
      log(string.format("etat %s %s (%s=%.2f%s)", name, now and "ACTIF" or "fini", st.key, feed.get(st.key) or 0, extra))
      for slot in pairs(PR.SlotsOf(name)) do touched[slot] = true end
    end
  end
  return touched
end

-- Profil utilise par un etat maintenant.
function R.ProfileOf(name) return PR.Current(name, R.has) end

-- Choix final pour un slot (pure si profile_of est fourni) : variante, origine du choix.
--   variants = variantes connues du slot ; choice = choix du joueur (ou nil)
--   profile_of(etat) -> profil {name, equip} ou nil
function R.Pick(slot, variants, choice, states, active, profile_of)
  local best, bestv
  for name, st in pairs(states or R.states) do
    if (active or R.active)[name] then
      local p = (profile_of or R.ProfileOf)(name)
      local v = p and p.equip[slot]
      if v and variants[v] and (not best or st.priority > best.priority) then best, bestv = st, v end
    end
  end
  if best then
    local p = (profile_of or R.ProfileOf)(best.name)
    return bestv, "etat " .. best.name .. " / " .. tostring(p and p.name)
  end
  if choice then return choice, "joueur" end
  return nil, "defaut"
end

function R.describe()
  local parts = {}
  for name, st in pairs(R.states) do
    parts[#parts + 1] = string.format("%s%s(%s>=%.2f)", name, R.active[name] and "*" or "", st.key, st.enter)
  end
  table.sort(parts)
  return #parts > 0 and table.concat(parts, ", ") or "aucun"
end

return R
