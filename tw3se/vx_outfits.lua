-- VisualXL Core - tenues (1.2) : une tenue = un ensemble nomme de variantes de slots d'un meme personnage
-- (ex. corps + cheveux + apparence). Porter une tenue = equiper chacune de ses pieces (choix du joueur, hors
-- sauvegarde) ; rien n'est stocke en plus : la tenue portee se deduit des pieces equipees.
--   O.Register(nom, {provider, label, actor, parts = {slot = variante, ...}})
--   O.Wear(nom | "none") / O.List([actor]) / O.Worn([actor])
local Providers = require("vx_providers")
local Actor = require("vx_actor")

local O = { list = {}, order = {} }
O.NONE = "none"

-- W (garde-robe) est fourni par init.lua.
function O.Register(name, def)
  if type(name) ~= "string" or not name:match("^[%w_]+$") or name == O.NONE then
    return nil, "nom de tenue invalide : " .. tostring(name)
  end
  local pid, err = Providers.Check(def, "tenue " .. name)
  if not pid then return nil, err end
  if type(def.parts) ~= "table" or next(def.parts) == nil then return nil, "tenue " .. name .. " sans pieces" end
  local actor = def.actor or Actor.DEFAULT
  if actor ~= Actor.ANY and not Actor.valid(actor) then return nil, "tenue " .. name .. " : actor invalide" end
  local old = O.list[name]
  if old and old.provider ~= pid then return nil, "tenue " .. name .. " deja fournie par " .. old.provider end
  local parts = {}
  for slot, variant in pairs(def.parts) do parts[slot] = variant end
  if not old then O.order[#O.order + 1] = name end
  O.list[name] = { name = name, label = def.label or name, provider = pid, actor = actor, parts = parts }
  return true
end

-- Pieces manquantes (slot ou variante non declares) : liste de textes ; vide = portable.
function O.Missing(o)
  local miss = {}
  for slot, variant in pairs(o.parts) do
    local s = O.W.slots[slot]
    if not s then miss[#miss + 1] = slot .. " (slot absent)"
    elseif not s.variants[variant] then miss[#miss + 1] = slot .. "=" .. variant .. " (variante absente)" end
  end
  table.sort(miss)
  return miss
end

function O.IsWorn(o)
  for slot, variant in pairs(o.parts) do
    if O.W.equipped[slot] ~= variant then return false end
  end
  return true
end

-- Tenues d'un personnage (toutes si actor absent), dans l'ordre de declaration.
function O.List(actor)
  local out = {}
  for _, name in ipairs(O.order) do
    local o = O.list[name]
    if not actor or o.actor == actor or o.actor == Actor.ANY then
      local miss = O.Missing(o)
      out[#out + 1] = { name = o.name, label = o.label, provider = o.provider, actor = o.actor, parts = o.parts,
                        available = #miss == 0, missing = miss, worn = O.IsWorn(o) }
    end
  end
  return out
end

function O.Worn(actor)
  for _, o in ipairs(O.List(actor)) do if o.worn then return o.name end end
  return nil
end

-- Porte une tenue (toutes ses pieces) ; "none" retire la tenue portee du personnage joue.
function O.Wear(name)
  if name == O.NONE then
    local id = Actor.current()
    local worn = O.Worn(id)
    if not worn then return true, "aucune tenue portee" end
    for slot in pairs(O.list[worn].parts) do O.W.Unequip(slot) end
    return true, "tenue " .. worn .. " retiree"
  end
  local o = O.list[name]
  if not o then return nil, "tenue inconnue : " .. tostring(name) end
  local miss = O.Missing(o)
  if #miss > 0 then return nil, "tenue " .. name .. " incomplete : " .. table.concat(miss, ", ") end
  local done = {}
  for slot, variant in pairs(o.parts) do
    local ok, st = O.W.Equip(slot, variant)
    done[#done + 1] = slot .. "=" .. variant .. (ok and "" or (" refuse : " .. tostring(st)))
  end
  table.sort(done)
  return true, "tenue " .. name .. " : " .. table.concat(done, ", ")
end

return O
