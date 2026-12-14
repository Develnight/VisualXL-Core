-- VisualXL Core - type de slot "part_mesh" : une partie (composant de mesh) d'un personnage, dont on change le mesh
-- avec w3.figure.mesh. Le coeur ne sait RIEN de ce qu'est la partie : le pack qui declare le slot donne
--   target    = "player"                       (seule cible en M3)
--   actor     = "geralt" | "ciri" | "any"      personnage vise (1.1 ; absent = "geralt", voir vx_actor)
--   match     = { [[\he_]], [[\black_he_]] }    morceaux de chemin qui reconnaissent la partie d'origine
--   canonical = [[...\he_01_mg__geralt.w2mesh]] mesh d'origine du jeu (repli pour Unequip)
local Actor = require("vx_actor")
local M = {}

local function lower(s) return tostring(s or ""):lower() end

function M.mesh_path(m)
  if m == nil then return "" end
  if type(m) == "string" then return lower(m) end
  local ok, p = pcall(function() return m:GetPath() end)
  if ok and p then return lower(p) end
  return lower(m)
end

-- Construit l'implementation d'un slot a partir de sa declaration. Retourne impl ou nil, erreur.
function M.new(name, def)
  if def.target ~= nil and def.target ~= "player" then return nil, "cible non geree : " .. tostring(def.target) end
  if type(def.match) ~= "table" or #def.match == 0 then return nil, "slot " .. name .. " sans 'match'" end
  if def.actor ~= Actor.ANY and not Actor.valid(def.actor) then return nil, "slot " .. name .. " : actor invalide" end
  local match = {}
  for i, m in ipairs(def.match) do match[i] = lower(m) end
  local impl = { name = name, kind = "part_mesh", canonical = def.canonical, match = match, actor = def.actor }

  -- La partie du joueur, le chemin de son mesh actuel, et sinon la raison. `ours` = meshes de nos variantes.
  -- Personnage joue different de celui du slot : rien (nil, nil, "autre personnage") -> ni pose ni origine retenue.
  function impl.find(ours)
    local id, _, pl = Actor.current()
    if not pl then return nil end
    if not Actor.matches(impl.actor, id) then return nil, nil, "autre personnage" end
    local ok, parts = pcall(w3.figure.parts, pl)
    if not ok or not parts then return nil end
    for _, part in ipairs(parts) do
      local p = M.mesh_path(part.mesh)
      if ours and ours[p] then return part, p end
      for _, m in ipairs(match) do
        if p:find(m, 1, true) then return part, p end
      end
    end
    return nil
  end

  function impl.apply(part, mesh)
    local ok, err = pcall(w3.figure.mesh, part, mesh)
    if not ok then return false, tostring(err) end
    return true
  end

  return impl
end

return M
