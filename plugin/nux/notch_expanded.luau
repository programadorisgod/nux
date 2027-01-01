--!nonstrict
-- Nux v3 ([[layer]] inmutable, opacidad 1.0 inicial, motion ease-out cubic).
-- Todas las pestañas con datos reales y persistencia vía service.luau (ui-prefs.json).

local rawInitTab = tostring(noctalia.state.get("notch_tab") or "media")
local activeTab = rawInitTab
local settingsSub = "water" -- water | gcal | key | notch
local waterSub = "main" -- main | settings
local noteMode = "list" -- list | edit | shortcuts
if rawInitTab == "water-settings" then
  activeTab = "water"; waterSub = "settings"
elseif rawInitTab == "notes-new" then
  activeTab = "notes"; noteMode = "edit"
elseif rawInitTab == "notes-shortcuts" then
  activeTab = "notes"; noteMode = "shortcuts"
elseif rawInitTab == "settings-water" then
elseif rawInitTab == "settings-water" then
  activeTab = "settings"; settingsSub = "water"
elseif rawInitTab == "settings-gcal" then
  activeTab = "settings"; settingsSub = "gcal"
elseif rawInitTab == "settings-key" then
  activeTab = "settings"; settingsSub = "key"
elseif rawInitTab == "settings-notch" then
  activeTab = "settings"; settingsSub = "notch"
end
local pinned = noctalia.state.get("notch_pinned") == true
local askMode = "ask" -- ask | translate
local todoFilter = "pending" -- pending | done

local nowInit = os.date("*t")
local calYear = nowInit.year
local calMonth = nowInit.month
local calSelDate = os.date("%Y-%m-%d")
local calDayPage = 1
local gcalDraft = ""
local gcalInputKey = 0
local gcalEvents = {}
local sysInfo = { cpu_c = 0, acpi_c = 0, gpu_c = 0, ram_used_mb = 0, ram_total_mb = 7840, load1 = "0.00" }

local todoPage = 1
local notePage = 1
local notes = {}
local selectedNoteId = ""
local editingNoteId = ""
local noteTitleDraft = ""
local noteBodyDraft = ""
local noteInputKey = 0
local shortcutOs = "linux" -- linux | windows
local shortcutCopied = ""
local clipPage = 1
local shelfPage = 1
local askPage = 1
local todoInputKey = 0
local clipInputKey = 0
local keyInputKey = 0
local newTodoId = ""
local newTodoAlpha = 1.0
local todoAnimMs = 0
local waterPulseMs = 0
local lastWaterMl = -1

local shellAlpha = 1.0
local shellAnimMode = "idle"
local shellAnimMs = 0
local tabAlpha = 1.0
local tabAnimMs = 0

local clipQuery = ""
local clipItems = {}
local aiOutput = ""
local aiSource = ""
local aiHasReply = false

local function L(es, en)
  return (tostring(noctalia.state.get("cfg_lang") or "es") == "en") and en or es
end

local secretStatus = "Comprobando keyring…"
local secretDraft = ""
local secretMsg = ""

local waterMl = 0
local waterGoal = 2000
local waterStreak = 0
local bottleRem = 750
local bottleMax = 750
local sipsLeft = 3
local refillsToday = 0
local nextInSec = 1500
local refillEta = "--:--"
local waterAuto = true

local pomoRunning = false
local pomoRem = 25 * 60
local pomoTotal = 25 * 60
local pomoSessions = 0
local pomoMode = "focus"
local pomoStep = 1
local focusHist = { days = {}, sessions = {} }
local weather = nil
local media = { playing = false, title = "", artist = "", player = "", pos_s = 0, len_s = 0, vol = 0, muted = false }
local mediaLyric = ""
local battery = { present = false, pct = 100, status = "AC" }
local todos = {}
local shelf = {}

local WIDGET_ORDER = { "system", "water", "focus", "clock", "battery", "moon", "countdown", "prayer" }

local MONTHS_ES = { "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre" }
local WDAYS_ES = { "Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb" }
local WDAYS_HDR = { "L", "M", "X", "J", "V", "S", "D" }

local function getHome() return noctalia.getenv("HOME") or "" end
local function getRuntimeDir() return noctalia.getenv("XDG_RUNTIME_DIR") or "/tmp" end

local function trunc(s, maxLen)
  local str = tostring(s or ""):gsub("[\r\n]+", " ")
  if utf8 and utf8.len and utf8.offset then
    local n = utf8.len(str)
    if n then
      if n <= maxLen then return str end
      local cut = utf8.offset(str, math.max(1, maxLen))
      if cut then return str:sub(1, cut - 1) .. "…" end
    end
  end
  if #str <= maxLen then return str end
  return str:sub(1, math.max(1, maxLen - 1)) .. "…"
end

local function utf8Slice(str, startChar, endChar)
  if utf8 and utf8.len and utf8.offset then
    local b1 = utf8.offset(str, startChar)
    if not b1 then return "" end
    local b2 = utf8.offset(str, endChar + 1)
    return b2 and str:sub(b1, b2 - 1) or str:sub(b1)
  end
  return str:sub(startChar, endChar)
end

local function fmtLiters(ml)
  local v = tonumber(ml) or 0
  if v % 100 == 0 then
    return string.format("%.1f", v / 1000)
  end
  return string.format("%.2f", v / 1000)
end

local function fmtTime(sec)
  local s = math.max(0, math.floor(tonumber(sec) or 0))
  return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

local function sendService(ev, payload)
  noctalia.runAsync({
    "noctalia", "msg", "plugin",
    "programadorisgod/nux:nux-service",
    "all", ev, tostring(payload or ""),
  })
end

local function setPref(k, v)
  sendService("pref-set", k .. "=" .. tostring(v))
end

local function getDims()
  local preset = tostring(noctalia.state.get("cfg_notch_size") or "medium")
  if preset == "small" then return 328, 134, 154
  elseif preset == "large" then return 404, 152, 192 end
  return 352, 140, 166
end

local function getBodyH(h)
  return math.max(94, (tonumber(h) or 140) - 38)
end

local function getShellFill()
  return (noctalia.state.get("cfg_notch_glass") == true) and "#0b0f18df" or "#060608fa"
end

