-- VisualXL Core - Watchdog (M1 ; M2 : crochet on_step pour le Resolver) : remet ce qui est equipe quand le jeu l'a change.
-- Faits observes (tests du 23/11) : le jeu remet l'oeil d'origine 0,1 a 1 s APRES chaque fin de scene, et apres
-- chaque chargement / nouvelle partie (l'ancien Geralt peut encore exister un instant) ; jamais pendant une scene.
--   - rafale : verification toutes les 0,1 s pendant 3 s apres `scene_end`, 60 s apres `load`
--   - veille : verification toutes les 1 s le reste du temps (barbier, pousse de barbe, cas imprevus)
local WD = { now = 0, burst_until = 0, reason = "veille", since = 0 }

local STEP, IDLE = 0.1, 1.0

function WD.burst(seconds, reason)
  WD.burst_until = math.max(WD.burst_until, WD.now + seconds)
  WD.reason = reason
end

function WD.start(W)
  W.clock = function() return WD.now end
  w3.every(STEP, function()
    WD.now = WD.now + STEP
    WD.since = WD.since + STEP
    if WD.on_step then WD.on_step(STEP) end     -- M2 : lecture des etats + Resolver (peut lancer une rafale)
    local burst = WD.now < WD.burst_until
    if not burst and WD.since < IDLE then return end
    WD.since = 0
    for slot in pairs(W.slots) do W.Sync(slot, burst and WD.reason or "veille") end
  end)
  w3.on("scene_end", function() WD.burst(3, "fin de scene") end)
  w3.on("load", function()
    W.ResetActor()
    WD.burst(60, "chargement")
  end)
  -- mod (re)charge en pleine partie (rechargement Lua a chaud) : reposer tout de suite
  if w3.player() then WD.burst(5, "demarrage") end
end

return WD
