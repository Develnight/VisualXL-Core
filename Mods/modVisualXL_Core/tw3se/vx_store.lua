-- VisualXL Core - VxStore : le choix du joueur, HORS sauvegarde du jeu.
-- Fichier : Documents\The Witcher 3\visualxl\profile.json   ex. {"eyes": "green"}
-- Un objet JSON plat {slot: variante}. Lu au demarrage du mod, ecrit a chaque Equip / Unequip
-- (w3.fs.write ecrit a cote puis remplace : le fichier reste entier en cas de coupure).
local M = {}

local function profile_dir()
  local docs = w3.fs.folder("documents")
  if not docs then return nil end
  return docs .. "\\The Witcher 3\\visualxl"
end

function M.path()
  local d = profile_dir()
  return d and (d .. "\\profile.json") or nil
end

-- JSON minimal : un seul niveau, cles et valeurs texte.
local function esc(s) return (tostring(s):gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end)) end

local function encode(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  local parts = {}
  for _, k in ipairs(keys) do parts[#parts + 1] = string.format('  "%s": "%s"', esc(k), esc(t[k])) end
  if #parts == 0 then return "{}\n" end
  return "{\n" .. table.concat(parts, ",\n") .. "\n}\n"
end

local function unesc(s) return (s:gsub("\\u(%x%x%x%x)", function(h) return string.char(tonumber(h, 16) % 256) end)) end

local function decode(text)
  local t = {}
  for k, v in tostring(text or ""):gmatch('"([^"]+)"%s*:%s*"([^"]*)"') do t[unesc(k)] = unesc(v) end
  return t
end

-- Lit le profil ; {} s'il n'existe pas encore.
function M.load()
  local p = M.path()
  if not p or not w3.fs.exists(p) then return {} end
  local text, err = w3.fs.read(p)
  if not text then print("[VisualXL] profil illisible : " .. tostring(err)) return {} end
  return decode(text)
end

-- Ecrit le profil (table {slot = variante}).
function M.save(profile)
  local d, p = profile_dir(), M.path()
  if not d then print("[VisualXL] dossier Documents introuvable : profil non ecrit") return false end
  w3.fs.mkdir(d)
  local ok, err = w3.fs.write(p, encode(profile))
  if not ok then print("[VisualXL] profil non ecrit : " .. tostring(err)) return false end
  return true
end

M._encode, M._decode = encode, decode   -- pour l'autotest
return M
