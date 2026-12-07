-- VisualXL Core - VxFeed (M2) : les valeurs du jeu dont dependent les etats, normalisees 0..1.
-- Sources, de la plus forte a la plus faible :
--   1. forcee (developpeur)       vxl.force("toxicity", 0.8) / vxl.unforce("toxicity")
--   2. poussee (autre mod / plugin) vxl.push(cle, valeur), ou le canal "vxl.state" du plugin VisualXL.dll ("k=v;k=v")
--   3. echantillonnee ici          toxicity = w3.stats.get("toxicity") / max
local F = { values = {}, pushed = {}, forced = {} }

local SAMPLE = 0.25   -- secondes entre deux lectures

function F.get(key)
  if F.forced[key] ~= nil then return F.forced[key] end
  if F.pushed[key] ~= nil then return F.pushed[key] end
  return F.values[key]
end

function F.push(key, v) F.pushed[key] = tonumber(v) end
function F.force(key, v) F.forced[key] = tonumber(v) end
function F.unforce(key)
  if key then F.forced[key] = nil else F.forced = {} end
end

-- Change la VRAIE valeur dans le jeu (pour essayer un etat avec ses effets du jeu : veines de toxicite, etc.).
-- frac 0..1 de la valeur max. Seulement pour une statistique du joueur lisible par w3.stats (ex. "toxicity").
-- Retourne true, texte | nil, erreur.
function F.set_game(key, frac)
  frac = math.max(0, math.min(1, tonumber(frac) or 0))
  if not w3.player() then return nil, "pas de joueur (menu principal ?)" end
  local ok, v, vmax = pcall(w3.stats.get, key)
  if not ok or not tonumber(vmax) or tonumber(vmax) <= 0 then return nil, key .. " n'est pas une statistique du jeu" end
  local ok2, err = pcall(w3.stats.set, key, vmax * frac)
  if not ok2 then return nil, tostring(err) end
  F.forced[key] = nil
  F.values[key] = frac
  return true, string.format("%s du jeu = %d %% (avant %.0f / %.0f)", key, math.floor(frac * 100 + 0.5), v or 0, vmax)
end

local function sample()
  if not w3.player() then return end
  local ok, v, vmax = pcall(w3.stats.get, "toxicity")
  if ok and tonumber(v) and tonumber(vmax) and tonumber(vmax) > 0 then
    F.values.toxicity = math.max(0, math.min(1, v / vmax))
  end
end

-- Valeurs envoyees par le plugin C++ (facultatif) : "toxicity=0.420;combat=1.000"
w3.on_message("vxl.state", function(text)
  for k, v in tostring(text or ""):gmatch("([%w_]+)=([%d%.%-]+)") do F.pushed[k] = tonumber(v) end
end)

local since = 0
-- Appele par le Watchdog a chaque pas (0,1 s) ; retourne true si une lecture a eu lieu.
function F.step(dt)
  since = since + dt
  if since < SAMPLE then return false end
  since = 0
  sample()
  return true
end

-- Texte pour le statut : "toxicity=0.12 (force)"
function F.describe()
  local keys, seen = {}, {}
  for _, t in ipairs({ F.values, F.pushed, F.forced }) do
    for k in pairs(t) do if not seen[k] then seen[k] = true keys[#keys + 1] = k end end
  end
  table.sort(keys)
  local parts = {}
  for _, k in ipairs(keys) do
    local src = F.forced[k] ~= nil and " force" or (F.pushed[k] ~= nil and " pousse" or "")
    parts[#parts + 1] = string.format("%s=%.2f%s", k, F.get(k) or 0, src)
  end
  return table.concat(parts, ", ")
end

return F