local function nextWidget(cur)
  for i, id in WIDGET_ORDER do
    if id == cur then
      local nxt = WIDGET_ORDER[(i % #WIDGET_ORDER) + 1]
      if nxt == "prayer" and noctalia.state.get("cfg_prayer_enabled") ~= true then
        return WIDGET_ORDER[((i + 1) % #WIDGET_ORDER) + 1]
      end
      return nxt
    end
  end
  return "system"
end

local function syncState()
  waterMl = tonumber(noctalia.state.get("water_ml")) or 0
  waterGoal = tonumber(noctalia.state.get("water_goal")) or 2000
  waterStreak = tonumber(noctalia.state.get("water_streak")) or 0
  bottleRem = tonumber(noctalia.state.get("water_bottle_rem")) or 0
  bottleMax = math.max(200, tonumber(noctalia.state.get("water_bottle_max")) or 750)
  sipsLeft = tonumber(noctalia.state.get("water_sips_left")) or 0
  refillsToday = tonumber(noctalia.state.get("water_refills_today")) or 0
  nextInSec = tonumber(noctalia.state.get("water_next_in_sec")) or 0
  refillEta = tostring(noctalia.state.get("water_refill_eta") or "--:--")
  waterAuto = noctalia.state.get("cfg_water_auto") ~= false

  pomoRunning = noctalia.state.get("pomo_running") == true
  pomoMode = tostring(noctalia.state.get("pomo_mode") or "focus")
  pomoStep = math.max(1, math.min(4, tonumber(noctalia.state.get("pomo_step")) or 1))
  pomoRem = tonumber(noctalia.state.get("pomo_remaining")) or (25 * 60)
  pomoTotal = math.max(60, tonumber(noctalia.state.get("pomo_total")) or (25 * 60))
  pomoSessions = tonumber(noctalia.state.get("pomo_sessions")) or 0

  local fh = noctalia.state.get("focus_hist_json")
  local pfh = fh and noctalia.json.decode(fh)
  if type(pfh) == "table" then focusHist = pfh end
  local wRaw = noctalia.state.get("weather_json")
  weather = (wRaw and noctalia.json.decode(wRaw)) or nil
  local mRaw = noctalia.state.get("media_json")
  local pm = mRaw and noctalia.json.decode(mRaw)
  if type(pm) == "table" then media = pm end
  mediaLyric = tostring(noctalia.state.get("media_lyric") or "")
  local bRaw = noctalia.state.get("battery_json")
  local pb = bRaw and noctalia.json.decode(bRaw)
  if type(pb) == "table" then battery = pb end
  local tRaw = noctalia.state.get("todos_json")
  local pt = tRaw and noctalia.json.decode(tRaw)
  todos = type(pt) == "table" and pt or {}
  local nRaw = noctalia.state.get("notes_json")
  local pn = nRaw and noctalia.json.decode(nRaw)
  notes = type(pn) == "table" and pn or {}
  if selectedNoteId == "" and #notes > 0 then
    selectedNoteId = tostring(notes[1].id or "")
  end
  local sRaw = noctalia.state.get("shelf_json")
  local ps = sRaw and noctalia.json.decode(sRaw)
  shelf = type(ps) == "table" and ps or {}
  local gcRaw = noctalia.state.get("gcal_events_json")
  local pgc = gcRaw and noctalia.json.decode(gcRaw)
  gcalEvents = type(pgc) == "table" and pgc or {}
  local sysRaw = noctalia.state.get("sys_json")
  local psys = sysRaw and noctalia.json.decode(sysRaw)
  if type(psys) == "table" then sysInfo = psys end
end

local function saveGcalUrl()
  local clean = noctalia.string.trim(gcalDraft or "")
  if clean == "" then return end
  local tmp = getRuntimeDir() .. "/.nux-gcal-" .. tostring(os.time()) .. "-" .. tostring(math.random(10000, 99999))
  local ok = noctalia.writeFile(tmp, clean)
  gcalDraft = ""
  gcalInputKey += 1
  if ok then
    noctalia.state.set("gcal_status", "Guardando cifrada…")
    sendService("gcal-save-file", tmp)
  end
  render()
end

local function refreshClip(query)
  local argv = { getHome() .. "/.local/bin/nux-clip", "list", "--limit", "20" }
  local q = noctalia.string.trim(query or "")
  if q ~= "" then table.insert(argv, "--query"); table.insert(argv, q) end
  noctalia.runAsync(argv, function(res)
    if res.exitCode == 0 then
      local parsed = noctalia.json.decode(res.stdout)
      if parsed and parsed.ok and type(parsed.items) == "table" then
        clipItems = parsed.items
        clipPage = 1
      end
    end
    render()
  end)
end

local function refreshSecretStatus()
  noctalia.runAsync({ getHome() .. "/.local/bin/nux-ai-router", "secret", "status" }, function(res)
    local parsed = noctalia.json.decode(res.stdout or "")
    if parsed and parsed.ok and parsed.configured then
      secretStatus = "Keyring OK · " .. tostring(parsed.masked or "••••")
    elseif parsed and parsed.ok then
      secretStatus = "Sin clave · Secret Service listo"
    else
      secretStatus = trunc((parsed and parsed.error) or "Secret Service no disponible", 74)
    end
    render()
  end)
end

local function saveSecretKey()
  local clean = noctalia.string.trim(secretDraft or "")
  if clean == "" then secretMsg = "Pega tu clave primero."; render(); return end
  local tmp = getRuntimeDir() .. "/.nux-gem-" .. tostring(os.time()) .. "-" .. tostring(math.random(10000, 99999))
  local ok, err = noctalia.writeFile(tmp, clean)
  secretDraft = ""
  keyInputKey += 1
  if not ok then secretMsg = "Error: " .. tostring(err or ""); render(); return end
  secretMsg = "Guardando cifrada…"
  render()
  noctalia.runAsync({ getHome() .. "/.local/bin/nux-ai-router", "secret", "set", "--file", tmp }, function(res)
    local parsed = noctalia.json.decode(res.stdout or "")
    if parsed and parsed.ok then
      secretMsg = "Guardada: " .. tostring(parsed.masked or "••••")
      refreshSecretStatus()
    else
      secretMsg = trunc((parsed and parsed.error) or "Error guardando clave", 46)
      render()
    end
  end)
end

local function testSecretKey()
  secretMsg = "Probando Gemini…"
  render()
  noctalia.runAsync({ getHome() .. "/.local/bin/nux-ai-router", "secret", "test" }, function(res)
    local parsed = noctalia.json.decode(res.stdout or "")
    secretMsg = (parsed and parsed.ok) and ("OK · 200 en " .. tostring(parsed.latency_ms or 0) .. " ms") or ("Error: " .. trunc((parsed and parsed.error) or "inválida", 40))
    render()
  end)
end

local function deleteSecretKey()
  noctalia.runAsync({ getHome() .. "/.local/bin/nux-ai-router", "secret", "delete" }, function(res)
    local parsed = noctalia.json.decode(res.stdout or "")
    secretMsg = (parsed and parsed.ok) and "Clave eliminada." or "No se pudo eliminar."
    refreshSecretStatus()
  end)
end

local function safeEvalMath(expr)
  local s = (expr or ""):gsub("%s+", ""):gsub("=$", "")
  if s == "" or #s > 96 or not s:match("^[%d%+%-%*/%(%)%.%^]+$") then return nil end
  local pos = 1
  local parseExpr
  local function peek() return s:sub(pos, pos) end
  local function parseNum()
    local a, b = s:find("^%d*%.?%d+", pos)
    if not a then return nil end
    local num = tonumber(s:sub(a, b))
    if not num then return nil end
    pos = b + 1
    return num
  end
  local function parsePrimary()
    if peek() == "(" then
      pos += 1
      local v = parseExpr()
      if not v or peek() ~= ")" then return nil end
      pos += 1
      return v
    end
    return parseNum()
  end
  local function parseUnary()
    local ch = peek()
    if ch == "+" then pos += 1; return parseUnary()
    elseif ch == "-" then pos += 1; local v = parseUnary(); return v and -v or nil end
    return parsePrimary()
  end
  local function parsePow()
    local base = parseUnary()
    if not base then return nil end
    if peek() == "^" then
      pos += 1
      local exp = parsePow()
      if not exp or math.abs(exp) > 100 then return nil end
      return base ^ exp
    end
    return base
  end
  local function parseTerm()
    local left = parsePow()
    if not left then return nil end
    while true do
      local ch = peek()
      if ch == "*" then pos += 1; local r = parsePow(); if not r then return nil end; left *= r
      elseif ch == "/" then pos += 1; local r = parsePow(); if not r or r == 0 then return nil end; left /= r
      else break end
    end
    return left
  end
  parseExpr = function()
    local left = parseTerm()
    if not left then return nil end
    while true do
      local ch = peek()
      if ch == "+" then pos += 1; local r = parseTerm(); if not r then return nil end; left += r
      elseif ch == "-" then pos += 1; local r = parseTerm(); if not r then return nil end; left -= r
      else break end
    end
    return left
  end
  local res = parseExpr()
  if not res or pos <= #s or res ~= res or math.abs(res) == math.huge then return nil end
  return res
end

local function evalQuick(input)
  local q = noctalia.string.trim(input or "")
  if q == "" then return nil end
  local amountStr, fromCur, toCur = q:match("^([%d%.]+)%s*([a-zA-Z]+)%s+to%s+([a-zA-Z]+)%s*=?$")
  if amountStr then
    local amt = tonumber(amountStr)
    local raw = noctalia.state.get("fx_json")
    local fx = raw and noctalia.json.decode(raw)
    if amt and fx and fx.rates and fx.rates[fromCur:upper()] and fx.rates[toCur:upper()] then
      local res = (amt / fx.rates[fromCur:upper()]) * fx.rates[toCur:upper()]
      return string.format("%.2f %s = %.2f %s", amt, fromCur:upper(), res, toCur:upper()), "fx-cache"
    end
  end
  local val = safeEvalMath(q)
  if val then return "= " .. tostring(val), "quick-math" end
  return nil
end

-- ── Cálculos locales para Widgets ────────────────────────────────────────────
local function moonInfo()
  local synodic = 29.53058867 * 86400
  local phase = ((os.time() - 947182440) % synodic) / synodic
  local lit = math.floor(((1 - math.cos(phase * 2 * math.pi)) / 2) * 100 + 0.5)
  local name = "New Moon"
  if phase < 0.06 or phase >= 0.94 then name = "New Moon"
  elseif phase < 0.22 then name = "Waxing Crescent"
  elseif phase < 0.28 then name = "First Quarter"
  elseif phase < 0.44 then name = "Waxing Gibbous"
  elseif phase < 0.56 then name = "Full Moon"
  elseif phase < 0.72 then name = "Waning Gibbous"
  elseif phase < 0.78 then name = "Last Quarter"
  else name = "Waning Crescent" end
  return name, lit, math.floor((((0.5 - phase) % 1) * 29.53) + 0.5)
end

local function prayerApprox()
  local mins = (tonumber(os.date("%H")) or 12) * 60 + (tonumber(os.date("%M")) or 0)
  local sched = { { "Fajr", 305 }, { "Dhuhr", 730 }, { "Asr", 925 }, { "Maghrib", 1085 }, { "Isha", 1160 } }
  for i, p in sched do
    if mins < p[2] then
      local prev = (i > 1) and sched[i - 1][2] or (1160 - 1440)
      local span = math.max(1, p[2] - prev)
      local prog = math.max(0.03, math.min(1, (mins - prev) / span))
      local d = p[2] - mins
      return p[1], string.format("%02d:%02d", math.floor(p[2] / 60), p[2] % 60), string.format("%s %dh %dm", L("en", "in"), math.floor(d / 60), d % 60), prog
    end
  end
  local span = (1440 + 305) - 1160
  local prog = math.max(0.03, math.min(1, (mins - 1160) / span))
  local d = (1440 - mins) + 305
  return "Fajr", "05:05", string.format("%s %dh %dm", L("en", "in"), math.floor(d / 60), d % 60), prog
end

local function newYearCountdown()
  local y = (tonumber(os.date("%Y")) or 2026) + 1
  local target = os.time({ year = y, month = 1, day = 1, hour = 0, min = 0, sec = 0 })
  local days = math.max(0, math.ceil((target - os.time()) / 86400))
  return days, math.max(0, math.min(1, (365 - days) / 365)), tostring(y)
end

local function worldTime(offsetHours)
  local utc = os.date("!*t")
  return string.format("%02d:%02d", (utc.hour + offsetHours) % 24, utc.min)
end

-- ── Motion 60 FPS (ease-out cubic, 0% CPU en reposo) ─────────────────────────
local function easeOutCubic(t)
  local inv = 1 - math.max(0, math.min(1, t))
  return 1 - inv * inv * inv
end

local function kickFrameTick() layer.setNeedsFrameTick(true) end

local function triggerTabAnim()
  tabAlpha = 0.35
  tabAnimMs = 1
  kickFrameTick()
end

function onFrameTick(deltaMs)
  local dt = math.min(50, tonumber(deltaMs) or 16)
  local active = false
  if shellAnimMode == "out" then
    shellAnimMs += dt
    local p = shellAnimMs / 115
    if p >= 1 then shellAlpha = 0.0; shellAnimMode = "idle"
    else shellAlpha = 1.0 - (p * p); active = true end
  elseif shellAnimMode == "in" then
    shellAnimMs += dt
    local p = shellAnimMs / 120
    if p >= 1 then shellAlpha = 1.0; shellAnimMode = "idle"
    else shellAlpha = 0.35 + 0.65 * easeOutCubic(p); active = true end
  end
  if tabAnimMs > 0 then
    tabAnimMs += dt
    local p = tabAnimMs / 140
    if p >= 1 then tabAlpha = 1.0; tabAnimMs = 0
    else tabAlpha = 0.35 + 0.65 * easeOutCubic(p); active = true end
  end
  if todoAnimMs > 0 then
    todoAnimMs += dt
    local p = todoAnimMs / 160
    if p >= 1 then newTodoAlpha = 1.0; todoAnimMs = 0; newTodoId = ""
    else newTodoAlpha = 0.35 + 0.65 * easeOutCubic(p); active = true end
  end
  if waterPulseMs > 0 then
    waterPulseMs += dt
    if waterPulseMs >= 520 then waterPulseMs = 0
    else active = true end
  end
  render()
  if not active then layer.setNeedsFrameTick(false) end
end

local function tabBtn(id, glyph, tip)
  local active = activeTab == id
  return ui.row({
    radius = 6,
    fill = active and "#1f2937" or "#00000000",
    paddingH = 3,
    paddingV = 2,
    align = "center",
    tooltip = tip,
    onClick = function()
      if activeTab ~= id then
        activeTab = id
        noctalia.state.set("notch_tab", id)
        triggerTabAnim()
        if id == "shelf" then refreshClip(clipQuery)
        elseif id == "settings" then refreshSecretStatus() end
      end
      render()
    end,
  }, {
    ui.glyph({ name = glyph, size = 12, color = active and "#f8fafc" or "#6b7280" }),
  })
end

local function miniPill(key, text, active, onClickFn, opts)
  local o = opts or {}
  local h = o.h or 18
  local fill = o.fill or (active and "#1d8cf8" or "#181c24")
  local border = o.border or (active and "#38bdf8" or "#ffffff16")
  local color = o.color or (active and "#f8fafc" or "#cbd5e1")
  local kids = {}
  if o.glyph then
    table.insert(kids, ui.glyph({ name = o.glyph, size = o.glyphSize or 9, color = o.glyphColor or color }))
  end
  if text and text ~= "" then
    table.insert(kids, ui.label({ text = text, fontSize = o.fontSize or 8, fontWeight = active and "bold" or "normal", color = color }))
  end
  return ui.row({
    key = key,
    height = h,
    paddingH = o.padH or 7,
    gap = 3,
    radius = o.radius or math.floor(h / 2),
    fill = fill,
    border = border,
    borderWidth = 1,
    align = "center",
    justify = "center",
    tooltip = o.tooltip,
    onClick = onClickFn,
  }, kids)
end

local function miniIcon(key, glyph, onClickFn, opts)
  local o = opts or {}
  local sz = o.box or 16
  local active = o.active == true
  local inner = ui.glyph({ name = glyph, size = o.size or 10, color = o.color or (active and "#f8fafc" or "#94a3b8") })
  local kids = (o.padLeft and o.padLeft > 0)
    and { ui.box({ width = o.padLeft, height = 1 }), inner }
    or { inner }
  return ui.row({
    key = key,
    width = sz,
    height = sz,
    gap = 0,
    radius = o.radius or math.floor(sz / 2),
    fill = o.fill or (active and "#1d8cf8" or "#00000000"),
    border = o.border or (active and "#38bdf8" or "#00000000"),
    borderWidth = (o.border or active) and 1 or 0,
    align = "center",
    justify = "center",
    tooltip = o.tooltip,
    onClick = onClickFn,
  }, kids)
end

local function darkCard(w, h, children, onClickFn)
  return ui.column({
    width = w,
    height = h,
    padding = 6,
    gap = 3,
    radius = 12,
    fill = "#12151cff",
    border = "#ffffff18",
    borderWidth = 1,
    onClick = onClickFn,
  }, children)
end

-- ── Widgets interactivos (datos reales, cero barras ficticias) ───────────────
local function renderWidgetCard(kind, cardW, slotKey, bodyH)
  local cardH = bodyH or 102
  local header = ui.row({ justify = "space_between", align = "center", height = 13 }, {
    ui.label({ text = kind:upper(), fontSize = 8, fontWeight = "bold", color = "#6b7280" }),
    miniIcon("w-sw-" .. slotKey, "arrows-exchange", function()
      local nxt = nextWidget(kind)
      setPref(slotKey == "a" and "widget_slot_a" or "widget_slot_b", nxt)
    end, { box = 14, size = 9, color = "#64748b", tooltip = "Cambiar widget" }),
  })

  if kind == "system" then
    local usedG = (tonumber(sysInfo.ram_used_mb) or 0) / 1024
    local totG = math.max(1, (tonumber(sysInfo.ram_total_mb) or 7840) / 1024)
    local ramPct = math.max(0, math.min(1, usedG / totG))
    local cpuC = tonumber(sysInfo.cpu_c) or 0
    local cpuPct = tonumber(sysInfo.cpu_pct) or 0
    local acpiC = tonumber(sysInfo.acpi_c) or 0
    local gpuC = tonumber(sysInfo.gpu_c) or 0
    local secTemp = gpuC > 0 and ("GPU " .. tostring(gpuC) .. "°") or ("ACPI " .. tostring(acpiC) .. "°")
    local cpuBar = math.max(0.04, math.min(1, cpuPct / 100))
    local dUsed = tonumber(sysInfo.disk_used_g) or 0
    local dTot = math.max(1, tonumber(sysInfo.disk_total_g) or 1)
    local dPct = tonumber(sysInfo.disk_pct) or math.floor((dUsed / dTot) * 100)
    local dBar = math.max(0.04, math.min(1, dPct / 100))
    local netIface = tostring(sysInfo.net_iface or "offline")
    local rxK = tonumber(sysInfo.net_rx_kbs) or 0
    local txK = tonumber(sysInfo.net_tx_kbs) or 0
    local function fmtRate(k)
      if k >= 1024 then return string.format("%.1fM", k / 1024) end
      return string.format("%dK", k)
    end
    return ui.column({
      width = cardW,
      height = cardH,
      paddingH = 7,
      paddingV = 5,
      gap = 2,
      radius = 12,
      fill = "#12151cff",
      border = "#ffffff18",
      borderWidth = 1,
      justify = "space_between",
      onClick = function() noctalia.runAsync({ "kitty", "-e", "btop" }) end,
    }, {
      ui.row({ height = 12, justify = "space_between", align = "center" }, {
        ui.row({ gap = 3, align = "center" }, {
          ui.label({ text = "SYS", fontSize = 8, fontWeight = "bold", color = "#6b7280" }),
          ui.label({ text = secTemp .. " · " .. tostring(sysInfo.load1 or "0.0"), fontSize = 7, color = "#64748b" }),
        }),
        miniIcon("w-sw-sys-" .. slotKey, "arrows-exchange", function()
          local nxt = nextWidget(kind)
          setPref(slotKey == "a" and "widget_slot_a" or "widget_slot_b", nxt)
        end, { box = 14, size = 9, color = "#64748b", tooltip = "Cambiar widget" }),
      }),
      ui.column({ gap = 1 }, {
        ui.row({ justify = "space_between", align = "center" }, {
          ui.label({ text = string.format("CPU %d°C", cpuC), fontSize = 9, fontWeight = "bold", color = cpuC >= 78 and "#f87171" or "#f8fafc" }),
          ui.label({ text = tostring(cpuPct) .. "%", fontSize = 8, color = "#94a3b8" }),
        }),
        ui.progress({ progress = cpuBar, height = 3, radius = 2, fill = cpuC >= 78 and "#f87171" or "#38bdf8", track = "#ffffff1c" }),
      }),
      ui.column({ gap = 1 }, {
        ui.row({ justify = "space_between", align = "center" }, {
          ui.label({ text = string.format("RAM %.1f/%.1fG", usedG, totG), fontSize = 9, fontWeight = "bold", color = "#e2e8f0" }),
          ui.label({ text = tostring(math.floor(ramPct * 100)) .. "%", fontSize = 8, color = "#94a3b8" }),
        }),
        ui.progress({ progress = ramPct, height = 3, radius = 2, fill = ramPct > 0.85 and "#f59e0b" or "#a78bfa", track = "#ffffff1c" }),
      }),
      ui.column({ gap = 1 }, {
        ui.row({ justify = "space_between", align = "center" }, {
          ui.label({ text = string.format("Disco %d/%dG", dUsed, dTot), fontSize = 9, fontWeight = "bold", color = "#e2e8f0" }),
          ui.label({ text = tostring(dPct) .. "%", fontSize = 8, color = "#94a3b8" }),
        }),
        ui.progress({ progress = dBar, height = 3, radius = 2, fill = dPct > 85 and "#f87171" or "#22c55e", track = "#ffffff1c" }),
      }),
      ui.row({ height = 12, justify = "space_between", align = "center" }, {
        ui.row({ gap = 3, align = "center" }, {
          ui.glyph({ name = "network", size = 9, color = netIface == "offline" and "#f87171" or "#38bdf8" }),
          ui.label({ text = trunc(netIface, 7), fontSize = 8, color = "#cbd5e1" }),
        }),
        ui.label({ text = "↓" .. fmtRate(rxK) .. " ↑" .. fmtRate(txK), fontSize = 8, fontWeight = "bold", color = "#7dd3fc" }),
      }),
    })
  elseif kind == "water" then
    local ratio = math.max(0, math.min(1, waterMl / math.max(1, waterGoal)))
    local bRatio = math.max(0, math.min(1, bottleRem / bottleMax))
    local litDots = math.floor(ratio * 8 + 0.5)
    local dots = {}
    for i = 1, 8 do table.insert(dots, ui.box({ width = 10, height = 6, radius = 3, fill = i <= litDots and "#28b6f6" or "#263042" })) end
    return darkCard(cardW, cardH, {
      header,
      ui.row({ gap = 7, align = "center", flexGrow = 1 }, {
        ui.column({ width = 24, height = 48, radius = 6, fill = "#162235", border = sipsLeft == 0 and "#f59e0b" or "#28b6f666", borderWidth = 1, justify = "end", padding = 2 }, {
          ui.box({ width = 18, height = math.max(4, math.floor(bRatio * 40)), radius = 4, fill = sipsLeft == 0 and "#f59e0b" or "#28b6f6" }),
        }),
        ui.column({ gap = 3, flexGrow = 1 }, {
          ui.label({ text = fmtLiters(waterMl) .. " L", fontSize = 18, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = string.format("%d/%d · %dm", bottleRem, bottleMax, math.max(0, math.floor(nextInSec / 60))), fontSize = 8, color = "#94a3b8" }),
          ui.row({ gap = 2 }, dots),
        }),
      }),
    }, function() activeTab = "water"; triggerTabAnim(); render() end)
  elseif kind == "focus" then
    local daysMap = focusHist.days or {}
    local today = os.date("%Y-%m-%d")
    local minsToday = tonumber(daysMap[today]) or 0
    local sessToday = tonumber((focusHist.sessions or {})[today]) or pomoSessions
    local bars = {}
    local maxM = 30
    local rawVals = {}
    for d = 6, 0, -1 do
      local k = os.date("%Y-%m-%d", os.time() - d * 86400)
      local v = tonumber(daysMap[k]) or 0
      table.insert(rawVals, v)
      if v > maxM then maxM = v end
    end
    for i = 1, 7 do
      local v = rawVals[i]
      local bh = v > 0 and math.max(5, math.floor((v / maxM) * 34)) or 3
      table.insert(bars, ui.box({ width = 6, height = bh, radius = 2, fill = (i == 7 and v > 0) and "#a78bfa" or (v > 0 and "#5b4f8c" or "#262a36") }))
    end
    return darkCard(cardW, cardH, {
      header,
      ui.row({ justify = "space_between", align = "end", flexGrow = 1 }, {
        ui.column({ gap = 1 }, {
          ui.label({ text = string.format("%dh %dm", math.floor(minsToday / 60), minsToday % 60), fontSize = 15, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = tostring(sessToday) .. " ses. · 7 d", fontSize = 8, color = "#94a3b8" }),
        }),
        ui.row({ gap = 3, align = "end", height = 36 }, bars),
      }),
    }, function() activeTab = "focus"; triggerTabAnim(); render() end)
  elseif kind == "clock" then
    return darkCard(cardW, cardH, {
      header,
      ui.column({ gap = 5, justify = "center", flexGrow = 1 }, {
        ui.row({ justify = "space_between", align = "center" }, {
          ui.column({ gap = 0 }, { ui.label({ text = "Londres", fontSize = 9, fontWeight = "bold", color = "#f8fafc" }), ui.label({ text = "UTC+0", fontSize = 7, color = "#64748b" }) }),
          ui.label({ text = worldTime(0), fontSize = 15, fontWeight = "bold", color = "#e2e8f0" }),
        }),
        ui.row({ justify = "space_between", align = "center" }, {
          ui.column({ gap = 0 }, { ui.label({ text = "Tokio", fontSize = 9, fontWeight = "bold", color = "#f8fafc" }), ui.label({ text = "UTC+9", fontSize = 7, color = "#64748b" }) }),
          ui.label({ text = worldTime(9), fontSize = 15, fontWeight = "bold", color = "#e2e8f0" }),
        }),
      }),
    })
  elseif kind == "battery" then
    local pct = tonumber(battery.pct) or 100
    local isAc = battery.present ~= true
    return darkCard(cardW, cardH, {
      header,
      ui.row({ gap = 10, align = "center", flexGrow = 1 }, {
        ui.row({ width = 42, height = 42, radius = 21, fill = "#0c1f14", border = "#22c55e", borderWidth = 3, align = "center", justify = "center" }, {
          ui.glyph({ name = isAc and "plug" or "bolt", size = 15, color = "#4ade80" }),
        }),
        ui.column({ gap = 1 }, {
          ui.label({ text = isAc and "AC" or (tostring(pct) .. "%"), fontSize = 16, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = isAc and "Conectado" or tostring(battery.status or ""), fontSize = 8, color = "#4ade80" }),
        }),
      }),
    })
  elseif kind == "moon" then
    local mName, mLit, mDays = moonInfo()
    return darkCard(cardW, cardH, {
      header,
      ui.row({ gap = 10, align = "center", flexGrow = 1 }, {
        ui.box({ width = 36, height = 36, radius = 18, fill = "#efe9d8", border = "#64748b44", borderWidth = 1 }),
        ui.column({ gap = 1 }, {
          ui.label({ text = mName, fontSize = 10, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = tostring(mLit) .. "% iluminada", fontSize = 8, color = "#cbd5e1" }),
          ui.label({ text = "Llena en " .. tostring(mDays) .. " d", fontSize = 8, color = "#64748b" }),
        }),
      }),
    })
  elseif kind == "countdown" then
    local days, pct, yr = newYearCountdown()
    return darkCard(cardW, cardH, {
      header,
      ui.row({ gap = 8, align = "center", flexGrow = 1 }, {
        ui.row({ width = 42, height = 36, radius = 8, fill = "#1e1b2e", align = "center", justify = "center" }, {
          ui.label({ text = tostring(days), fontSize = 16, fontWeight = "bold", color = "#c4b5fd" }),
        }),
        ui.column({ gap = 1 }, {
          ui.label({ text = "días", fontSize = 10, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = "para " .. yr, fontSize = 8, color = "#94a3b8" }),
        }),
      }),
      ui.progress({ progress = pct, height = 4, radius = 2, fill = "#a78bfa", track = "#ffffff1e" }),
    })
  else
    local pName, pTime, pIn, pProg = prayerApprox()
    return darkCard(cardW, cardH, {
      header,
      ui.column({ gap = 1, flexGrow = 1, justify = "center" }, {
        ui.label({ text = pName, fontSize = 15, fontWeight = "bold", color = "#f8fafc" }),
        ui.label({ text = pTime, fontSize = 10, color = "#e2e8f0" }),
        ui.label({ text = pIn, fontSize = 8, color = "#38bdf8" }),
      }),
      ui.progress({ progress = pProg, height = 3, radius = 2, fill = "#38bdf8", track = "#ffffff1e" }),
    })
  end
end

-- ── Vistas principales (revisadas y sin datos ficticios) ─────────────────────
local function renderMedia(w)
  local innerW = w - 14
  local hasTrack = media.title and media.title ~= ""
  local posS = tonumber(media.pos_s) or 0
  local lenS = tonumber(media.len_s) or 0
  local prog = lenS > 0 and math.max(0, math.min(1, posS / lenS)) or 0
  local volStr = (media.muted and "Mute" or (tostring(tonumber(media.vol) or 0) .. "%"))
  local tempStr = (weather and weather.temp_c ~= nil) and string.format("%.0f°C", weather.temp_c) or "--°"
  local subLine = mediaLyric ~= "" and trunc(mediaLyric, 40)
    or (lenS > 0 and (fmtTime(posS) .. " / " .. fmtTime(lenS)) or (L("Clima ", "Weather ") .. tempStr .. (weather and weather.city and (" · " .. trunc(tostring(weather.city), 14)) or "")))

  return ui.column({ gap = 5, flexGrow = 1, justify = "space_between" }, {
    ui.row({ gap = 8, align = "center" }, {
      ui.row({ width = 46, height = 46, radius = 12, fill = "#141c2b", border = media.playing and "#38bdf866" or "#ffffff1c", borderWidth = 1, align = "center", justify = "center" }, {
        ui.glyph({ name = media.playing and "disc" or "music", size = 20, color = media.playing and "#38bdf8" or "#64748b" }),
      }),
      ui.column({ gap = 2, flexGrow = 1 }, {
        ui.label({ text = hasTrack and trunc(media.title, 26) or L("Sin reproducción", "Not Playing"), fontWeight = "bold", fontSize = 13, color = "#f8fafc" }),
        ui.label({ text = hasTrack and trunc(media.artist ~= "" and media.artist or media.player, 24) or L("MPRIS en espera", "MPRIS idle"), fontSize = 10, color = "#94a3b8" }),
        ui.label({ text = subLine, fontSize = 9, color = mediaLyric ~= "" and "#7dd3fc" or "#64748b" }),
      }),
      miniIcon("med-ocr", "scan", function() sendService("ocr", "") end, { box = 20, size = 12, color = "#94a3b8", tooltip = "Smart OCR" }),
    }),
    ui.progress({ progress = prog, height = 4, radius = 2, fill = "#38bdf8", track = "#ffffff1a" }),
    ui.row({ justify = "center", align = "center", width = innerW, height = 28, gap = 0 }, {
      ui.row({ width = 96, gap = 2, align = "center", justify = "start" }, {
        miniIcon("med-vdown", "volume-2", function() noctalia.runAsync("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-") end, { box = 18, size = 11, tooltip = L("Bajar volumen", "Volume down") }),
        ui.row({ paddingH = 2, onClick = function() noctalia.runAsync("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle") end, tooltip = L("Silenciar", "Mute") }, {
          ui.label({ text = volStr, fontSize = 9, color = media.muted and "#f87171" or "#94a3b8" }),
        }),
        miniIcon("med-vup", "volume", function() noctalia.runAsync("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+") end, { box = 18, size = 11, tooltip = L("Subir volumen", "Volume up") }),
      }),
      ui.row({ width = innerW - 192, gap = 6, align = "center", justify = "center", height = 28 }, {
        miniIcon("med-prev", "player-skip-back", function() noctalia.runAsync("noctalia msg media previous") end, { box = 20, size = 12, color = "#cbd5e1", tooltip = L("Anterior", "Previous") }),
        miniIcon("med-play", media.playing and "player-pause" or "player-play", function() noctalia.runAsync("noctalia msg media toggle") end, { box = 28, size = 13, radius = 14, active = true, padLeft = media.playing and 0 or 3, fill = "#0c2848", border = "#38bdf8", color = "#e0f2fe", tooltip = media.playing and L("Pausar", "Pause") or L("Reproducir", "Play") }),
        miniIcon("med-next", "player-skip-forward", function() noctalia.runAsync("noctalia msg media next") end, { box = 20, size = 12, color = "#cbd5e1", tooltip = L("Siguiente", "Next") }),
      }),
      ui.row({ width = 96, gap = 3, align = "center", justify = "end" }, {
        miniPill("med-water", fmtLiters(waterMl) .. "L", false, function() sendService("water-add", tostring(noctalia.state.get("water_sip_calc") or noctalia.state.get("cfg_water_sip") or 42)) end, { h = 19, padH = 6, fontSize = 9, glyph = "droplet", glyphSize = 9, glyphColor = "#38bdf8", fill = "#0c2238", border = "#28b6f644", tooltip = L("+1 toma", "+1 sip") }),
        miniIcon("med-wall", "photo", function() noctalia.runAsync("noctalia msg wallpaper-next") end, { box = 18, size = 11, tooltip = L("Siguiente wallpaper", "Next wallpaper") }),
      }),
    }),
  })
end

local function renderFocus(w, bodyH)
  local innerW = w - 14
  local prog = math.max(0, math.min(1, 1 - (pomoRem / pomoTotal)))
  local fMin = tonumber(noctalia.state.get("cfg_focus_min")) or 25
  local sMin = tonumber(noctalia.state.get("cfg_short_min")) or 5
  local lMin = tonumber(noctalia.state.get("cfg_long_min")) or 15
  local step = pomoStep
  local isLong = (pomoMode == "long")
  local isShort = (pomoMode == "short")
  local isBreak = isLong or isShort
  local accent = isBreak and "#34d399" or "#a78bfa"
  local primaryFill = isBreak and "#14533d" or "#7c5cff"
  local primaryBdr = isBreak and "#34d399" or "#a78bfa"

  local phaseHdr
  if isLong then phaseHdr = L("Descanso largo", "Long break")
  elseif isShort then phaseHdr = string.format("%s · %d %s 3", L("Descanso", "Break"), step, L("de", "of"))
  else phaseHdr = string.format("%s · %d %s 4", L("Foco", "Focus"), step, L("de", "of")) end

  local curMin = math.max(1, math.floor((pomoTotal + 30) / 60))
  local statusTxt = pomoRunning and L("Activo", "Running") or (pomoRem < pomoTotal and L("Pausa", "Paused") or L("Listo", "Ready"))

  local roundMin = (4 * fMin) + (3 * sMin) + lMin
  local rh, rm = math.floor(roundMin / 60), roundMin % 60
  local roundTxt
  if rh > 0 and rm > 0 then roundTxt = string.format("%d h %d min · 4 %s", rh, rm, L("sesiones", "sessions"))
  elseif rh > 0 then roundTxt = string.format("%d h · 4 %s", rh, L("sesiones", "sessions"))
  else roundTxt = string.format("%d min · 4 %s", rm, L("sesiones", "sessions")) end

  local function segColor(kind, idx)
    if kind == "focus" then
      if idx < step or (idx == step and isBreak) or isLong then return "#7c5cff"
      elseif idx == step and pomoMode == "focus" then return (pomoRunning or pomoRem < pomoTotal) and "#a78bfa" or "#3d3852"
      else return "#262936" end
    elseif kind == "short" then
      if idx < step or isLong then return "#34d399"
      elseif idx == step and isShort then return "#6ee7b7"
      else return "#262936" end
    else
      if isLong then return "#6ee7b7"
      else return "#262936" end
    end
  end

  local segNodes = {}
  local lblNodes = {}
  for i = 1, 4 do
    local isCur = (pomoMode == "focus" and step == i)
    table.insert(segNodes, ui.row({
      key = "pm-f-" .. tostring(i),
      width = 27,
      height = 5,
      radius = 3,
      fill = segColor("focus", i),
      tooltip = string.format("%s %d", L("Foco", "Focus"), i),
      onClick = function() sendService("pomo-jump", "focus|" .. tostring(i)) end,
    }))
    table.insert(lblNodes, ui.row({ width = 27, justify = "center", align = "center", onClick = function() sendService("pomo-jump", "focus|" .. tostring(i)) end }, {
      ui.label({ text = tostring(i), fontSize = 8, fontWeight = isCur and "bold" or "normal", color = isCur and "#f8fafc" or "#64748b" }),
    }))
    if i < 4 then
      table.insert(segNodes, ui.row({
        key = "pm-s-" .. tostring(i),
        width = 5,
        height = 5,
        radius = 3,
        fill = segColor("short", i),
        tooltip = L("Descanso corto", "Short break"),
        onClick = function() sendService("pomo-jump", "short|" .. tostring(i)) end,
      }))
      table.insert(lblNodes, ui.box({ width = 5, height = 1 }))
    end
  end
  table.insert(segNodes, ui.row({
    key = "pm-long",
    width = 22,
    height = 5,
    radius = 3,
    fill = segColor("long", 1),
    tooltip = L("Descanso largo", "Long break"),
    onClick = function() sendService("pomo-jump", "long") end,
  }))
  table.insert(lblNodes, ui.row({ width = 22, justify = "center", align = "center", onClick = function() sendService("pomo-jump", "long") end }, {
    ui.label({ text = "Long", fontSize = 8, fontWeight = isLong and "bold" or "normal", color = isLong and "#f8fafc" or "#64748b" }),
  }))

  local leftW = 128
  local rightW = innerW - leftW - 29
  return ui.row({ key = "pm-root", width = innerW, height = bodyH, paddingH = 6, gap = 8, align = "center", justify = "space_between" }, {
    ui.column({ key = "pm-left", width = leftW, gap = 3, justify = "center" }, {
      ui.label({ text = phaseHdr, fontSize = 9, color = "#94a3b8" }),
      ui.label({ text = fmtTime(pomoRem), fontSize = 27, fontWeight = "bold", color = "#f8fafc" }),
      ui.row({ gap = 5, align = "center" }, {
        ui.label({ text = tostring(curMin) .. " min", fontSize = 10, fontWeight = "bold", color = "#f1f5f9" }),
        ui.label({ text = statusTxt, fontSize = 10, fontWeight = "bold", color = accent }),
      }),
      ui.box({ width = 1, height = 1 }),
      ui.progress({ progress = prog, height = 3, radius = 2, fill = isBreak and "#34d399" or "#8b5cf6", track = "#262936" }),
    }),
    ui.box({ width = 1, height = 74, fill = "#ffffff14" }),
    ui.column({ key = "pm-right", width = rightW, gap = 8, justify = "center" }, {
      ui.row({ width = rightW, justify = "space_between", align = "center" }, {
        ui.label({ text = L("Esta ronda", "This round"), fontSize = 9, color = "#94a3b8" }),
        ui.row({ gap = 5, align = "center" }, {
          miniPill("foc-go", pomoRunning and L("Pausar", "Pause") or L("Iniciar", "Start"), true, function() sendService(pomoRunning and "pomo-pause" or "pomo-start", "") end, { h = 22, padH = 12, fontSize = 9, fill = primaryFill, border = primaryBdr, color = "#f8fafc" }),
          miniIcon("foc-rst", "refresh", function() sendService("pomo-reset", "") end, { box = 22, size = 11, radius = 11, fill = "#1c1f28", border = "#ffffff18", color = "#e2e8f0", tooltip = L("Reiniciar (otra vez = ronda)", "Reset (again = round)") }),
        }),
      }),
      ui.column({ gap = 3 }, {
        ui.row({ gap = 4, align = "center" }, segNodes),
        ui.row({ gap = 4, align = "center" }, lblNodes),
      }),
      ui.row({ width = rightW, justify = "space_between", align = "center" }, {
        ui.label({ text = roundTxt, fontSize = 8, color = "#94a3b8" }),
        (function()
          local pOn = noctalia.state.get("cfg_posture_enabled") ~= false
          local pInt = tonumber(noctalia.state.get("cfg_posture_interval")) or 30
          return miniPill("pm-posture", tostring(pInt) .. "m", pOn, function() sendService("posture-toggle", "") end, {
            h = 16,
            padH = 5,
            fontSize = 7,
            glyph = "activity",
            glyphSize = 8,
            fill = pOn and "#0a2422" or "#161922",
            border = pOn and "#2dd4bf66" or "#ffffff14",
            color = pOn and "#2dd4bf" or "#64748b",
            tooltip = pOn and L("Postura activa (clic para pausar)", "Posture on (click to pause)") or L("Postura pausada (clic para activar)", "Posture off (click to enable)"),
          })
        end)(),
      }),
    }),
  })
end

local function renderWater(w, bodyH)
  local innerW = w - 14
  local en = tostring(noctalia.state.get("cfg_lang") or "es") == "en"
  local goalMl = math.max(500, tonumber(noctalia.state.get("water_goal")) or 1500)
  local bMax = math.max(250, tonumber(noctalia.state.get("water_bottle_max")) or 500)
  local sip = math.max(10, tonumber(noctalia.state.get("water_sip_calc")) or 42)
  local reminders = math.max(1, tonumber(noctalia.state.get("water_reminders_day")) or 36)
  local sipsPerBottle = math.max(1, tonumber(noctalia.state.get("water_sips_per_bottle")) or 12)
  local refillsPlan = tonumber(noctalia.state.get("water_refills_plan")) or 2
  local startH = tonumber(noctalia.state.get("cfg_water_start_h")) or 8
  local endH = tonumber(noctalia.state.get("cfg_water_end_h")) or 17
  local nextHm = tostring(noctalia.state.get("water_next_hm") or "--:--")

  local function circleStep(key, txt, onClickFn)
    return ui.row({
      key = key,
      width = 18,
      height = 18,
      radius = 9,
      fill = "#1e2430",
      border = "#ffffff18",
      borderWidth = 1,
      align = "center",
      justify = "center",
      onClick = onClickFn,
    }, {
      ui.label({ text = txt, fontSize = 10, fontWeight = "bold", color = "#e2e8f0" }),
    })
  end

  if waterSub == "settings" then
    local goals = { 1500, 2000, 2500, 3000 }
    local goalBtns = {}
    for _, g in goals do
      local active = goalMl == g
      table.insert(goalBtns, ui.row({
        key = "wset-g-" .. tostring(g),
        height = 20,
        paddingH = 7,
        radius = 10,
        fill = active and "#1d8cf8" or "#161a24",
        border = active and "#38bdf8" or "#ffffff14",
        borderWidth = 1,
        align = "center",
        justify = "center",
        onClick = function() setPref("water_goal_ml", g) end,
      }, {
        ui.label({ text = string.format("%.1fL", g / 1000), fontSize = 9, fontWeight = active and "bold" or "normal", color = active and "#f8fafc" or "#cbd5e1" }),
      }))
    end

    local eachTxt = en
      and string.format("%d ml · %d×", sip, sipsPerBottle)
      or string.format("%d ml · %d×", sip, sipsPerBottle)

    return ui.column({ key = "wset-root", width = innerW, height = bodyH, gap = 4, justify = "space_between" }, {
      ui.row({ key = "wset-hdr", height = 19, justify = "space_between", align = "center" }, {
        ui.row({ gap = 5, align = "center", onClick = function() waterSub = "main"; render() end }, {
          ui.row({ width = 18, height = 18, radius = 9, fill = "#1e2430", align = "center", justify = "center" }, {
            ui.glyph({ name = "chevron-left", size = 10, color = "#e2e8f0" }),
          }),
          ui.label({ text = en and "Settings" or "Ajustes", fontSize = 12, fontWeight = "bold", color = "#f8fafc" }),
        }),
        ui.row({ gap = 4, align = "center" }, {
          miniPill("wset-td", en and "Drink" or "Beber", false, function() sendService("water-alert-test-drink", "") end, { h = 18, padH = 6, fontSize = 8, glyph = "bell", glyphSize = 8, glyphColor = "#38bdf8", tooltip = en and "Preview drink alert" or "Probar alerta de beber" }),
          miniPill("wset-tr", en and "Refill" or "Rell.", false, function() sendService("water-alert-test-refill", "") end, { h = 18, padH = 6, fontSize = 8, glyph = "bell", glyphSize = 8, glyphColor = "#fbbf24", tooltip = en and "Preview refill alert" or "Probar alerta de rellenar" }),
        }),
      }),
      ui.row({ key = "wset-body", gap = 8, align = "center", justify = "space_between" }, {
        ui.column({ key = "wset-left", gap = 5, width = innerW - 110 }, {
          ui.row({ key = "wset-bottle", gap = 4, align = "center" }, {
            ui.label({ text = en and "Bottle" or "Termo", fontSize = 9, fontWeight = "bold", color = "#cbd5e1", width = 38 }),
            circleStep("wb-minus", "−", function() sendService("water-step-bottle", "-100") end),
            ui.label({ text = tostring(bMax) .. " ml", fontSize = 10, fontWeight = "bold", color = "#f8fafc", width = 44 }),
            circleStep("wb-plus", "+", function() sendService("water-step-bottle", "100") end),
            ui.label({ text = eachTxt, fontSize = 8, color = "#94a3b8" }),
          }),
          ui.row({ key = "wset-goal", gap = 4, align = "center" }, {
            ui.label({ text = en and "Goal" or "Meta", fontSize = 9, fontWeight = "bold", color = "#cbd5e1", width = 38 }),
            ui.row({ gap = 4, align = "center" }, goalBtns),
          }),
          ui.row({ key = "wset-hours", gap = 3, align = "center" }, {
            ui.label({ text = en and "Hours" or "Horario", fontSize = 9, fontWeight = "bold", color = "#cbd5e1", width = 38 }),
            circleStep("ws-minus", "−", function() sendService("water-step-hour", "start|-1") end),
            ui.label({ text = string.format("%02d:00", startH), fontSize = 9, fontWeight = "bold", color = "#f8fafc" }),
            circleStep("ws-plus", "+", function() sendService("water-step-hour", "start|1") end),
            ui.label({ text = en and "to" or "a", fontSize = 8, color = "#64748b" }),
            circleStep("we-minus", "−", function() sendService("water-step-hour", "end|-1") end),
            ui.label({ text = string.format("%02d:00", endH), fontSize = 9, fontWeight = "bold", color = "#f8fafc" }),
            circleStep("we-plus", "+", function() sendService("water-step-hour", "end|1") end),
          }),
        }),
        ui.column({ key = "wset-summary", width = 94, gap = 3, align = "center" }, {
          ui.column({ width = 94, paddingV = 3, paddingH = 5, radius = 10, fill = "#0c1726", border = "#28b6f633", borderWidth = 1, align = "center", gap = 0 }, {
            ui.label({ text = tostring(reminders), fontSize = 14, fontWeight = "bold", color = "#38bdf8" }),
            ui.label({ text = en and "reminders" or "recordatorios", fontSize = 7, color = "#94a3b8" }),
            ui.box({ width = 64, height = 1, fill = "#ffffff18" }),
            ui.row({ gap = 3, align = "center" }, {
              ui.label({ text = tostring(refillsPlan), fontSize = 11, fontWeight = "bold", color = "#38bdf8" }),
              ui.label({ text = en and (refillsPlan == 1 and "refill" or "refills") or (refillsPlan == 1 and "recarga" or "recargas"), fontSize = 7, color = "#94a3b8" }),
            }),
          }),
          ui.row({
            key = "wset-reset",
            width = 94,
            height = 18,
            radius = 9,
            fill = "#1a1c24",
            border = "#ffffff14",
            borderWidth = 1,
            gap = 4,
            align = "center",
            justify = "center",
            onClick = function() sendService("water-reset", "") end,
          }, {
            ui.glyph({ name = "trash", size = 9, color = "#cbd5e1" }),
            ui.label({ text = "Reset", fontSize = 8, color = "#e2e8f0" }),
          }),
        }),
      }),
    })
  end

  local ratio = math.max(0, math.min(1, waterMl / goalMl))
  local pct = math.floor(ratio * 100 + 0.5)
  local statusLine = en
    and string.format("Today · %d%% · Next %s", pct, nextHm)
    or string.format("Hoy · %d%% · Próx %s", pct, nextHm)

  local leftW = innerW - 122
  return ui.row({ key = "wmain-root", width = innerW, height = bodyH, paddingH = 8, gap = 8, align = "center", justify = "space_between" }, {
    ui.column({ key = "wmain-left", gap = 3, width = leftW, justify = "center" }, {
      ui.row({ gap = 4, align = "center" }, {
        ui.label({ text = en and "Water" or "Agua", fontSize = 11, fontWeight = "bold", color = "#f8fafc" }),
        ui.label({ text = en and "Reminder" or "Recordatorio", fontSize = 11, fontWeight = "bold", color = "#38bdf8" }),
      }),
      ui.row({ width = leftW, justify = "space_between", align = "center" }, {
        ui.row({ gap = 3, align = "center" }, {
          ui.label({ text = fmtLiters(waterMl), fontSize = 21, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = string.format("/ %.1f L", goalMl / 1000), fontSize = 10, color = "#94a3b8" }),
        }),
        -- Toggle pill con campana (estilo Nusa)
        ui.row({
          key = "wmain-toggle",
          width = 38,
          height = 20,
          radius = 10,
          fill = waterAuto and "#1d8cf8" or "#262b38",
          paddingH = 2,
          align = "center",
          justify = waterAuto and "end" or "start",
          tooltip = waterAuto and (en and "Disable reminders" or "Pausar avisos") or (en and "Enable reminders" or "Activar avisos"),
          onClick = function() sendService("water-toggle-auto", "") end,
        }, {
          ui.row({ width = 16, height = 16, radius = 8, fill = "#f8fafc", align = "center", justify = "center" }, {
            ui.glyph({ name = waterAuto and "bell" or "bell-off", size = 9, color = waterAuto and "#1d8cf8" or "#475569" }),
          }),
        }),
      }),
      ui.label({ text = statusLine, fontSize = 8, color = "#94a3b8" }),
      ui.progress({ progress = math.max(0.02, ratio), height = 3, radius = 2, fill = "#38bdf8", track = "#1e293b" }),
      ui.row({ gap = 5, align = "center" }, {
        ui.row({
          key = "wmain-drink",
          height = 20,
          paddingH = 9,
          radius = 10,
          gap = 4,
          fill = "#0c2848",
          border = "#28b6f666",
          borderWidth = 1,
          align = "center",
          justify = "center",
          onClick = function() sendService("water-add", sip) end,
        }, {
          ui.glyph({ name = "droplet", size = 10, color = "#38bdf8" }),
          ui.label({ text = en and "Drink" or "Beber", fontSize = 9, fontWeight = "bold", color = "#e0f2fe" }),
        }),
        ui.row({
          key = "wmain-settings",
          height = 20,
          paddingH = 9,
          radius = 10,
          gap = 4,
          fill = "#181c24",
          border = "#ffffff18",
          borderWidth = 1,
          align = "center",
          justify = "center",
          onClick = function() waterSub = "settings"; render() end,
        }, {
          ui.glyph({ name = "settings", size = 10, color = "#cbd5e1" }),
          ui.label({ text = en and "Settings" or "Ajustes", fontSize = 9, color = "#e2e8f0" }),
        }),
        sipsLeft == 0 and ui.row({
          key = "wmain-refill-chip",
          height = 20,
          paddingH = 8,
          radius = 10,
          gap = 3,
          fill = "#2d200a",
          border = "#f59e0b88",
          borderWidth = 1,
          align = "center",
          justify = "center",
          onClick = function() sendService("water-refill", "") end,
        }, {
          ui.glyph({ name = "droplet-plus", size = 9, color = "#fbbf24" }),
          ui.label({ text = en and "Refill" or "Rellenar", fontSize = 8, fontWeight = "bold", color = "#fbbf24" }),
        }) or ui.box({ width = 1, height = 1 }),
      }),
    }),
    ui.box({ width = 1, height = 70, fill = "#ffffff14" }),
    ui.column({ key = "wmain-right", width = 84, align = "center", justify = "center" }, {
      ui.column({
        width = 72,
        height = 72,
        radius = 36,
        fill = (waterPulseMs > 0) and "#0b243d" or "#07101c",
        border = (waterPulseMs > 0) and "#38bdf8" or (pct >= 100 and "#4ade80" or (sipsLeft == 0 and "#f59e0b" or "#1e3a5f")),
        borderWidth = (waterPulseMs > 0) and 6 or 5,
        align = "center",
        justify = "center",
        gap = 0,
      }, {
        ui.label({ text = tostring(pct), fontSize = 20, fontWeight = "bold", color = "#f8fafc" }),
        ui.row({ gap = 2, align = "center" }, {
          ui.glyph({ name = "droplet", size = (waterPulseMs > 0) and 10 or 8, color = (waterPulseMs > 0) and "#e0f2fe" or "#38bdf8" }),
          ui.label({ text = "%", fontSize = 8, color = "#94a3b8" }),
        }),
      }),
    }),
  })
end

local function startNewNote()
  editingNoteId = ""
  noteTitleDraft = ""
  noteBodyDraft = ""
  noteInputKey += 1
  noteMode = "edit"
  render()
end

local function startEditNote(item)
  if not item then return end
  editingNoteId = tostring(item.id or "")
  noteTitleDraft = tostring(item.title or "")
  noteBodyDraft = tostring(item.body or "")
  noteInputKey += 1
  noteMode = "edit"
  render()
end

local function saveNoteDraft()
  local t = noctalia.string.trim(noteTitleDraft or "")
  local b = noctalia.string.trim(noteBodyDraft or "")
  if t == "" and b == "" then return end
  if editingNoteId ~= "" then
    sendService("note-update", editingNoteId .. "|" .. t .. "|" .. b)
    selectedNoteId = editingNoteId
  else
    sendService("note-add", t .. "|" .. b)
    notePage = 1
  end
  editingNoteId = ""
  noteTitleDraft = ""
  noteBodyDraft = ""
  noteInputKey += 1
  noteMode = "list"
  render()
end

local function renderNotes(cardW, bodyH)
  local fullW = cardW * 2 + 6
  local hdrRight
  if noteMode == "edit" then
    hdrRight = {
      (editingNoteId ~= "") and miniIcon("nt-ed-ext", "external-link", function() sendService("note-open-editor", editingNoteId) end, { box = 17, size = 9, tooltip = L("Abrir en editor", "Open in editor") }) or ui.box({ width = 1, height = 1 }),
      miniPill("nt-cancel", L("Cancelar", "Cancel"), false, function() noteMode = "list"; render() end, { h = 17, padH = 7, fontSize = 8 }),
      miniPill("nt-save", L("Guardar", "Save"), true, saveNoteDraft, { h = 17, padH = 8, fontSize = 8, fill = "#facc15", border = "#fde047", color = "#0f172a" }),
    }
  else
    hdrRight = {
      miniPill(
        "nt-keys",
        L("Atajos", "Keys"),
        noteMode == "shortcuts",
        function()
          shortcutCopied = ""
          noteMode = (noteMode == "shortcuts") and "list" or "shortcuts"
          render()
        end,
        { h = 17, padH = 6, fontSize = 8, glyph = "keyboard", glyphSize = 9 }
      ),
    }
    if #notes > 0 or noteMode == "shortcuts" then
      table.insert(hdrRight, ui.row({
        key = "nt-add-sm",
        width = 17,
        height = 17,
        radius = 9,
        fill = "#facc15",
        border = "#fde047",
        borderWidth = 1,
        align = "center",
        justify = "center",
        tooltip = L("Nueva nota", "New note"),
        onClick = startNewNote,
      }, {
        ui.glyph({ name = "plus", size = 10, color = "#0f172a" }),
      }))
    end
  end

  local header = ui.row({ height = 18, justify = "space_between", align = "center", gap = 4 }, {
    ui.row({ gap = 5, align = "center" }, {
      ui.label({
        text = noteMode == "edit" and ((editingNoteId ~= "") and L("Editar nota", "Edit note") or L("Nueva nota", "New note")) or L("Notas", "Notes"),
        fontSize = 12,
        fontWeight = "bold",
        color = "#f8fafc",
      }),
      (noteMode ~= "edit" and #notes > 0) and ui.label({ text = tostring(#notes), fontSize = 9, fontWeight = "bold", color = "#facc15" }) or ui.box({ width = 1, height = 1 }),
    }),
    ui.row({ gap = 4, align = "center" }, hdrRight),
  })

  local contentH = math.max(60, bodyH - 22)
  local content

  if noteMode == "shortcuts" then
    local list = (shortcutOs == "linux") and {
      { L("Abrir Notas", "Open Notes"), "SUPER + SHIFT + N" },
      { L("Nota clip", "Clip note"), "SUPER + ALT + N" },
      { L("Toggle Nux", "Toggle Nux"), "SUPER + N" },
      { L("Smart OCR", "Smart OCR"), "SUPER + ALT + T" },
      { L("Captura región", "Region shot"), "SUPER + CTRL + S" },
      { L("Portapapeles", "Clipboard"), "SUPER + V" },
    } or {
      { L("Notas (AHK)", "Notes (AHK)"), "Ctrl + Alt + N" },
      { L("Rápida (AHK)", "Quick (AHK)"), "Win + Shift + N" },
      { L("Captura", "Screenshot"), "Win + Shift + S" },
      { L("Portapapeles", "Clipboard"), "Win + V" },
      { L("Emoji", "Emoji"), "Win + ." },
      { L("Tareas", "Task Mgr"), "Ctrl + Shift + Esc" },
    }
    local colW = math.floor((fullW - 6) / 2)
    local leftItems, rightItems = {}, {}
    for idx, sc in list do
      local isCopied = (shortcutCopied == sc[2])
      local rowNode = ui.row({
        key = "sc-" .. shortcutOs .. "-" .. tostring(idx),
        height = 17,
        paddingH = 6,
        radius = 6,
        fill = isCopied and "#0b2e26" or "#12151cff",
        border = isCopied and "#2dd4bf" or "#ffffff14",
        borderWidth = 1,
        justify = "space_between",
        align = "center",
        tooltip = L("Clic para copiar", "Click to copy"),
        onClick = function()
          noctalia.copyToClipboard(sc[2], "text/plain")
          shortcutCopied = sc[2]
          render()
        end,
      }, {
        ui.label({ text = trunc(sc[1], 16), fontSize = 8, color = "#cbd5e1" }),
        ui.label({ text = isCopied and L("Copiado", "Copied") or sc[2], fontSize = 7, fontWeight = "bold", color = isCopied and "#2dd4bf" or "#facc15" }),
      })
      if idx <= 3 then table.insert(leftItems, rowNode) else table.insert(rightItems, rowNode) end
    end
    content = ui.column({ key = "nt-sc-wrap", height = contentH, gap = 4, justify = "space_between" }, {
      ui.row({ justify = "space_between", align = "center" }, {
        ui.row({ gap = 4, align = "center" }, {
          miniPill("sc-lin", "Linux", shortcutOs == "linux", function() shortcutOs = "linux"; shortcutCopied = ""; render() end, { h = 16, padH = 7, fontSize = 8 }),
          miniPill("sc-win", "Windows", shortcutOs == "windows", function() shortcutOs = "windows"; shortcutCopied = ""; render() end, { h = 16, padH = 7, fontSize = 8 }),
        }),
        ui.label({ text = L("Clic para copiar atajo", "Click to copy shortcut"), fontSize = 7, color = "#64748b" }),
      }),
      ui.row({ gap = 6 }, {
        ui.column({ width = colW, gap = 3 }, leftItems),
        ui.column({ width = colW, gap = 3 }, rightItems),
      }),
    })
  elseif noteMode == "edit" then
    content = ui.column({
      key = "nt-edit-card",
      width = fullW,
      height = contentH,
      padding = 5,
      gap = 4,
      radius = 12,
      fill = "#12151cff",
      border = "#facc1540",
      borderWidth = 1,
      justify = "center",
    }, {
      ui.input({
        key = "v3-note-t-" .. tostring(noteInputKey),
        value = noteTitleDraft,
        placeholder = L("Título de la nota…", "Note title…"),
        onChange = function(val) noteTitleDraft = val end,
        onSubmit = function(val) noteTitleDraft = val; saveNoteDraft() end,
      }),
      ui.input({
        key = "v3-note-b-" .. tostring(noteInputKey),
        value = noteBodyDraft,
        placeholder = L("Idea, lista o plan…", "Idea, list or plan…"),
        onChange = function(val) noteBodyDraft = val end,
        onSubmit = function(val) noteBodyDraft = val; saveNoteDraft() end,
      }),
    })
  elseif #notes == 0 then
    content = ui.column({
      key = "nt-empty",
      width = fullW,
      height = contentH,
      radius = 12,
      fill = "#0a0c12",
      border = "#ffffff28",
      borderWidth = 1,
      align = "center",
      justify = "center",
      gap = 3,
      tooltip = L("Crear primera nota", "Create first note"),
      onClick = startNewNote,
    }, {
      ui.row({
        key = "nt-empty-plus",
        width = 28,
        height = 28,
        radius = 14,
        fill = "#facc15",
        border = "#fde047",
        borderWidth = 1,
        align = "center",
        justify = "center",
      }, {
        ui.glyph({ name = "plus", size = 15, color = "#0f172a" }),
      }),
      ui.label({ text = L("Sin notas.", "No notes."), fontSize = 11, fontWeight = "bold", color = "#f8fafc" }),
      ui.label({ text = L("Ideas, listas y planes, guardados en este PC", "Ideas, lists and plans, saved on this PC"), fontSize = 8, color = "#94a3b8" }),
    })
  else
    local selected = notes[1]
    for _, n in notes do
      if tostring(n.id) == selectedNoteId then selected = n; break end
    end
    selectedNoteId = tostring(selected.id or "")

    local perPage = 3
    local maxPage = math.max(1, math.ceil(#notes / perPage))
    if notePage > maxPage then notePage = maxPage end
    local startIdx = (notePage - 1) * perPage + 1
    local listRows = {}
    for i = startIdx, math.min(#notes, startIdx + perPage - 1) do
      local n = notes[i]
      local isSel = (tostring(n.id) == selectedNoteId)
      table.insert(listRows, ui.row({
        key = "nt-row-" .. tostring(n.id),
        height = 18,
        paddingH = 5,
        gap = 3,
        radius = 6,
        fill = isSel and "#292512" or "#00000000",
        border = isSel and "#facc1566" or "#00000000",
        borderWidth = isSel and 1 or 0,
        align = "center",
        onClick = function() selectedNoteId = tostring(n.id); render() end,
      }, {
        n.pinned and ui.glyph({ name = "pin", size = 8, color = "#facc15" }) or ui.glyph({ name = "note", size = 8, color = isSel and "#facc15" or "#64748b" }),
        ui.label({ text = trunc(tostring(n.title or ""), 16), fontSize = 8, fontWeight = isSel and "bold" or "normal", color = isSel and "#f8fafc" or "#cbd5e1", flexGrow = 1 }),
      }))
    end

    local leftW = 128
    local rightW = fullW - leftW - 6
    local bodyTxt = tostring(selected.body or "")
    local ts = tonumber(selected.updated_at) or os.time()
    content = ui.row({ gap = 6, height = contentH }, {
      ui.column({ width = leftW, height = contentH, padding = 5, gap = 2, radius = 12, fill = "#12151cff", border = "#ffffff18", borderWidth = 1, justify = "space_between" }, {
        ui.column({ gap = 2 }, listRows),
        ui.row({ justify = "space_between", align = "center" }, {
          ui.label({ text = string.format("%d/%d", notePage, maxPage), fontSize = 7, color = "#64748b" }),
          ui.row({ gap = 2 }, {
            miniIcon("nt-pg-p", "chevron-left", function() if notePage > 1 then notePage -= 1; render() end end, { box = 14, size = 9, color = notePage > 1 and "#e2e8f0" or "#475569" }),
            miniIcon("nt-pg-n", "chevron-right", function() if notePage < maxPage then notePage += 1; render() end end, { box = 14, size = 9, color = notePage < maxPage and "#e2e8f0" or "#475569" }),
          }),
        }),
      }),
      ui.column({ width = rightW, height = contentH, padding = 6, gap = 2, radius = 12, fill = "#12151cff", border = "#ffffff18", borderWidth = 1, justify = "space_between" }, {
        ui.column({ gap = 2 }, {
          ui.row({ justify = "space_between", align = "center", gap = 4 }, {
            ui.label({ text = trunc(tostring(selected.title or ""), 24), fontSize = 10, fontWeight = "bold", color = "#f8fafc", flexGrow = 1 }),
            ui.label({ text = os.date("%d/%m", ts), fontSize = 7, color = "#64748b" }),
          }),
          ui.label({
            text = bodyTxt ~= "" and trunc(bodyTxt, 76) or L("Sin detalle. Pulsa Editar.", "No body. Click Edit."),
            fontSize = 8,
            color = bodyTxt ~= "" and "#cbd5e1" or "#64748b",
            maxLines = 2,
          }),
        }),
        ui.row({ justify = "space_between", align = "center" }, {
          ui.row({ gap = 3 }, {
            miniPill("nt-edit", L("Editar", "Edit"), false, function() startEditNote(selected) end, { h = 17, padH = 6, fontSize = 8, glyph = "pencil", glyphSize = 8 }),
            miniIcon("nt-cpy", "copy", function() sendService("note-copy", selected.id) end, { box = 17, size = 9, tooltip = L("Copiar", "Copy") }),
            miniIcon("nt-pin", "pin", function() sendService("note-pin", selected.id) end, { box = 17, size = 9, color = selected.pinned and "#facc15" or "#94a3b8", tooltip = selected.pinned and L("Desfijar", "Unpin") or L("Fijar", "Pin") }),
            miniIcon("nt-ext", "external-link", function() sendService("note-open-editor", selected.id) end, { box = 17, size = 9, tooltip = L("Abrir en editor", "Open in editor") }),
          }),
          miniIcon("nt-del", "trash", function() sendService("note-delete", selected.id) end, { box = 17, size = 9, color = "#94a3b8", tooltip = L("Borrar", "Delete") }),
        }),
      }),
    })
  end

  return ui.column({ key = "nt-root", height = bodyH, gap = 4 }, {
    header,
    content,
  })
end

local function renderTodo(cardW, bodyH)
  local doneCount = 0
  local filtered = {}
  for _, t in todos do
    if t.done then doneCount += 1 end
    if (todoFilter == "pending" and not t.done) or (todoFilter == "done" and t.done) then
      table.insert(filtered, t)
    end
  end
  local perPage = 3
  local maxPage = math.max(1, math.ceil(#filtered / perPage))
  if todoPage > maxPage then todoPage = maxPage end
  local startIdx = (todoPage - 1) * perPage + 1
  local rows = {}
  for i = startIdx, math.min(#filtered, startIdx + perPage - 1) do
    local t = filtered[i]
    local isNew = (t.id == newTodoId and todoAnimMs > 0)
    table.insert(rows, ui.row({
      key = "td-" .. tostring(t.id),
      gap = 4,
      align = "center",
      height = 19,
      opacity = isNew and newTodoAlpha or 1.0,
      fill = isNew and "#28b6f61a" or "#00000000",
      radius = 6,
      paddingH = 1,
    }, {
      miniIcon("td-tg-" .. tostring(t.id), t.done and "check" or "circle", function() sendService("todo-toggle", t.id) end, { box = 15, size = 10, color = t.done and "#4ade80" or "#94a3b8", tooltip = t.done and L("Reabrir", "Reopen") or L("Completar", "Complete") }),
      ui.label({ text = trunc(t.text, 26), fontSize = 9, color = t.done and "#64748b" or "#f1f5f9", flexGrow = 1 }),
      miniIcon("td-rm-" .. tostring(t.id), "trash", function() sendService("todo-remove", t.id) end, { box = 15, size = 9, color = "#64748b", tooltip = L("Borrar", "Delete") }),
    }))
  end
  local rowsBlock
  if #rows == 0 then
    rowsBlock = ui.column({ gap = 3, flexGrow = 1, align = "center", justify = "center" }, {
      ui.glyph({ name = todoFilter == "pending" and "circle-check" or "checkbox", size = 16, color = "#334155" }),
      ui.label({ text = todoFilter == "pending" and L("Sin pendientes", "No pending tasks") or L("Sin completadas", "No completed tasks"), fontSize = 9, color = "#64748b" }),
    })
  else
    rowsBlock = ui.column({ gap = 2, flexGrow = 1 }, rows)
  end

  local leftW = 122
  local rightW = (cardW * 2 + 6) - leftW - 6
  return ui.row({ gap = 6, flexGrow = 1 }, {
    ui.column({ width = leftW, height = bodyH, padding = 6, gap = 3, radius = 12, fill = "#12151cff", border = "#ffffff18", borderWidth = 1, justify = "space_between" }, {
      ui.row({ justify = "space_between", align = "center" }, {
        ui.label({ text = string.format("%d/%d", doneCount, #todos), fontSize = 20, fontWeight = "bold", color = "#f8fafc" }),
        miniIcon("td-clr", "trash", function() sendService("todo-clear-done", "") end, { box = 16, size = 10, tooltip = L("Limpiar hechas", "Clear done") }),
      }),
      ui.row({ gap = 4 }, {
        miniPill("td-fp", L("Pend.", "Open"), todoFilter == "pending", function() todoFilter = "pending"; todoPage = 1; render() end, { h = 19, padH = 7, fontSize = 9 }),
        miniPill("td-fd", L("Hechas", "Done"), todoFilter == "done", function() todoFilter = "done"; todoPage = 1; render() end, { h = 19, padH = 7, fontSize = 9 }),
      }),
      ui.input({
        key = "v3-todo-in-" .. tostring(todoInputKey),
        placeholder = L("Nueva tarea", "New task"),
        onSubmit = function(val)
          if noctalia.string.trim(val or "") ~= "" then
            todoInputKey += 1; todoFilter = "pending"; todoPage = 1
            sendService("todo-add", val); render()
          end
        end,
      }),
    }),
    darkCard(rightW, bodyH, {
      rowsBlock,
      ui.row({ justify = "space_between", align = "center", height = 14 }, {
        ui.label({ text = string.format("%s %d/%d", L("Pág", "Page"), todoPage, maxPage), fontSize = 8, color = "#64748b" }),
        ui.row({ gap = 2 }, {
          miniIcon("td-pl", "chevron-left", function() if todoPage > 1 then todoPage -= 1; render() end end, { box = 15, size = 9 }),
          miniIcon("td-pr", "chevron-right", function() if todoPage < maxPage then todoPage += 1; render() end end, { box = 15, size = 9 }),
        }),
      }),
    }),
  })
end

local function daysInMonth(y, m)
  local nextM = m + 1
  local nextY = y
  if nextM > 12 then nextM = 1; nextY = y + 1 end
  local t = os.time({ year = nextY, month = nextM, day = 1, hour = 12 }) - 86400
  return tonumber(os.date("%d", t)) or 30
end

local function renderCalendar(w, bodyH)
  local innerW = w - 14
  local leftW = math.floor(innerW * 0.51) - 3
  local rightW = innerW - leftW - 6
  local todayStr = os.date("%Y-%m-%d")

  -- Mapas rápidos de puntos (Todo azul, Google Calendar violeta)
  local todoMap = {}
  for _, t in todos do
    local d = tostring(t.due_date or "")
    if d == "" and not t.done then d = todayStr end
    if d ~= "" and not t.done then
      todoMap[d] = (todoMap[d] or 0) + 1
    end
  end
  local evtMap = {}
  for _, ev in gcalEvents do
    local d = tostring(ev.date or "")
    if d ~= "" then evtMap[d] = (evtMap[d] or 0) + 1 end
  end

  local firstWday = tonumber(os.date("%w", os.time({ year = calYear, month = calMonth, day = 1, hour = 12 }))) or 0
  local monOffset = (firstWday + 6) % 7
  local dim = daysInMonth(calYear, calMonth)

  local hdrCells = {}
  for i = 1, 7 do
    table.insert(hdrCells, ui.row({ width = 21, height = 9, justify = "center", align = "center" }, {
      ui.label({ text = WDAYS_HDR[i], fontSize = 8, color = "#64748b" }),
    }))
  end

  local weekRows = {}
  local curDay = 1 - monOffset
  for _wk = 1, 6 do
    local cells = {}
    local rowHasDay = false
    for _col = 1, 7 do
      if curDay >= 1 and curDay <= dim then
        rowHasDay = true
        local dNum = curDay
        local key = string.format("%04d-%02d-%02d", calYear, calMonth, dNum)
        local isSel = (key == calSelDate)
        local isToday = (key == todayStr)
        local hasT = (todoMap[key] or 0) > 0
        local hasE = (evtMap[key] or 0) > 0
        local bg = isSel and "#28b6f6" or "#00000000"
        local bdr = (not isSel and isToday) and "#38bdf8" or "#00000000"
        local fg = isSel and "#060608" or (isToday and "#38bdf8" or "#cbd5e1")
        local dotKids = {}
        if hasT then table.insert(dotKids, ui.box({ width = 2, height = 2, radius = 1, fill = isSel and "#060608" or "#38bdf8" })) end
        if hasE then table.insert(dotKids, ui.box({ width = 2, height = 2, radius = 1, fill = isSel and "#1e1b4b" or "#a78bfa" })) end
        local cellKids = {
          ui.label({ text = tostring(dNum), fontSize = 9, fontWeight = (isSel or isToday) and "bold" or "normal", color = fg }),
        }
        if #dotKids > 0 then
          table.insert(cellKids, ui.row({ gap = 1, align = "center" }, dotKids))
        end
        table.insert(cells, ui.row({ width = 21, height = 12, justify = "center", align = "center" }, {
          ui.row({
            width = 16,
            height = 12,
            radius = 6,
            fill = bg,
            border = bdr,
            borderWidth = (not isSel and isToday) and 1 or 0,
            justify = "center",
            align = "center",
            gap = 1,
            onClick = function() calSelDate = key; calDayPage = 1; render() end,
          }, cellKids),
        }))
      else
        table.insert(cells, ui.box({ width = 21, height = 12 }))
      end
      curDay += 1
    end
    if rowHasDay then
      table.insert(weekRows, ui.row({ justify = "space_between", align = "center" }, cells))
    end
  end

  -- Detalle del día seleccionado
  local sy, sm, sd = calSelDate:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  local selTitle = calSelDate
  if sy then
    local sdt = os.date("*t", os.time({ year = tonumber(sy), month = tonumber(sm), day = tonumber(sd), hour = 12 }))
    selTitle = string.format("%s %d %s", WDAYS_ES[sdt.wday] or "", tonumber(sd), MONTHS_ES[tonumber(sm)]:sub(1, 3):lower())
  end

  local dayItems = {}
  for _, ev in gcalEvents do
    if ev.date == calSelDate then
      table.insert(dayItems, { kind = "evt", time = tostring(ev.time or ""), text = tostring(ev.summary or "Evento") })
    end
  end
  for _, t in todos do
    local d = tostring(t.due_date or "")
    if d == "" and not t.done then d = todayStr end
    if d == calSelDate then
      table.insert(dayItems, { kind = "todo", done = t.done, text = tostring(t.text or "") })
    end
  end

  local perPage = 3
  local maxP = math.max(1, math.ceil(#dayItems / perPage))
  if calDayPage > maxP then calDayPage = maxP end
  local sIdx = (calDayPage - 1) * perPage + 1
  local itemRows = {}
  for i = sIdx, math.min(#dayItems, sIdx + perPage - 1) do
    local it = dayItems[i]
    if it.kind == "evt" then
      table.insert(itemRows, ui.row({ height = 18, paddingH = 4, gap = 4, radius = 5, fill = "#a78bfa22", border = "#a78bfa44", borderWidth = 1, align = "center" }, {
        ui.label({ text = it.time == "Todo el día" and "Día" or trunc(it.time, 5), fontSize = 8, fontWeight = "bold", color = "#c4b5fd" }),
        ui.label({ text = trunc(it.text, 17), fontSize = 9, color = "#ede9fe", flexGrow = 1 }),
      }))
    else
      table.insert(itemRows, ui.row({ height = 18, paddingH = 4, gap = 4, radius = 5, fill = "#28b6f618", border = "#28b6f644", borderWidth = 1, align = "center" }, {
        ui.box({ width = 4, height = 4, radius = 2, fill = it.done and "#22c55e" or "#38bdf8" }),
        ui.label({ text = trunc(it.text, 19), fontSize = 9, color = it.done and "#64748b" or "#e0f2fe", flexGrow = 1 }),
      }))
    end
  end
  local itemsBlock
  if #itemRows == 0 then
    itemsBlock = ui.column({ gap = 3, flexGrow = 1, align = "center", justify = "center" }, {
      ui.glyph({ name = "calendar-event", size = 15, color = "#334155" }),
      ui.label({ text = L("Sin tareas ni eventos", "No tasks or events"), fontSize = 8, color = "#64748b" }),
    })
  else
    itemsBlock = ui.column({ gap = 2, flexGrow = 1 }, itemRows)
  end

  local gcalOn = noctalia.state.get("cfg_gcal_enabled") == true
  local gcalCfg = noctalia.state.get("gcal_configured") == true

  return ui.row({ gap = 6, flexGrow = 1 }, {
    ui.column({ width = leftW, height = bodyH, paddingH = 5, paddingV = 4, gap = 1, radius = 12, fill = "#12151cff", border = "#ffffff18", borderWidth = 1 }, {
      ui.row({ height = 14, justify = "space_between", align = "center" }, {
        miniIcon("cal-prev", "chevron-left", function()
          calMonth -= 1
          if calMonth < 1 then calMonth = 12; calYear -= 1 end
          render()
        end, { box = 14, size = 9 }),
        ui.label({ text = (MONTHS_ES[calMonth] or "") .. " " .. tostring(calYear), fontSize = 10, fontWeight = "bold", color = "#f8fafc" }),
        miniIcon("cal-next", "chevron-right", function()
          calMonth += 1
          if calMonth > 12 then calMonth = 1; calYear += 1 end
          render()
        end, { box = 14, size = 9 }),
      }),
      ui.box({ width = 1, height = 1 }),
      ui.row({ justify = "space_between", align = "center" }, hdrCells),
      ui.column({ gap = 1, flexGrow = 1, justify = "center" }, weekRows),
    }),
    ui.column({ width = rightW, height = bodyH, paddingH = 6, paddingV = 5, gap = 3, radius = 12, fill = "#12151cff", border = "#ffffff18", borderWidth = 1 }, {
      ui.row({ height = 16, justify = "space_between", align = "center" }, {
        ui.label({ text = selTitle, fontSize = 10, fontWeight = "bold", color = "#f8fafc" }),
        ui.row({ gap = 3, align = "center" }, {
          miniPill("cal-today", L("Hoy", "Today"), false, function()
            local t = os.date("*t")
            calYear = t.year; calMonth = t.month; calSelDate = todayStr; calDayPage = 1; render()
          end, { h = 16, padH = 6, fontSize = 8 }),
          gcalOn and gcalCfg and miniIcon("cal-sync", "refresh", function() sendService("gcal-sync", "") end, { box = 15, size = 9, tooltip = L("Sincronizar GCal", "Sync GCal") })
            or miniIcon("cal-cfg", "calendar-plus", function() activeTab = "settings"; settingsSub = "gcal"; sendService("gcal-status", ""); triggerTabAnim(); render() end, { box = 15, size = 9, tooltip = L("Configurar GCal .ics", "Configure GCal .ics") }),
        }),
      }),
      itemsBlock,
      ui.row({ height = 12, justify = "space_between", align = "center" }, {
        ui.row({ gap = 5, align = "center" }, {
          ui.row({ gap = 2, align = "center" }, {
            ui.box({ width = 4, height = 4, radius = 2, fill = "#38bdf8" }),
            ui.label({ text = "Todo", fontSize = 8, color = "#94a3b8" }),
          }),
          ui.row({ gap = 2, align = "center", onClick = function() activeTab = "settings"; settingsSub = "gcal"; sendService("gcal-status", ""); triggerTabAnim(); render() end }, {
            ui.box({ width = 4, height = 4, radius = 2, fill = "#a78bfa" }),
            ui.label({ text = gcalCfg and "GCal" or "GCal off", fontSize = 8, color = "#94a3b8" }),
          }),
        }),
        maxP > 1 and ui.row({ gap = 2, align = "center" }, {
          miniIcon("cal-dl", "chevron-left", function() if calDayPage > 1 then calDayPage -= 1; render() end end, { box = 13, size = 8 }),
          ui.label({ text = calDayPage .. "/" .. maxP, fontSize = 8, color = "#64748b" }),
          miniIcon("cal-dr", "chevron-right", function() if calDayPage < maxP then calDayPage += 1; render() end end, { box = 13, size = 8 }),
        }) or ui.label({ text = trunc(tostring(noctalia.state.get("gcal_last_sync") or ""), 8), fontSize = 8, color = "#64748b" }),
      }),
    }),
  })
end

local function renderWidgets(cardW, bodyH)
  local slotA = tostring(noctalia.state.get("cfg_widget_a") or "system")
  local slotB = tostring(noctalia.state.get("cfg_widget_b") or "water")
  if slotA == "week" then slotA = "system" end
  if slotB == "week" then slotB = "system" end
  return ui.row({ gap = 6, flexGrow = 1 }, {
    renderWidgetCard(slotA, cardW, "a", bodyH),
    renderWidgetCard(slotB, cardW, "b", bodyH),
  })
end

local function renderShelfAndClip(cardW, bodyH)
  local perPage = 2
  local sMax = math.max(1, math.ceil(#shelf / perPage))
  if shelfPage > sMax then shelfPage = sMax end
  local sStart = (shelfPage - 1) * perPage + 1
  local sRows = {}
  for i = sStart, math.min(#shelf, sStart + perPage - 1) do
    local it = shelf[i]
    table.insert(sRows, ui.row({ key = "sh-" .. tostring(it.id), gap = 3, align = "center", height = 17 }, {
      ui.glyph({ name = "file", size = 9, color = "#38bdf8" }),
      ui.label({ text = trunc(it.name, 14) .. " · " .. tostring(it.size or ""), fontSize = 8, color = "#e2e8f0", flexGrow = 1 }),
      miniIcon("sh-op-" .. tostring(it.id), "external-link", function() sendService("shelf-open", it.path) end, { box = 14, size = 9 }),
      miniIcon("sh-rm-" .. tostring(it.id), "x", function() sendService("shelf-remove", it.id) end, { box = 14, size = 9 }),
    }))
  end
  local sBlock
  if #sRows == 0 then
    sBlock = ui.column({ gap = 2, flexGrow = 1, align = "center", justify = "center" }, {
      ui.glyph({ name = "folder-plus", size = 15, color = "#334155" }),
      ui.label({ text = L("Copia ruta y pulsa + Archivo", "Copy path & tap + File"), fontSize = 8, color = "#64748b" }),
    })
  else
    sBlock = ui.column({ gap = 2, flexGrow = 1 }, sRows)
  end

  local clipBin = getHome() .. "/.local/bin/nux-clip"
  local cMax = math.max(1, math.ceil(#clipItems / perPage))
  if clipPage > cMax then clipPage = cMax end
  local cStart = (clipPage - 1) * perPage + 1
  local cRows = {}
  for i = cStart, math.min(#clipItems, cStart + perPage - 1) do
    local it = clipItems[i]
    local idStr = tostring(it.id)
    table.insert(cRows, ui.row({ key = "cp-" .. idStr, gap = 2, align = "center", height = 18 }, {
      ui.glyph({ name = it.kind == "image" and "photo" or (it.pinned and "pin" or "clipboard-text"), size = 9, color = it.pinned and "#00e5ff" or "#94a3b8" }),
      ui.label({ text = trunc(it.preview, 18), fontSize = 8, color = "#e2e8f0", flexGrow = 1 }),
      miniIcon("cp-c-" .. idStr, "copy", function() noctalia.runAsync({ clipBin, "copy", idStr }) end, { box = 16, size = 9, tooltip = L("Copiar", "Copy") }),
      miniIcon("cp-p-" .. idStr, it.pinned and "pinned-off" or "pin", function() noctalia.runAsync({ clipBin, it.pinned and "unpin" or "pin", idStr }, function() refreshClip(clipQuery) end) end, { box = 16, size = 9, color = it.pinned and "#38bdf8" or "#94a3b8", tooltip = it.pinned and L("Soltar", "Unpin") or L("Fijar", "Pin") }),
      miniIcon("cp-d-" .. idStr, "trash", function() noctalia.runAsync({ clipBin, "delete", idStr }, function() refreshClip(clipQuery) end) end, { box = 16, size = 9, color = "#64748b", tooltip = L("Borrar", "Delete") }),
    }))
  end
  if #cRows == 0 then
    table.insert(cRows, ui.label({ text = L("Sin coincidencias", "No matches"), fontSize = 8, color = "#64748b" }))
  end

  return ui.row({ gap = 6, flexGrow = 1 }, {
    darkCard(cardW, bodyH, {
      ui.row({ justify = "space_between", align = "center", height = 18 }, {
        ui.label({ text = "SHELF", fontSize = 9, fontWeight = "bold", color = "#6b7280" }),
        miniPill("sh-add", L("Archivo", "File"), false, function() sendService("shelf-add-clip", "") end, { h = 18, padH = 6, fontSize = 8, glyph = "plus", glyphSize = 8 }),
      }),
      sBlock,
      ui.row({ justify = "space_between", align = "center", height = 14 }, {
        ui.label({ text = string.format("%s %d/%d", L("Pág", "Page"), shelfPage, sMax), fontSize = 8, color = "#64748b" }),
        ui.row({ gap = 2 }, {
          miniIcon("sh-pl", "chevron-left", function() if shelfPage > 1 then shelfPage -= 1; render() end end, { box = 14, size = 9 }),
          miniIcon("sh-pr", "chevron-right", function() if shelfPage < sMax then shelfPage += 1; render() end end, { box = 14, size = 9 }),
        }),
      }),
    }),
    darkCard(cardW, bodyH, {
      ui.row({ gap = 3, align = "center" }, {
        ui.input({
          key = "v3-clip-q-" .. tostring(clipInputKey),
          placeholder = "Buscar clip…",
          flexGrow = 1,
          onChange = function(val) clipQuery = val; refreshClip(val) end,
        }),
        miniIcon("cp-clr", "trash", function() sendService("clip-clear-unpinned", "") end, { box = 16, size = 10, tooltip = "Limpiar no fijados" }),
      }),
      ui.column({ gap = 2, flexGrow = 1 }, cRows),
      ui.row({ justify = "space_between", align = "center", height = 14 }, {
        ui.label({ text = string.format("Pág %d/%d", clipPage, cMax), fontSize = 8, color = "#64748b" }),
        ui.row({ gap = 2 }, {
          miniIcon("cp-pl", "chevron-left", function() if clipPage > 1 then clipPage -= 1; render() end end, { box = 14, size = 9 }),
          miniIcon("cp-pr", "chevron-right", function() if clipPage < cMax then clipPage += 1; render() end end, { box = 14, size = 9 }),
        }),
      }),
    }),
  })
end

local function renderAsk()
  local chunkSize = 105
  local displayOut = aiHasReply and tostring(aiOutput or "") or L("Ej: 'registra 500ml', '100usd to cop=' o pregunta libre.", "Try: 'log 500ml', '100usd to cop=' or ask anything.")
  local cleanOut = displayOut:gsub("[\r\n]+", " ")
  local totalChars = (utf8 and utf8.len and utf8.len(cleanOut)) or #cleanOut
  local maxPage = math.max(1, math.ceil(totalChars / chunkSize))
  if askPage > maxPage then askPage = maxPage end
  local slice = utf8Slice(cleanOut, (askPage - 1) * chunkSize + 1, askPage * chunkSize)

  return ui.column({ gap = 4, flexGrow = 1 }, {
    ui.row({ gap = 4, align = "center", height = 20 }, {
      miniPill("ask-m-a", "Ask", askMode == "ask", function() askMode = "ask"; render() end, { h = 18, padH = 8 }),
      miniPill("ask-m-t", "Translate", askMode == "translate", function() askMode = "translate"; render() end, { h = 18, padH = 8 }),
      miniPill("ask-ocr", "OCR", false, function() sendService("ocr", "") end, { h = 18, padH = 7, glyph = "scan", glyphSize = 9 }),
      ui.label({ text = aiSource ~= "" and ("· " .. aiSource) or "· Needle 3", fontSize = 8, color = "#38bdf8", flexGrow = 1 }),
      miniIcon("ask-cp", "copy", function() if aiHasReply then noctalia.copyToClipboard(aiOutput, "text/plain") end end, { box = 18, size = 10, color = aiHasReply and "#cbd5e1" or "#475569", tooltip = L("Copiar respuesta", "Copy reply") }),
    }),
    ui.input({
      key = "v3-ask-in",
      placeholder = askMode == "translate" and L("Texto a traducir (ES ↔ EN)…", "Text to translate (ES ↔ EN)…") or L("Pregunta, cálculo o comando…", "Ask, calculate or command…"),
      onSubmit = function(val)
        local quick, src = evalQuick(val)
        if quick then
          aiOutput = quick; aiSource = src; aiHasReply = true; askPage = 1
          noctalia.copyToClipboard(quick, "text/plain"); render(); return
        end
        local prompt = askMode == "translate" and ("Translate cleanly (detect source language, Spanish <-> English): " .. val) or val
        aiOutput = L("Consultando nux-ai-router…", "Querying nux-ai-router…"); aiSource = "router"; aiHasReply = true; askPage = 1; render()
        local thr = tostring(noctalia.state.get("cfg_ai_threshold") or "0.85")
        noctalia.runAsync({ "env", "NUX_AI_THRESHOLD=" .. thr, getHome() .. "/.local/bin/nux-ai-router", "route", prompt }, function(res)
          local parsed = noctalia.json.decode(res.stdout or "")
          if parsed and parsed.reply then aiOutput = tostring(parsed.reply); aiSource = tostring(parsed.route or "local")
          else aiOutput = tostring(res.stdout or L("Sin respuesta", "No reply")); aiSource = "router" end
          aiHasReply = true; askPage = 1; render()
        end)
      end,
    }),
    ui.row({ height = 40, paddingH = 8, paddingV = 6, gap = 4, radius = 9, fill = "#12151cff", border = aiHasReply and "#28b6f644" or "#ffffff12", borderWidth = 1, align = "center" }, {
      ui.label({ text = slice, fontSize = 9, color = aiHasReply and "#f1f5f9" or "#64748b", flexGrow = 1 }),
      maxPage > 1 and ui.row({ gap = 2 }, {
        miniIcon("ask-pl", "chevron-left", function() if askPage > 1 then askPage -= 1; render() end end, { box = 14, size = 9 }),
        ui.label({ text = askPage .. "/" .. maxPage, fontSize = 8, color = "#64748b" }),
        miniIcon("ask-pr", "chevron-right", function() if askPage < maxPage then askPage += 1; render() end end, { box = 14, size = 9 }),
      }) or ui.box({ width = 1, height = 1 }),
    }),
  })
end

local function renderSettings()
  local switcher = ui.row({ key = "cfg-switcher", gap = 4, align = "center", height = 20 }, {
    miniPill("cfg-tab-water", L("Agua", "Water"), settingsSub == "water", function() settingsSub = "water"; render() end, { h = 18, padH = 8 }),
    miniPill("cfg-tab-gcal", "GCal", settingsSub == "gcal", function() settingsSub = "gcal"; sendService("gcal-status", ""); render() end, { h = 18, padH = 8 }),
    miniPill("cfg-tab-key", "API Key", settingsSub == "key", function() settingsSub = "key"; refreshSecretStatus(); render() end, { h = 18, padH = 8 }),
    miniPill("cfg-tab-notch", "Notch", settingsSub == "notch", function() settingsSub = "notch"; render() end, { h = 18, padH = 8 }),
  })

  if settingsSub == "water" then
    local curB = tonumber(noctalia.state.get("cfg_water_bottle")) or 500
    local curI = tonumber(noctalia.state.get("cfg_water_interval")) or 15
    local sipCalc = tonumber(noctalia.state.get("water_sip_calc")) or tonumber(noctalia.state.get("cfg_water_sip")) or 42
    local remDay = tonumber(noctalia.state.get("water_reminders_day")) or 36
    return ui.column({ key = "cfg-body-water", gap = 5, flexGrow = 1 }, {
      switcher,
      ui.row({ key = "cfg-w-bottle", gap = 4, align = "center", justify = "start", height = 19 }, {
        ui.label({ key = "cfg-lbl-b", text = L("Termo:", "Bottle:"), fontSize = 9, color = "#94a3b8", width = 40 }),
        miniPill("cfg-b-500", "500", curB == 500, function() setPref("water_bottle_ml", 500) end, { h = 18, padH = 7 }),
        miniPill("cfg-b-750", "750", curB == 750, function() setPref("water_bottle_ml", 750) end, { h = 18, padH = 7 }),
        miniPill("cfg-b-1000", "1L", curB == 1000, function() setPref("water_bottle_ml", 1000) end, { h = 18, padH = 7 }),
        miniPill("cfg-b-1500", "1.5L", curB == 1500, function() setPref("water_bottle_ml", 1500) end, { h = 18, padH = 7 }),
      }),
      ui.row({ key = "cfg-w-int", gap = 4, align = "center", justify = "start", height = 19 }, {
        ui.label({ key = "cfg-lbl-i", text = L("Cada:", "Every:"), fontSize = 9, color = "#94a3b8", width = 40 }),
        miniPill("cfg-i-15", "15m", curI == 15, function() setPref("water_interval_min", 15) end, { h = 18, padH = 7 }),
        miniPill("cfg-i-25", "25m", curI == 25, function() setPref("water_interval_min", 25) end, { h = 18, padH = 7 }),
        miniPill("cfg-i-35", "35m", curI == 35, function() setPref("water_interval_min", 35) end, { h = 18, padH = 7 }),
        miniPill("cfg-i-test", L("Probar", "Test"), false, function() sendService("water-test-notify", "") end, { h = 18, padH = 7, glyph = "bell", glyphSize = 9 }),
      }),
      ui.row({ key = "cfg-w-auto", gap = 6, align = "center", justify = "space_between", height = 19 }, {
        ui.label({ text = string.format(L("Plan auto: %d ml × %d avisos/día", "Auto plan: %d ml × %d alerts/day"), sipCalc, remDay), fontSize = 8, color = "#7dd3fc" }),
        miniPill("cfg-w-open", L("Horario →", "Hours →"), false, function() activeTab = "water"; waterSub = "settings"; triggerTabAnim(); render() end, { h = 18, padH = 7, fontSize = 8 }),
      }),
    })
  elseif settingsSub == "gcal" then
    local gStatus = tostring(noctalia.state.get("gcal_status") or L("Sin URL .ics configurada", "No .ics URL configured"))
    local gOn = noctalia.state.get("cfg_gcal_enabled") == true
    return ui.column({ key = "cfg-body-gcal", gap = 5, flexGrow = 1 }, {
      switcher,
      ui.label({ text = "Google Calendar · " .. trunc(gStatus, 52), fontSize = 8, color = "#94a3b8" }),
      ui.input({
        key = "v3-gcal-ics-" .. tostring(gcalInputKey),
        password = true,
        placeholder = L("Pega URL secreta .ics…", "Paste secret .ics URL…"),
        onChange = function(val) gcalDraft = val end,
        onSubmit = function(val) gcalDraft = val; saveGcalUrl() end,
      }),
      ui.row({ gap = 4, align = "center" }, {
        miniPill("gc-save", L("Guardar", "Save"), true, saveGcalUrl, { h = 19, padH = 8, glyph = "lock", glyphSize = 9 }),
        miniPill("gc-sync", L("Sinc.", "Sync"), false, function() sendService("gcal-sync", "") end, { h = 19, padH = 8, glyph = "refresh", glyphSize = 9 }),
        miniPill("gc-on", gOn and "ON" or "OFF", gOn, function() setPref("enable_google_calendar", gOn and "false" or "true") end, { h = 19, padH = 8 }),
        miniPill("gc-del", L("Borrar", "Clear"), false, function() sendService("gcal-clear", "") end, { h = 19, padH = 8, glyph = "trash", glyphSize = 9 }),
      }),
    })
  elseif settingsSub == "notch" then
    local sz = tostring(noctalia.state.get("cfg_notch_size") or "medium")
    local glass = noctalia.state.get("cfg_notch_glass") == true
    local mascot = noctalia.state.get("cfg_mascot") == true
    local sysNotifOn = noctalia.state.get("cfg_sys_notif_enabled") ~= false
    local lang = tostring(noctalia.state.get("cfg_lang") or "es")
    local depsSt = tostring(noctalia.state.get("deps_status") or "")
    return ui.column({ key = "cfg-body-notch", gap = 6, flexGrow = 1 }, {
      switcher,
      ui.row({ key = "cfg-n-size", gap = 4, align = "center", height = 19 }, {
        ui.label({ text = L("Tam.:", "Size:"), fontSize = 9, color = "#94a3b8" }),
        miniPill("n-sz-s", "S", sz == "small", function() setPref("notch_size", "small") end, { h = 18, padH = 8 }),
        miniPill("n-sz-m", "M", sz == "medium", function() setPref("notch_size", "medium") end, { h = 18, padH = 8 }),
        miniPill("n-sz-l", "L", sz == "large", function() setPref("notch_size", "large") end, { h = 18, padH = 8 }),
        ui.label({ text = L("Idioma:", "Lang:"), fontSize = 9, color = "#94a3b8" }),
        miniPill("n-lg-es", "ES", lang == "es", function() setPref("ui_lang", "es") end, { h = 18, padH = 8 }),
        miniPill("n-lg-en", "EN", lang == "en", function() setPref("ui_lang", "en") end, { h = 18, padH = 8 }),
      }),
      ui.row({ key = "cfg-n-opts", gap = 4, align = "center", height = 19 }, {
        miniPill("n-glass", glass and "Glass: ON" or "Glass: OFF", glass, function() setPref("notch_glass", glass and "false" or "true") end, { h = 18, padH = 7 }),
        miniPill("n-masc", mascot and L("Masc.: ON", "Mascot: ON") or L("Masc.: OFF", "Mascot: OFF"), mascot, function() setPref("enable_mascot", mascot and "false" or "true") end, { h = 18, padH = 7 }),
        miniPill("n-notif", sysNotifOn and L("Notis: ON", "Notifs: ON") or L("Notis: OFF", "Notifs: OFF"), sysNotifOn, function() sendService("sys-notif-toggle", "") end, { h = 18, padH = 7, tooltip = L("Notificaciones del sistema en el notch (sin toasts duplicados)", "System notifications in notch (hides floating toasts)") }),
        miniPill("n-deps", "Deps", false, function() sendService("deps-check", "all") end, { h = 18, padH = 7, glyph = "package", glyphSize = 9, tooltip = L("Verificar dependencias", "Check dependencies") }),
      }),
      depsSt ~= "" and ui.label({ text = trunc(depsSt, 52), fontSize = 8, color = depsSt:find("OK") and "#4ade80" or "#fbbf24" }) or ui.box({ width = 1, height = 1 }),
    })
  end

  return ui.column({ key = "cfg-body-key", gap = 5, flexGrow = 1 }, {
    switcher,
    ui.label({ text = secretStatus, fontSize = 8, color = "#94a3b8" }),
    ui.input({
      key = "v3-gemini-key-" .. tostring(keyInputKey),
      password = true,
      placeholder = L("Pega tu GEMINI_API_KEY (oculta)…", "Paste GEMINI_API_KEY (hidden)…"),
      onChange = function(val) secretDraft = val end,
      onSubmit = function(val) secretDraft = val; saveSecretKey() end,
    }),
    ui.row({ gap = 4, align = "center" }, {
      miniPill("ak-save", L("Guardar", "Save"), true, saveSecretKey, { h = 19, padH = 8, glyph = "lock", glyphSize = 9 }),
      miniPill("ak-test", L("Probar", "Test"), false, testSecretKey, { h = 19, padH = 8, glyph = "check", glyphSize = 9 }),
      miniPill("ak-del", L("Borrar", "Clear"), false, deleteSecretKey, { h = 19, padH = 8, glyph = "trash", glyphSize = 9 }),
      ui.label({ text = trunc(secretMsg, 22), fontSize = 8, color = "#7dd3fc", flexGrow = 1 }),
    }),
  })
end

function render()
  syncState()
  local w, h, cardW = getDims()
  local bodyH = getBodyH(h)
  local body
  if activeTab == "calendar" then body = renderCalendar(w, bodyH)
  elseif activeTab == "focus" then body = renderFocus(w, bodyH)
  elseif activeTab == "water" then body = renderWater(w, bodyH)
  elseif activeTab == "todo" then body = renderTodo(cardW, bodyH)
  elseif activeTab == "notes" then body = renderNotes(cardW, bodyH)
  elseif activeTab == "widgets" then body = renderWidgets(cardW, bodyH)
  elseif activeTab == "shelf" then body = renderShelfAndClip(cardW, bodyH)
  elseif activeTab == "ask" then body = renderAsk()
  elseif activeTab == "settings" then body = renderSettings()
  else body = renderMedia(w) end

  layer.render(ui.column({
    key = "v3-card-expanded",
    width = w,
    height = h,
    padding = 7,
    gap = 4,
    radius = 16,
    opacity = shellAlpha,
    fill = getShellFill(),
    border = "#ffffff20",
    borderWidth = 1,
  }, {
    ui.row({ height = 20, justify = "space_between", align = "center", gap = 2 }, {
      ui.row({ gap = 1, align = "center" }, {
        tabBtn("media", "music", "Media & Letras"),
        tabBtn("calendar", "calendar", "Calendario mensual"),
        tabBtn("focus", "clock", "Pomodoro"),
        tabBtn("water", "droplet", "Agua & Termo"),
        tabBtn("todo", "checkbox", "Todo"),
        tabBtn("notes", "notes", L("Notas", "Notes")),
        tabBtn("widgets", "layout-grid", "Widgets"),
        tabBtn("shelf", "folders", "Shelf & Clip"),
        tabBtn("ask", "sparkles", "Ask & Translate"),
        tabBtn("settings", "settings", "Ajustes"),
      }),
      ui.row({ gap = 3, align = "center" }, {
        ui.label({ text = os.date("%a %H:%M"), fontSize = 9, color = "#94a3b8" }),
        miniIcon("hdr-pin", pinned and "pinned-off" or "pin", function() pinned = not pinned; noctalia.state.set("notch_pinned", pinned); render() end, { box = 17, size = 10, radius = 6, active = pinned, fill = pinned and "#0c2848" or "#00000000", border = pinned and "#38bdf8" or "#00000000", color = pinned and "#38bdf8" or "#94a3b8", tooltip = pinned and L("Soltar", "Unpin") or L("Fijar", "Pin") }),
        miniIcon("hdr-close", "chevron-up", function() sendService("notch-close", "") end, { box = 17, size = 10, radius = 6, tooltip = L("Cerrar", "Close") }),
      }),
    }),
    ui.column({ flexGrow = 1, opacity = tabAlpha }, { body }),
  }))
end

noctalia.state.watch("water_ml", function(v)
  local nv = tonumber(v) or 0
  if lastWaterMl >= 0 and nv ~= lastWaterMl and activeTab == "water" then
    waterPulseMs = 1
    kickFrameTick()
  end
  lastWaterMl = nv
  render()
end)
noctalia.state.watch("water_bottle_rem", function() if activeTab == "water" or activeTab == "widgets" then render() end end)
noctalia.state.watch("water_next_in_sec", function() if activeTab == "water" or activeTab == "widgets" then render() end end)
noctalia.state.watch("pomo_remaining", function() if activeTab == "focus" then render() end end)
noctalia.state.watch("pomo_mode", function() if activeTab == "focus" then render() end end)
noctalia.state.watch("pomo_step", function() if activeTab == "focus" then render() end end)
noctalia.state.watch("pomo_running", function() if activeTab == "focus" then render() end end)
noctalia.state.watch("cfg_posture_enabled", function() if activeTab == "focus" then render() end end)
noctalia.state.watch("cfg_posture_interval", function() if activeTab == "focus" then render() end end)
noctalia.state.watch("todos_json", function() if activeTab == "todo" or activeTab == "calendar" or activeTab == "widgets" then render() end end)
noctalia.state.watch("notes_json", function() if activeTab == "notes" then render() end end)
noctalia.state.watch("last_note_id", function(v) if v and v ~= "" then selectedNoteId = tostring(v) end end)
noctalia.state.watch("gcal_events_json", function() if activeTab == "calendar" then render() end end)
noctalia.state.watch("gcal_status", function() if activeTab == "settings" or activeTab == "calendar" then render() end end)
noctalia.state.watch("gcal_configured", function() if activeTab == "settings" or activeTab == "calendar" then render() end end)
noctalia.state.watch("cfg_gcal_enabled", function() if activeTab == "settings" or activeTab == "calendar" then render() end end)
noctalia.state.watch("cfg_lang", function() render() end)
noctalia.state.watch("water_sip_calc", function() if activeTab == "water" or activeTab == "widgets" then render() end end)
noctalia.state.watch("water_reminders_day", function() if activeTab == "water" then render() end end)
noctalia.state.watch("water_refills_plan", function() if activeTab == "water" then render() end end)
noctalia.state.watch("water_next_hm", function() if activeTab == "water" then render() end end)
noctalia.state.watch("cfg_water_start_h", function() if activeTab == "water" then render() end end)
noctalia.state.watch("cfg_water_end_h", function() if activeTab == "water" then render() end end)
noctalia.state.watch("deps_status", function() if activeTab == "settings" then render() end end)
noctalia.state.watch("sys_json", function() if activeTab == "widgets" then render() end end)
noctalia.state.watch("shelf_json", function() if activeTab == "shelf" then render() end end)
noctalia.state.watch("media_json", function() if activeTab == "media" then render() end end)
noctalia.state.watch("media_lyric", function() if activeTab == "media" then render() end end)
noctalia.state.watch("weather_json", function() if activeTab == "media" then render() end end)
noctalia.state.watch("battery_json", function() if activeTab == "widgets" then render() end end)
noctalia.state.watch("cfg_notch_size", function() render() end)
noctalia.state.watch("cfg_notch_glass", function() render() end)
noctalia.state.watch("cfg_mascot", function() render() end)
noctalia.state.watch("cfg_sys_notif_enabled", function() if activeTab == "settings" then render() end end)
noctalia.state.watch("cfg_widget_a", function() if activeTab == "widgets" then render() end end)
noctalia.state.watch("cfg_widget_b", function() if activeTab == "widgets" then render() end end)
noctalia.state.watch("cfg_water_bottle", function() if activeTab == "water" or activeTab == "settings" then render() end end)
noctalia.state.watch("cfg_water_sip", function() if activeTab == "water" or activeTab == "settings" then render() end end)
noctalia.state.watch("cfg_water_interval", function() if activeTab == "water" or activeTab == "settings" then render() end end)

noctalia.state.watch("last_todo_id", function(v)
  local id = tostring(v or "")
  if id ~= "" then
    newTodoId = id; newTodoAlpha = 0.35; todoAnimMs = 1; todoPage = 1; kickFrameTick()
  end
end)

noctalia.state.watch("notch_cmd_seq", function()
  local cmd = tostring(noctalia.state.get("notch_cmd") or "")
  if cmd == "closing" then shellAnimMode = "out"; shellAnimMs = 1; kickFrameTick()
  elseif cmd == "cancel-close" then shellAnimMode = "in"; shellAnimMs = 60; kickFrameTick()
  elseif cmd == "clip-refresh" then refreshClip(clipQuery)
  elseif cmd == "pin" then pinned = noctalia.state.get("notch_pinned") == true; render()
  elseif cmd:sub(1, 4) == "tab:" then
    local tgt = cmd:sub(5)
    if tgt == "water-settings" then
      activeTab = "water"; waterSub = "settings"
    elseif tgt == "water" then
      activeTab = "water"; waterSub = "main"
    elseif tgt == "notes-new" then
      activeTab = "notes"; startNewNote(); return
    elseif tgt == "notes-shortcuts" then
      activeTab = "notes"; noteMode = "shortcuts"
    elseif tgt == "notes" then
      activeTab = "notes"; noteMode = "list"
    elseif tgt == "settings-water" then
      activeTab = "settings"; settingsSub = "water"
    elseif tgt == "settings-gcal" then
      activeTab = "settings"; settingsSub = "gcal"; sendService("gcal-status", "")
    elseif tgt == "settings-key" then
      activeTab = "settings"; settingsSub = "key"; refreshSecretStatus()
    elseif tgt == "settings-notch" then
      activeTab = "settings"; settingsSub = "notch"
    else
      activeTab = tgt
    end
    pinned = noctalia.state.get("notch_pinned") == true
    triggerTabAnim()
    if activeTab == "shelf" then refreshClip(clipQuery)
    elseif activeTab == "settings" then refreshSecretStatus() end
    render()
  end
end)

if activeTab == "shelf" then refreshClip(clipQuery)
elseif activeTab == "settings" then refreshSecretStatus() end
render()
