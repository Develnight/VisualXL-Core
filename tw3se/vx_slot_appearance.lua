-- VisualXL Core - type de slot "appearance" (1.2) : l'apparence entiere d'un personnage (tenue complete du gabarit),
-- posee par ApplyAppearance. Garde-robe virtuelle : aucun objet d'inventaire, choix hors sauvegarde, repose par le
-- Watchdog. Le pack qui declare le slot donne
--   target    = "player", actor = "ciri"        (personnage vise, voir vx_actor)
--   canonical = "ciri_player"                    apparence de repli pour Unequip quand l'origine est inconnue
-- Une variante donne `appearance = "nom"` (nom d'apparence du gabarit du joueur).
-- Jamais pendant une scene (le jeu y impose ses apparences) : avoid_scene.
-- Limite connue : le jeu garde l'apparence courante du joueur dans SA sauvegarde (comme toute apparence posee).
local Actor = require("vx_actor")
local M = {}

local function lower(s) return tostring(s or ""):lower() end

function M.new(name, def)
  if def.target ~= nil and def.target ~= "player" then return nil, "cible non geree : " .. tostring(def.target) end
  if def.actor ~= Actor.ANY and not Actor.valid(def.actor) then return nil, "slot " .. name .. " : actor invalide" end
  local impl = { name = name, kind = "appearance", canonical = def.canonical, match = {}, actor = def.actor,
                 avoid_scene = true }

  -- "Partie" = le joueur lui-meme ; valeur actuelle = son apparence (minuscules).
  function impl.find()
    local id, _, pl = Actor.current()
    if not pl then return nil end
    if not Actor.matches(impl.actor, id) then return nil, nil, "autre personnage" end
    local ok, app = pcall(function() return pl:GetAppearance() end)
    if not ok then return nil, nil, "apparence illisible" end
    return { name = "apparence", entity = pl }, lower(app)
  end

  function impl.apply(part, appearance)
    local ok, err = pcall(function() part.entity:ApplyAppearance(appearance) end)
    if not ok then return false, tostring(err) end
    return true
  end

  return impl
end

return M
