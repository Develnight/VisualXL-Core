-- VisualXL Core - VxActor (1.1) : qui joue ? L'identite du personnage, lue EN DIRECT a chaque appel (aucun cache :
-- pas de fenetre entre theGame.ChangePlayer et le pas suivant du Watchdog).
--   W3PlayerWitcher -> "geralt", W3ReplacerCiri -> "ciri" ; un pack ajoute un autre remplacant par vxl.register_actor.
-- Un slot sans `actor` appartient a Geralt (packs anterieurs a 1.1, ex. EyesPack 1.0.0) ; "any" = tout personnage.
local A = { by_class = { W3PlayerWitcher = "geralt", W3ReplacerCiri = "ciri" } }

A.DEFAULT = "geralt"
A.ANY = "any"

local function valid(s) return type(s) == "string" and s:match("^[%w_]+$") ~= nil end
A.valid = valid

-- Associe une classe de joueur a une identite. Une classe deja associee a une autre identite est refusee.
function A.register(class, id)
  if not valid(class) then return nil, "classe invalide : " .. tostring(class) end
  if not valid(id) or id == A.ANY then return nil, "identite invalide : " .. tostring(id) end
  local old = A.by_class[class]
  if old and old ~= id then return nil, class .. " est deja " .. old end
  A.by_class[class] = id
  return true
end

-- Identite du joueur, sa classe, l'objet joueur ; nil hors partie (menu principal).
-- Classe inconnue : l'identite est le nom de classe en minuscules (aucun slot ne la vise par defaut).
function A.current()
  local pl = w3.player()
  if not pl then return nil end
  local ok, cls = pcall(w3.classof, pl)
  cls = ok and cls and tostring(cls) or "?"
  return A.by_class[cls] or cls:lower(), cls, pl
end

function A.matches(slot_actor, id) return slot_actor == A.ANY or slot_actor == id end

return A
