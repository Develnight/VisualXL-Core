-- VisualXL Core - Watchdog (M1 ; M2 : crochet on_step pour le Resolver ; 1.1 : personnage et apparence) : remet ce
-- qui est equipe quand le jeu l'a change.
-- Faits observes (tests du 23/11) : le jeu remet l'oeil d'origine 0,1 a 1 s APRES chaque fin de scene, et apres
-- chaque chargement / nouvelle partie (l'ancien Geralt peut encore exister un instant) ; jamais pendant une scene.
--   - rafale : verification toutes les 0,1 s pendant 3 s apres `scene_end`, 60 s apres `load`
--   - veille : verification toutes les 1 s le reste du temps (barbier, pousse de barbe, cas imprevus)
-- 1.1 : theGame.ChangePlayer (Geralt <-> Ciri, mods de Ciri jouable) n'emet pas `load` : la classe et l'objet joueur
-- sont compares a chaque pas -> ResetActor + rafale de 60 s. ApplyAppearance sur le joueur (tenues, barbier,
-- quetes) -> rafale de 3 s.
local Actor = require("vx_actor")

local WD = { now = 0, burst_until = 0, reason = "veille", since = 0, actor = nil, actor_class = nil }

local STEP, IDLE = 0.1, 1.0
local last_pl = nil

function WD.burst(seconds, reason)
  WD.burst_until = math.max(WD.burst_until, WD.now + seconds)
  WD.reason = reason
end

local function same_object(a, b)
  local ok, eq = pcall(function() return a == b end)
  return ok and eq
end

-- Changement de personnage sans chargement : retourne true s'il y en a eu un.
function WD.check_actor(W)
  local id, cls, pl = Actor.current()
  if not pl then return false end   -- menu, ecran de chargement : on garde la derniere identite
  local changed = last_pl ~= nil and (cls ~= WD.actor_class or not same_object(pl, last_pl))
  if changed then
    print(string.format("[VisualXL] personnage : %s (%s) -> %s (%s)", tostring(WD.actor), tostring(WD.actor_class),
                        tostring(id), tostring(cls)))
    W.ResetActor()
    WD.burst(60, "changement de personnage")
  end
  WD.actor, WD.actor_class, last_pl = id, cls, pl
  return changed
end

-- Rafale apres chaque ApplyAppearance du joueur. Observateur : l'original tourne toujours, son resultat est rendu.
local function hook_appearance()
  if not w3.hook then return end
  local ok, err = pcall(w3.hook, "CAppearanceComponent", "ApplyAppearance", function(self, args, orig)
    local r = orig()
    local okp, mine = pcall(function()
      local pl = w3.player()
      return pl ~= nil and self:GetEntity() == pl
    end)
    if okp and mine then WD.burst(3, "apparence") end
    return r
  end)
  if not ok then print("[VisualXL] crochet ApplyAppearance non pose : " .. tostring(err) .. " (veille 1 s seulement)") end
end

function WD.start(W)
  W.clock = function() return WD.now end
  w3.every(STEP, function()
    WD.now = WD.now + STEP
    WD.since = WD.since + STEP
    WD.check_actor(W)
    if WD.on_step then WD.on_step(STEP) end     -- M2 : lecture des etats + Resolver (peut lancer une rafale)
    local burst = WD.now < WD.burst_until
    if not burst and WD.since < IDLE then return end
    WD.since = 0
    for slot in pairs(W.slots) do W.Sync(slot, burst and WD.reason or "veille") end
  end)
  w3.on("scene_start", function() W.in_scene = true end)
  w3.on("scene_end", function()
    W.in_scene = false
    WD.burst(3, "fin de scene")
  end)
  w3.on("load", function()
    W.ResetActor()
    W.in_scene = false
    last_pl = nil   -- nouvel objet joueur attendu : pas un "changement de personnage"
    WD.burst(60, "chargement")
  end)
  hook_appearance()
  -- mod (re)charge en pleine partie (rechargement Lua a chaud) : reposer tout de suite
  if w3.player() then WD.burst(5, "demarrage") end
end

return WD
