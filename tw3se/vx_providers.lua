-- VisualXL Core - VxProviders (M3.1) : qui fournit quoi.
-- Chaque pack s'enregistre comme fournisseur ; chaque slot, variante et etat porte son fournisseur.
-- Regles de coexistence (plusieurs packs installes en meme temps) :
--   - un nom de variante est unique dans un slot : un 2e fournisseur qui reprend le meme nom est REFUSE
--     (le premier garde le nom, avertissement qui cite les deux) ; il peut choisir un autre nom ;
--   - le meme fournisseur peut redeclarer ses propres elements (rechargement Lua a chaud) ;
--   - un slot peut etre declare par plusieurs fournisseurs s'ils donnent la meme definition ; le premier en est
--     le proprietaire, les autres s'y rattachent.
local P = { list = {}, order = {} }

local function log(msg) print("[VisualXL] " .. msg) end

-- id = identifiant stable ("LegionEyes", "VisualXL.EyesPack") ; info = {name, version, author, mod}
function P.Register(id, info)
  if type(id) ~= "string" or id == "" or id:find("[%s:]") then
    return nil, "identifiant de fournisseur invalide (pas d'espace ni ':') : " .. tostring(id)
  end
  info = type(info) == "table" and info or {}
  local first = P.list[id] == nil
  P.list[id] = {
    id = id, name = info.name or id, version = info.version or "?", author = info.author or "?",
    mod = info.mod or "?", slots = 0, variants = 0, states = 0, profiles = 0,
  }
  if first then
    P.order[#P.order + 1] = id
    log(string.format("fournisseur %s (%s %s, %s)", id, P.list[id].name, P.list[id].version, P.list[id].mod))
  end
  return id
end

-- Verifie qu'une declaration porte un fournisseur connu. Retourne l'id ou nil, erreur.
function P.Check(def, what)
  local id = type(def) == "table" and def.provider or nil
  if not id then return nil, what .. " sans 'provider' (vxl.register_provider d'abord)" end
  if not P.list[id] then return nil, what .. " : fournisseur inconnu '" .. tostring(id) .. "'" end
  return id
end

function P.Count(id, kind)
  local p = P.list[id]
  if p then p[kind] = (p[kind] or 0) + 1 end
end

-- Retire un fournisseur (autotest seulement).
function P.Remove(id)
  P.list[id] = nil
  for i, v in ipairs(P.order) do if v == id then table.remove(P.order, i) break end end
end

function P.describe()
  local parts = {}
  for _, id in ipairs(P.order) do
    local p = P.list[id]
    parts[#parts + 1] = string.format("%s %s (%d slot, %d variantes, %d etats, %d profils)", id, p.version, p.slots,
      p.variants, p.states, p.profiles)
  end
  return #parts > 0 and table.concat(parts, " ; ") or "aucun"
end

return P
