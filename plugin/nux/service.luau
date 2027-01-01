--!nonstrict
-- Servicio en segundo plano de Nux v3:
-- - Persistencia unificada ui-prefs.json (termo, agua, intervalos, tamaño, glass, mascota, widgets, foco)
-- - Motor automático de hidratación y termo con notificaciones interactivas nativas (Tomé agua | Rellené | +10m)
-- - MPRIS real (Position + Length) + letras LRC sincronizadas por timestamp + volumen wpctl real
-- - Historial real de 7 días de Pomodoro (cero datos ficticios)
-- - Shelf con validación y tamaño de archivo, Todo clear-done, Clip clear-unpinned
-- - Guardia rápida hyprctl cursorpos (~6ms) y auto-hide en pantalla completa

local HOME = noctalia.getenv("HOME") or ""
local STATE_DIR = (noctalia.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/nux"
local PREFS_FILE = STATE_DIR .. "/ui-prefs.json"
local WATER_FILE = STATE_DIR .. "/water.json"
local TODO_FILE = STATE_DIR .. "/todos.json"
local NOTES_FILE = STATE_DIR .. "/notes.json"
local NOTES_DIR = STATE_DIR .. "/notes"
local SHELF_FILE = STATE_DIR .. "/shelf.json"
local FOCUS_FILE = STATE_DIR .. "/focus-history.json"
local WEATHER_CACHE = STATE_DIR .. "/weather-cache.json"
local FX_CACHE = STATE_DIR .. "/fx-cache.json"
local GCAL_CACHE = STATE_DIR .. "/gcal-cache.json"
local RUNTIME_DIR = noctalia.getenv("XDG_RUNTIME_DIR") or "/tmp"

local function fmtLiters(ml)
  local v = tonumber(ml) or 0
  if v % 100 == 0 then
    return string.format("%.1f", v / 1000)
  end
  return string.format("%.2f", v / 1000)
end

local function todayKey()
  return os.date("%Y-%m-%d")
end

local function utf8Clip(str, maxChars)
  local s = tostring(str or "")
  if utf8 and utf8.len and utf8.offset then
    local n = utf8.len(s)
    if n and n > maxChars then
      local cut = utf8.offset(s, maxChars + 1)
      if cut then return s:sub(1, cut - 1) end
    end
    return s
  end
  return s:sub(1, maxChars)
end

local function ensureDir()
  noctalia.mkdirAll(STATE_DIR)
end

local function loadJson(path, fallback)
  local raw = noctalia.readFile(path)
  if not raw or raw == "" then
    return fallback
  end
  local decoded = noctalia.json.decode(raw)
  if type(decoded) == "table" then
    return decoded
  end
  return fallback
end

local function saveJson(path, value)
  ensureDir()
  local encoded = noctalia.json.encode(value, true)
  if encoded then
    noctalia.writeFile(path, encoded)
  end
end

local function bumpNotchCmd(cmd)
  local cur = noctalia.state.get("notch_cmd_seq") or 0
  noctalia.state.set("notch_cmd", cmd)
  noctalia.state.set("notch_cmd_seq", cur + 1)
end

-- ── Preferencias persistidas (ui-prefs.json) ─────────────────────────────────
local prefs = loadJson(PREFS_FILE, {})

local function prefVal(key, fallback)
  if prefs[key] ~= nil then
    return prefs[key]
  end
  local cfg = noctalia.getConfig(key)
  if cfg ~= nil then
    return cfg
  end
  return fallback
end

local stateCache = {}
local function setStateIfChanged(k, v)
  if stateCache[k] ~= v then
    stateCache[k] = v
    noctalia.state.set(k, v)
  end
end

local function publishPrefs()
  noctalia.state.set("cfg_gcal_enabled", prefVal("enable_google_calendar", false) == true)
  noctalia.state.set("cfg_prayer_enabled", prefVal("enable_prayer_times", false) == true)
  noctalia.state.set("cfg_ai_threshold", tostring(prefVal("ai_confidence_threshold", "0.85")))
  noctalia.state.set("cfg_whistle", prefVal("enable_whistle_experimental", false) == true)
  noctalia.state.set("cfg_mirage", prefVal("enable_mirage_experimental", false) == true)
  noctalia.state.set("cfg_hover_expand", prefVal("notch_expand_on_hover", true) ~= false)
  noctalia.state.set("cfg_collapse_delay_ms", tonumber(prefVal("notch_collapse_delay_ms", 200)) or 200)
  noctalia.state.set("cfg_notch_size", tostring(prefVal("notch_size", "medium")))
  noctalia.state.set("cfg_notch_glass", prefVal("notch_glass", false) == true)
  noctalia.state.set("cfg_mascot", prefVal("enable_mascot", false) == true)
  noctalia.state.set("cfg_hide_fullscreen", prefVal("hide_on_fullscreen", true) ~= false)
  local wa = tostring(prefVal("widget_slot_a", "system"))
  local wb = tostring(prefVal("widget_slot_b", "water"))
  if wa == "week" then wa = "system" end
  if wb == "week" then wb = "system" end
  noctalia.state.set("cfg_widget_a", wa)
  noctalia.state.set("cfg_widget_b", wb)
  noctalia.state.set("cfg_focus_min", tonumber(prefVal("focus_minutes", 25)) or 25)
  noctalia.state.set("cfg_short_min", tonumber(prefVal("short_break_minutes", 5)) or 5)
  noctalia.state.set("cfg_long_min", tonumber(prefVal("long_break_minutes", 15)) or 15)
  noctalia.state.set("cfg_lat", tonumber(prefVal("latitude", 4.7110)) or 4.7110)
  noctalia.state.set("cfg_lon", tonumber(prefVal("longitude", -74.0721)) or -74.0721)
  -- Agua y Termo (defaults estilo Nusa: 1.5L, 500ml, 08:00–17:00, 15 min)
  noctalia.state.set("cfg_lang", tostring(prefVal("ui_lang", "es")))
  noctalia.state.set("cfg_water_goal", tonumber(prefVal("water_goal_ml", 1500)) or 1500)
  noctalia.state.set("cfg_water_bottle", tonumber(prefVal("water_bottle_ml", 500)) or 500)
  noctalia.state.set("cfg_water_auto_sip", prefVal("water_auto_sip", true) ~= false)
  noctalia.state.set("cfg_water_sip", tonumber(prefVal("water_sip_ml", 42)) or 42)
  noctalia.state.set("cfg_water_interval", tonumber(prefVal("water_interval_min", 15)) or 15)
  noctalia.state.set("cfg_water_auto", prefVal("water_reminders_enabled", true) ~= false)
  noctalia.state.set("cfg_water_start_h", tonumber(prefVal("water_active_start", 8)) or 8)
  noctalia.state.set("cfg_water_end_h", tonumber(prefVal("water_active_end", 17)) or 17)
  noctalia.state.set("cfg_posture_enabled", prefVal("posture_reminders_enabled", true) ~= false)
  noctalia.state.set("cfg_posture_interval", math.max(5, tonumber(prefVal("posture_interval_min", 30)) or 30))
  noctalia.state.set("cfg_posture_only_focus", prefVal("posture_only_during_focus", false) == true)
  noctalia.state.set("cfg_sys_notif_enabled", prefVal("sys_notif_enabled", true) ~= false)
  noctalia.state.set("cfg_sys_notif_hide_native", prefVal("sys_notif_hide_native", true) ~= false)
  noctalia.state.set("cfg_sys_notif_timeout", math.max(3, math.min(15, tonumber(prefVal("sys_notif_timeout_sec", 5)) or 5)))
end

local function setPref(key, rawVal)
  if rawVal == "true" then prefs[key] = true
  elseif rawVal == "false" then prefs[key] = false
  elseif tonumber(rawVal) ~= nil then prefs[key] = tonumber(rawVal)
  else prefs[key] = rawVal end
  saveJson(PREFS_FILE, prefs)
  publishPrefs()
end

-- ── Motor Automático de Agua y Termo (paridad matemática exacta con Nusa) ────
local function calcWaterPlan(goalMl, bottleMl, startH, endH, intervalMin)
  local activeH = math.max(1, endH - startH)
  local intMin = math.max(5, intervalMin)
  local reminders = math.max(1, math.floor((activeH * 60) / intMin))
  local sipAuto = math.max(10, math.ceil(goalMl / reminders))
  local sipsPerBottle = math.max(1, math.floor((bottleMl / sipAuto) + 0.5))
  local refillsNeeded = math.max(0, math.ceil(goalMl / bottleMl) - 1)
  return {
    activeHours = activeH,
    reminders = reminders,
    sipMl = sipAuto,
    sipsPerBottle = sipsPerBottle,
    refillsNeeded = refillsNeeded,
  }
end

local function bottleSize() return math.max(250, tonumber(prefVal("water_bottle_ml", 500)) or 500) end
local function waterGoal() return math.max(500, tonumber(prefVal("water_goal_ml", 1500)) or 1500) end
local function waterStartH() return math.max(0, math.min(22, tonumber(prefVal("water_active_start", 8)) or 8)) end
local function waterEndH() return math.max(waterStartH() + 1, math.min(24, tonumber(prefVal("water_active_end", 17)) or 17)) end
local function waterIntervalMin() return math.max(5, tonumber(prefVal("water_interval_min", 15)) or 15) end
local function waterIntervalSec() return waterIntervalMin() * 60 end
local function waterAutoEnabled() return prefVal("water_reminders_enabled", true) ~= false end
local function waterAutoSip() return prefVal("water_auto_sip", true) ~= false end
local function currentPlan()
  return calcWaterPlan(waterGoal(), bottleSize(), waterStartH(), waterEndH(), waterIntervalMin())
end
local function sipSize()
  if waterAutoSip() then return currentPlan().sipMl end
  return math.max(10, tonumber(prefVal("water_sip_ml", 42)) or 42)
end

local alertVisible = false
local hiddenByFullscreen = false
local expandedOpen = false
local alertMode = ""
local sysNotifQueue = {}
local sysNotifCurrent = nil
local sysNotifExpiresAt = 0

local function sysNotifEnabled()
  return prefVal("sys_notif_enabled", true) ~= false
end

local function sysNotifHideNative()
  return prefVal("sys_notif_hide_native", true) ~= false
end

local function sysNotifTimeoutSec()
  return math.max(3, math.min(15, tonumber(prefVal("sys_notif_timeout_sec", 5)) or 5))
end

local function syncNativeNotifSuppression()
  local wantDnd = sysNotifEnabled() and sysNotifHideNative()
  noctalia.runAsync({ "noctalia", "msg", "notification-dnd-set", wantDnd and "true" or "false" })
end

local function publishSysNotif()
  if not sysNotifCurrent then
    setStateIfChanged("sys_notif_json", "{}")
    return
  end
  local out = {
    app = tostring(sysNotifCurrent.app or ""),
    summary = tostring(sysNotifCurrent.summary or ""),
    body = tostring(sysNotifCurrent.body or ""),
    urgency = tonumber(sysNotifCurrent.urgency) or 1,
    queue_len = #sysNotifQueue,
  }
  setStateIfChanged("sys_notif_json", noctalia.json.encode(out) or "{}")
end

local function showWaterAlert(mode)
  if hiddenByFullscreen then return end
  alertMode = mode
  setStateIfChanged("water_alert_mode", mode)
  alertVisible = true
  setStateIfChanged("water_alert_visible", true)
  if not expandedOpen then
    noctalia.layer.hide("notch_pill")
    noctalia.layer.show("notch_alert")
  end
end

local function showNextSysNotif()
  if #sysNotifQueue == 0 or not sysNotifEnabled() or hiddenByFullscreen then return false end
  sysNotifCurrent = table.remove(sysNotifQueue, 1)
  local urg = tonumber(sysNotifCurrent.urgency) or 1
  sysNotifExpiresAt = (urg >= 2) and 0 or (os.time() + sysNotifTimeoutSec())
  publishSysNotif()
  showWaterAlert("sys-notif")
  return true
end

local function hideWaterAlert()
  if not alertVisible then return end
  local wasSys = (alertMode == "sys-notif")
  alertVisible = false
  alertMode = ""
  if wasSys then
    sysNotifCurrent = nil
    sysNotifExpiresAt = 0
  end
  setStateIfChanged("water_alert_visible", false)
  if #sysNotifQueue > 0 and sysNotifEnabled() and not hiddenByFullscreen and not expandedOpen then
    showNextSysNotif()
    return
  end
  publishSysNotif()
  noctalia.layer.hide("notch_alert")
  if not expandedOpen and not hiddenByFullscreen then
    noctalia.layer.show("notch_pill")
  end
end

local function enqueueSysNotif(item)
  if not sysNotifEnabled() then return end
  local app = tostring(item.app or "")
  local summary = tostring(item.summary or "")
  local body = tostring(item.body or "")
  local urg = math.max(0, math.min(2, tonumber(item.urgency) or 1))
  if summary == "" and body == "" then return end
  local entry = {
    app = app,
    summary = summary,
    body = body,
    urgency = urg,
  }
  -- Deduplicate if identical notification is currently showing
  if alertVisible and alertMode == "sys-notif" and sysNotifCurrent and sysNotifCurrent.app == app and sysNotifCurrent.summary == summary then
    sysNotifCurrent.body = body
    sysNotifCurrent.urgency = urg
    sysNotifExpiresAt = (urg >= 2) and 0 or (os.time() + sysNotifTimeoutSec())
    publishSysNotif()
    return
  end
  -- If any alert is already active (posture/water/pomo/sys-notif) or fullscreen, queue FIFO
  if alertVisible or hiddenByFullscreen then
    for _, q in sysNotifQueue do
      if q.app == app and q.summary == summary then
        q.body = body
        q.urgency = urg
        publishSysNotif()
        return
      end
    end
    if #sysNotifQueue < 8 then
      table.insert(sysNotifQueue, entry)
    end
    publishSysNotif()
    return
  end
  table.insert(sysNotifQueue, entry)
  showNextSysNotif()
end

local water = loadJson(WATER_FILE, {
  date = todayKey(),
  ml = 0,
  history = {},
  streak = 0,
  last_goal_date = "",
  bottle_remaining_ml = bottleSize(),
  refills_today = 0,
  next_reminder_at = os.time() + waterIntervalSec(),
})

if water.bottle_remaining_ml == nil then
  water.bottle_remaining_ml = bottleSize()
end
if water.refills_today == nil then
  water.refills_today = 0
end
if water.next_reminder_at == nil or water.next_reminder_at < os.time() then
  water.next_reminder_at = os.time() + waterIntervalSec()
end

local function isWithinWaterWindow()
  local h = tonumber(os.date("%H")) or 12
  local sh = tonumber(prefVal("water_active_start", 8)) or 8
  local eh = tonumber(prefVal("water_active_end", 22)) or 22
  return h >= sh and h < eh
end

local function syncWaterDate()
  local today = todayKey()
  if water.date ~= today then
    if (water.ml or 0) >= waterGoal() then
      water.streak = (water.streak or 0) + 1
      water.last_goal_date = water.date
    elseif water.date ~= "" then
      water.streak = 0
    end
    water.date = today
    water.ml = 0
    water.history = {}
    water.refills_today = 0
    water.bottle_remaining_ml = bottleSize()
    water.next_reminder_at = os.time() + waterIntervalSec()
    saveJson(WATER_FILE, water)
  end
end

local function publishWater()
  syncWaterDate()
  local bMax = bottleSize()
  local plan = currentPlan()
  local sip = sipSize()
  local bRem = math.max(0, math.min(bMax, tonumber(water.bottle_remaining_ml) or 0))
  local sipsLeft = math.floor(bRem / math.max(1, sip))
  local now = os.time()
  local nextAt = tonumber(water.next_reminder_at) or (now + waterIntervalSec())
  local nextIn = math.max(0, nextAt - now)
  local nextHm = os.date("%H:%M", nextAt)
  local refillEta = (sipsLeft > 0) and os.date("%H:%M", now + nextIn + (sipsLeft - 1) * waterIntervalSec()) or "Ahora"

  setStateIfChanged("water_ml", water.ml or 0)
  setStateIfChanged("water_goal", waterGoal())
  setStateIfChanged("water_streak", water.streak or 0)
  setStateIfChanged("water_bottle_rem", bRem)
  setStateIfChanged("water_bottle_max", bMax)
  setStateIfChanged("water_sips_left", sipsLeft)
  setStateIfChanged("water_refills_today", water.refills_today or 0)
  setStateIfChanged("water_next_in_sec", nextIn)
  setStateIfChanged("water_next_hm", nextHm)
  setStateIfChanged("water_refill_eta", refillEta)
  setStateIfChanged("water_refill_needed", bRem < sip)
  setStateIfChanged("water_reminders_day", plan.reminders)
  setStateIfChanged("water_sip_calc", sip)
  setStateIfChanged("water_sips_per_bottle", plan.sipsPerBottle)
  setStateIfChanged("water_refills_plan", plan.refillsNeeded)
end

local function scheduleNextWaterReminder(customSec)
  water.next_reminder_at = os.time() + (customSec or waterIntervalSec())
  saveJson(WATER_FILE, water)
  publishWater()
end

local function sendWaterReminder(isTest)
  syncWaterDate()
  local sip = sipSize()
  local bRem = math.max(0, tonumber(water.bottle_remaining_ml) or 0)

  -- Solo alerta inline estilo Nusa (sin toast flotante duplicado de Noctalia)
  if bRem < sip then
    showWaterAlert("refill")
  else
    showWaterAlert("drink")
  end

  if not isTest then
    scheduleNextWaterReminder()
  end
end

local function addWater(delta, fromAlert)
  syncWaterDate()
  local goal = waterGoal()
  local prev = water.ml or 0
  local sip = sipSize()
  local amount = math.floor(tonumber(delta) or sip)
  if amount <= 0 then
    return
  end
  water.ml = prev + amount
  water.bottle_remaining_ml = math.max(0, (tonumber(water.bottle_remaining_ml) or bottleSize()) - amount)
  water.history = water.history or {}
  table.insert(water.history, { ml = amount, at = os.date("%H:%M") })
  water.next_reminder_at = os.time() + waterIntervalSec()
  saveJson(WATER_FILE, water)
  publishWater()

  if prev < goal and water.ml >= goal then
    if fromAlert then
      showWaterAlert("goal")
    else
      bumpNotchCmd("notify:Meta agua lograda")
    end
  elseif (water.bottle_remaining_ml or 0) < sip then
    if fromAlert then
      showWaterAlert("refill")
    else
      bumpNotchCmd(string.format("notify:+%d ml · rellena termo", amount))
    end
  else
    if fromAlert then hideWaterAlert() end
    bumpNotchCmd(string.format("notify:+%d ml · %sL", amount, fmtLiters(water.ml)))
  end
end

local function refillBottle()
  syncWaterDate()
  water.bottle_remaining_ml = bottleSize()
  water.refills_today = (tonumber(water.refills_today) or 0) + 1
  saveJson(WATER_FILE, water)
  publishWater()
  hideWaterAlert()
  bumpNotchCmd("notify:Termo lleno " .. tostring(bottleSize()) .. "ml")
end

local function undoWater()
  syncWaterDate()
  local h = water.history or {}
  if #h == 0 then
    return
  end
  local last = table.remove(h)
  local amt = tonumber(last.ml) or 0
  water.ml = math.max(0, (water.ml or 0) - amt)
  water.bottle_remaining_ml = math.min(bottleSize(), (tonumber(water.bottle_remaining_ml) or 0) + amt)
  saveJson(WATER_FILE, water)
  publishWater()
end

local function resetWater()
  syncWaterDate()
  water.ml = 0
  water.history = {}
  water.bottle_remaining_ml = bottleSize()
  water.refills_today = 0
  water.next_reminder_at = os.time() + waterIntervalSec()
  saveJson(WATER_FILE, water)
  publishWater()
end

function onWaterAction(actionId, _ctx)
  if actionId == "drink" then
    addWater(sipSize())
  elseif actionId == "refill" then
    refillBottle()
  elseif actionId == "refill_drink" then
    refillBottle()
    addWater(sipSize())
  elseif actionId == "snooze" then
    scheduleNextWaterReminder(10 * 60)
    bumpNotchCmd("notify:Agua pospuesta 10m")
  end
end

-- ── To-Do Rápido ─────────────────────────────────────────────────────────────
local todos = loadJson(TODO_FILE, {})

local function publishTodos()
  setStateIfChanged("todos_json", noctalia.json.encode(todos) or "[]")
end

local function addTodo(text, dueDate)
  local clean = noctalia.string.trim(text or "")
  if clean == "" then
    return
  end
  local newId = tostring(os.time()) .. "-" .. tostring(math.random(100, 999))
  local dd = (dueDate and dueDate:match("^%d%d%d%d%-%d%d%-%d%d$")) and dueDate or todayKey()
  table.insert(todos, 1, { id = newId, text = clean, done = false, due_date = dd })
  noctalia.state.set("last_todo_id", newId)
  saveJson(TODO_FILE, todos)
  publishTodos()
end

local function toggleTodo(id)
  for _, item in todos do
    if item.id == id then
      item.done = not item.done
      break
    end
  end
  saveJson(TODO_FILE, todos)
  publishTodos()
end

local function removeTodo(id)
  local nextList = {}
  for _, item in todos do
    if item.id ~= id then
      table.insert(nextList, item)
    end
  end
  todos = nextList
  saveJson(TODO_FILE, todos)
  publishTodos()
end

local function clearDoneTodos()
  local nextList = {}
  for _, item in todos do
    if not item.done then
      table.insert(nextList, item)
    end
  end
  todos = nextList
  saveJson(TODO_FILE, todos)
  publishTodos()
end

-- ── Notas Rápidas (locales en notes.json) ────────────────────────────────────
local notes = loadJson(NOTES_FILE, {})

local function sortNotes()
  table.sort(notes, function(a, b)
    local pa = (a.pinned == true) and 1 or 0
    local pb = (b.pinned == true) and 1 or 0
    if pa ~= pb then return pa > pb end
    return (tonumber(a.updated_at) or 0) > (tonumber(b.updated_at) or 0)
  end)
end

local function publishNotes()
  sortNotes()
  setStateIfChanged("notes_json", noctalia.json.encode(notes) or "[]")
end

local function addNote(rawTitle, rawBody)
  local title = noctalia.string.trim(rawTitle or "")
  local body = noctalia.string.trim(rawBody or "")
  if title == "" and body == "" then return nil end
  if title == "" then
    local firstLine, rest = body:match("^([^\r\n]+)\r?\n?(.*)$")
    title = utf8Clip(firstLine or body, 60)
    if rest and rest ~= "" then body = noctalia.string.trim(rest) end
  end
  local newId = tostring(os.time()) .. "-" .. tostring(math.random(100, 999))
  table.insert(notes, 1, {
    id = newId,
    title = title,
    body = body,
    pinned = false,
    updated_at = os.time(),
  })
  noctalia.state.set("last_note_id", newId)
  saveJson(NOTES_FILE, notes)
  publishNotes()
  return newId
end

local function updateNote(id, rawTitle, rawBody)
  local cleanTitle = noctalia.string.trim(rawTitle or "")
  local cleanBody = noctalia.string.trim(rawBody or "")
  if cleanTitle == "" and cleanBody == "" then return end
  if cleanTitle == "" then cleanTitle = utf8Clip(cleanBody, 60) end
  for _, item in notes do
    if item.id == id then
      item.title = cleanTitle
      item.body = cleanBody
      item.updated_at = os.time()
      break
    end
  end
  saveJson(NOTES_FILE, notes)
  publishNotes()
end

local function togglePinNote(id)
  for _, item in notes do
    if item.id == id then
      item.pinned = not (item.pinned == true)
      break
    end
  end
  saveJson(NOTES_FILE, notes)
  publishNotes()
end

local function removeNote(id)
  local nextList = {}
  for _, item in notes do
    if item.id ~= id then
      table.insert(nextList, item)
    end
  end
  notes = nextList
  saveJson(NOTES_FILE, notes)
  publishNotes()
end

local function findNote(id)
  for _, item in notes do
    if item.id == id then return item end
  end
  return nil
end

local function copyNote(id)
  local item = findNote(id)
  if not item then return end
  local text = item.title or ""
  if item.body and item.body ~= "" then
    text = text .. "\n" .. item.body
  end
  noctalia.copyToClipboard(text, "text/plain")
  noctalia.notify("Nux", "Nota copiada")
end

local function openNoteInEditor(id)
  local item = findNote(id)
  if not item then return end
  noctalia.mkdirAll(NOTES_DIR)
  local safeId = tostring(item.id or "note"):gsub("[^%w%-_]", "")
  local path = NOTES_DIR .. "/" .. safeId .. ".md"
  local content = "# " .. (item.title or "Nota") .. "\n\n" .. (item.body or "") .. "\n"
  noctalia.writeFile(path, content)
  local sh = 'ED="${EDITOR:-}"; [ -z "$ED" ] && for c in nvim micro nano vi; do command -v "$c" >/dev/null 2>&1 && ED="$c" && break; done; '
    .. 'TRM="${TERMINAL:-}"; [ -z "$TRM" ] && for c in kitty foot alacritty ghostty; do command -v "$c" >/dev/null 2>&1 && TRM="$c" && break; done; '
    .. '[ -n "$TRM" ] && [ -n "$ED" ] && setsid "$TRM" -e "$ED" "$1" >/dev/null 2>&1 &'
  noctalia.runAsync({ "sh", "-c", sh, "nux-note-edit", path })
end

-- ── Shelf (archivos temporales con validación + tamaño) ──────────────────────
local shelf = loadJson(SHELF_FILE, {})

local function publishShelf()
  setStateIfChanged("shelf_json", noctalia.json.encode(shelf) or "[]")
end

local function humanSize(bytes)
  if bytes < 1024 then return tostring(bytes) .. " B" end
  if bytes < 1024 * 1024 then return string.format("%.1f KB", bytes / 1024) end
  return string.format("%.1f MB", bytes / (1024 * 1024))
end

local function addShelfItem(rawPath)
  local p = noctalia.string.trim(rawPath or "")
  if p == "" then
    return
  end
  if not noctalia.fileExists(p) then
    noctalia.notify("Nux · Shelf", "La ruta no existe en disco: " .. p)
    return
  end
  for _, it in shelf do
    if it.path == p then
      return
    end
  end
  local name = p:match("([^/]+)$") or p
  local info = noctalia.fileInfo(p)
  local sz = (info and info.size) and humanSize(info.size) or "archivo"
  table.insert(shelf, 1, { id = tostring(os.time()) .. "-" .. math.random(10, 99), name = name, path = p, size = sz })
  if #shelf > 18 then
    table.remove(shelf)
  end
  saveJson(SHELF_FILE, shelf)
  publishShelf()
end

local function removeShelfItem(id)
  local nextShelf = {}
  for _, it in shelf do
    if it.id ~= id then
      table.insert(nextShelf, it)
    end
  end
  shelf = nextShelf
  saveJson(SHELF_FILE, shelf)
  publishShelf()
end

-- ── Pomodoro + historial real de 7 días ──────────────────────────────────────
local focusHist = loadJson(FOCUS_FILE, { days = {}, sessions = {} })

local function publishFocusHist()
  focusHist.days = focusHist.days or {}
  focusHist.sessions = focusHist.sessions or {}
  noctalia.state.set("focus_hist_json", noctalia.json.encode(focusHist) or "{}")
end

local pomo = {
  running = false,
  mode = "focus",   -- "focus" | "short" | "long"
  step = 1,         -- 1..4 dentro de la ronda actual
  remaining = (tonumber(prefVal("focus_minutes", 25)) or 25) * 60,
  total = (tonumber(prefVal("focus_minutes", 25)) or 25) * 60,
  sessions_today = tonumber((focusHist.sessions or {})[todayKey()]) or 0,
  date = todayKey(),
}

local function publishPomo()
  setStateIfChanged("pomo_running", pomo.running)
  setStateIfChanged("pomo_mode", pomo.mode)
  setStateIfChanged("pomo_step", pomo.step)
  setStateIfChanged("pomo_remaining", pomo.remaining)
  setStateIfChanged("pomo_total", pomo.total)
  setStateIfChanged("pomo_sessions", pomo.sessions_today)
end

-- ── Recordatorio de postura (todo el día por defecto, 30 min ergonómico) ────
local posture = {
  elapsed = 0,
  tip_idx = 1,
  checks_today = 0,
  date = todayKey(),
}

local function postureEnabled()
  return prefVal("posture_reminders_enabled", true) ~= false
end

local function postureIntervalSec()
  return math.max(5, tonumber(prefVal("posture_interval_min", 30)) or 30) * 60
end

local function postureOnlyFocus()
  return prefVal("posture_only_during_focus", false) == true
end

local function publishPosture()
  setStateIfChanged("posture_tip_idx", posture.tip_idx)
  setStateIfChanged("posture_checks_today", posture.checks_today)
end

local function triggerPostureAlert(forcePreview)
  if not forcePreview then
    if alertVisible or hiddenByFullscreen then
      posture.elapsed = math.max(0, postureIntervalSec() - 120)
      return
    end
  end
  posture.tip_idx = ((posture.tip_idx) % 4) + 1
  publishPosture()
  showWaterAlert("posture")
end

local function setPomoPhase(modeName, stepNum, autoRun, customMins)
  local fMin = tonumber(prefVal("focus_minutes", 25)) or 25
  local sMin = tonumber(prefVal("short_break_minutes", 5)) or 5
  local lMin = tonumber(prefVal("long_break_minutes", 15)) or 15
  local md = modeName or "focus"
  local m = tonumber(customMins)
  if not m or m <= 0 then
    if md == "short" then m = sMin
    elseif md == "long" then m = lMin
    else m = fMin end
  end
  m = math.max(1, math.floor(m))
  pomo.mode = md
  pomo.step = math.max(1, math.min(4, math.floor(tonumber(stepNum) or pomo.step or 1)))
  pomo.total = m * 60
  pomo.remaining = m * 60
  pomo.running = autoRun == true
  publishPomo()
end

local function setPomoMinutes(mins, modeName)
  setPomoPhase(modeName or "focus", pomo.step, true, mins)
end

function onPomoAction(actionId, _ctx)
  if actionId == "break" then
    setPomoPhase(pomo.step >= 4 and "long" or "short", pomo.step, true)
  elseif actionId == "focus" then
    local nextStep = (pomo.mode == "long") and 1 or math.min(4, (pomo.step or 1) + 1)
    setPomoPhase("focus", nextStep, true)
  end
end

local function recordFocusCompletion(mins)
  local key = todayKey()
  focusHist.days = focusHist.days or {}
  focusHist.sessions = focusHist.sessions or {}
  focusHist.days[key] = (tonumber(focusHist.days[key]) or 0) + mins
  focusHist.sessions[key] = (tonumber(focusHist.sessions[key]) or 0) + 1
  saveJson(FOCUS_FILE, focusHist)
  publishFocusHist()
end

-- ── MPRIS real (Position + Length) + LRC sincronizado + Volumen wpctl ────────
local lastLyricKey = ""
local syncedLines = {} -- { { sec = number, text = string } }
local lastMediaPoll = 0

local function parseLrc(lrcText)
  local out = {}
  for line in (lrcText or ""):gmatch("[^\r\n]+") do
    local mm, ss, txt = line:match("^%[(%d+):(%d+%.?%d*)%]%s*(.+)$")
    if mm and ss and txt then
      table.insert(out, { sec = tonumber(mm) * 60 + tonumber(ss), text = noctalia.string.trim(txt) })
    end
  end
  return out
end

local function lyricForPosition(posSec)
  if #syncedLines == 0 then
    return ""
  end
  local best = syncedLines[1].text
  for _, l in syncedLines do
    if l.sec <= posSec + 0.3 then
      best = l.text
    else
      break
    end
  end
  return best
end

local function fetchLyrics(artist, title)
  local key = (artist or "") .. "|" .. (title or "")
  if key == "|" or key == lastLyricKey then
    return
  end
  lastLyricKey = key
  syncedLines = {}
  noctalia.state.set("media_lyric", "")
  if not title or title == "" then
    return
  end
  local url = "https://lrclib.net/api/get?track_name="
    .. noctalia.string.urlEncode(title)
    .. "&artist_name="
    .. noctalia.string.urlEncode(artist or "")
  noctalia.http({ url = url, method = "GET" }, function(resp)
    if not resp.ok or resp.status ~= 200 then
      return
    end
    local parsed = noctalia.json.decode(resp.body)
    if parsed then
      if type(parsed.syncedLyrics) == "string" and parsed.syncedLyrics ~= "" then
        syncedLines = parseLrc(parsed.syncedLyrics)
        noctalia.state.set("media_lyric", lyricForPosition(0))
      elseif type(parsed.plainLyrics) == "string" and parsed.plainLyrics ~= "" then
        noctalia.state.set("media_lyric", noctalia.string.trim(parsed.plainLyrics:match("([^\r\n]+)") or ""))
      end
    end
  end)
end

local function pollMedia(force)
  local now = os.time()
  local interval = expandedOpen and 2 or 10
  if not force and (now - lastMediaPoll) < interval then
    return
  end
  lastMediaPoll = now
  local cmd = [[python3 -c '
import json, subprocess, re
def sh(args):
    try:
        return subprocess.check_output(args, stderr=subprocess.DEVNULL).decode("utf-8", "replace").strip()
    except Exception:
        return ""
def prop_json(p, prop):
    raw = sh(["busctl", "--user", "--json=short", "get-property", p, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player", prop])
    try:
        return json.loads(raw).get("data") if raw else None
    except Exception:
        return None
def unwrap(meta, key, default=""):
    v = meta.get(key) if isinstance(meta, dict) else None
    if isinstance(v, dict) and "data" in v:
        v = v["data"]
    if isinstance(v, list):
        return v[0] if v else default
    return v if v is not None else default
vol_raw = sh(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])
vm = re.search(r"([0-9.]+)", vol_raw)
vol_pct = int(round(float(vm.group(1)) * 100)) if vm else 0
vol_muted = "MUTED" in vol_raw
lst = sh(["busctl", "--user", "list", "--no-legend"])
players = [l.split()[0] for l in lst.splitlines() if l.startswith("org.mpris.MediaPlayer2.")]
if not players:
    print(json.dumps({"playing": False, "title": "", "artist": "", "player": "", "pos_s": 0, "len_s": 0, "vol": vol_pct, "muted": vol_muted}, ensure_ascii=False))
    raise SystemExit(0)
p = players[0]
st = prop_json(p, "PlaybackStatus") or ""
md = prop_json(p, "Metadata") or {}
pos_raw = prop_json(p, "Position") or 0
title = str(unwrap(md, "xesam:title", ""))
artist = str(unwrap(md, "xesam:artist", ""))
length_us = unwrap(md, "mpris:length", 0)
try:
    len_s = int(length_us) // 1000000
except Exception:
    len_s = 0
try:
    pos_s = int(pos_raw) // 1000000
except Exception:
    pos_s = 0
print(json.dumps({
    "playing": st == "Playing",
    "title": title,
    "artist": artist,
    "player": p.split(".")[3] if len(p.split(".")) > 3 else "player",
    "pos_s": max(0, pos_s),
    "len_s": max(0, len_s),
    "vol": vol_pct,
    "muted": vol_muted,
}, ensure_ascii=False))
']]
  noctalia.runAsync({ "sh", "-c", cmd }, function(res)
    if res.exitCode == 0 and res.stdout ~= "" then
      local parsed = noctalia.json.decode(res.stdout)
      if parsed then
        setStateIfChanged("media_json", noctalia.json.encode(parsed) or "{}")
        if parsed.playing and parsed.title and parsed.title ~= "" then
          fetchLyrics(parsed.artist or "", parsed.title)
          if #syncedLines > 0 then
            setStateIfChanged("media_lyric", lyricForPosition(tonumber(parsed.pos_s) or 0))
          end
        end
      end
    end
  end)
end

-- ── Batería (sysfs) ──────────────────────────────────────────────────────────
local lastBatPoll = 0
local function pollBattery()
  local now = os.time()
  if (now - lastBatPoll) < 60 then
    return
  end
  lastBatPoll = now
  noctalia.runAsync({ "sh", "-c", [[
    for b in /sys/class/power_supply/BAT*; do
      if [ -r "$b/capacity" ]; then
        printf '{"present":true,"pct":%s,"status":"%s"}\n' "$(cat "$b/capacity")" "$(cat "$b/status" 2>/dev/null || echo Unknown)"
        exit 0
      fi
    done
    printf '{"present":false,"pct":100,"status":"AC"}\n'
  ]] }, function(res)
    if res.exitCode == 0 and res.stdout ~= "" then
      setStateIfChanged("battery_json", noctalia.string.trim(res.stdout))
    end
  end)
end

-- ── Gestión de capas inmutables + guardia cursorpos (~6ms) ───────────────────
local closingAnim = false
local closeAnimStartMs = 0
local outsideSinceMs = 0
local lastWatchMs = 0
local cachedBounds = {}

local function refreshExpandedBounds()
  noctalia.runAsync({ "hyprctl", "layers", "-j" }, function(res)
    if res.exitCode ~= 0 or not res.stdout or res.stdout == "" then return end
    local data = noctalia.json.decode(res.stdout)
    if type(data) ~= "table" then return end
    local list = {}
    local pad = 16
    for _, mon in data do
      local levels = mon and mon.levels or nil
      if type(levels) == "table" then
        for _, lvl in levels do
          if type(lvl) == "table" then
            for _, l in lvl do
              local ns = tostring(l and l.namespace or "")
              if ns:find("nux:notch_expanded", 1, true) then
                local x = tonumber(l.x) or 0
                local y = tonumber(l.y) or 0
                local w = tonumber(l.w) or 644
                local h = tonumber(l.h) or 238
                table.insert(list, { x1 = x - pad, y1 = y - 10, x2 = x + w + pad, y2 = y + h + pad })
              end
            end
          end
        end
      end
    end
    if #list > 0 then cachedBounds = list end
  end)
end

local function isPointInsideCached(cx, cy)
  if #cachedBounds == 0 then
    return cx >= 462 and cx <= 1138 and cy >= -10 and cy <= 254
  end
  for _, b in cachedBounds do
    if cx >= b.x1 and cx <= b.x2 and cy >= b.y1 and cy <= b.y2 then return true end
  end
  return false
end

local pollSystem

local function openExpanded(tab, pinFlag)
  if tab and tab ~= "" then noctalia.state.set("notch_tab", tab) end
  if pinFlag ~= nil then noctalia.state.set("notch_pinned", pinFlag) end
  outsideSinceMs = 0
  lastWatchMs = 0
  closingAnim = false
  if not expandedOpen then
    expandedOpen = true
    cachedBounds = {}
    noctalia.setUpdateInterval(80)
    noctalia.layer.hide("notch_pill")
    noctalia.layer.hide("notch_alert")
    noctalia.layer.show("notch_expanded")
    refreshExpandedBounds()
    pollMedia(true)
    pollSystem(true)
    publishWater()
  else
    bumpNotchCmd("cancel-close")
    if tab and tab ~= "" then bumpNotchCmd("tab:" .. tab)
    elseif pinFlag ~= nil then bumpNotchCmd("pin") end
  end
end

local function finishCloseExpanded()
  closingAnim = false
  outsideSinceMs = 0
  lastWatchMs = 0
  cachedBounds = {}
  noctalia.state.set("notch_pinned", false)
  if expandedOpen then
    expandedOpen = false
    noctalia.setUpdateInterval(1000)
    noctalia.layer.hide("notch_expanded")
    if not hiddenByFullscreen then
      noctalia.layer.show(alertVisible and "notch_alert" or "notch_pill")
    end
  end
end

local function startCloseExpanded()
  if not expandedOpen or closingAnim then return end
  closingAnim = true
  closeAnimStartMs = noctalia.nowMs()
  bumpNotchCmd("closing")
end

local function pollHoverBounds()
  if not expandedOpen then return end
  local nowMs = noctalia.nowMs()
  if closingAnim then
    if (nowMs - closeAnimStartMs) >= 110 then finishCloseExpanded() end
    return
  end
  if noctalia.state.get("notch_pinned") == true then
    outsideSinceMs = 0
    return
  end
  if (nowMs - lastWatchMs) < 80 then return end
  local dt = (lastWatchMs > 0) and (nowMs - lastWatchMs) or 80
  lastWatchMs = nowMs
  if #cachedBounds == 0 then refreshExpandedBounds() end
  noctalia.runAsync({ "hyprctl", "cursorpos" }, function(res)
    if not expandedOpen or res.exitCode ~= 0 then return end
    if noctalia.state.get("notch_pinned") == true then outsideSinceMs = 0; return end
    local xs, ys = (res.stdout or ""):match("(-?%d+),%s*(-?%d+)")
    local cx, cy = tonumber(xs), tonumber(ys)
    if not cx or not cy then return end
    if isPointInsideCached(cx, cy) then
      outsideSinceMs = 0
      if closingAnim then closingAnim = false; bumpNotchCmd("cancel-close") end
    else
      outsideSinceMs += dt
      if outsideSinceMs >= 180 then startCloseExpanded() end
    end
  end)
end

local lastFsPoll = 0
local function pollFullscreen()
  local now = os.time()
  if (now - lastFsPoll) < 5 then return end
  lastFsPoll = now
  if prefVal("hide_on_fullscreen", true) == false then
    if hiddenByFullscreen then
      hiddenByFullscreen = false
      noctalia.layer.show(expandedOpen and "notch_expanded" or "notch_pill")
    end
    return
  end
  noctalia.runAsync({ "hyprctl", "activewindow", "-j" }, function(res)
    if res.exitCode ~= 0 then return end
    local parsed = noctalia.json.decode(res.stdout or "")
    local fs = parsed and tonumber(parsed.fullscreen) or 0
    if fs >= 1 and not hiddenByFullscreen then
      hiddenByFullscreen = true
      noctalia.layer.hide("notch_expanded")
      noctalia.layer.hide("notch_alert")
      noctalia.layer.hide("notch_pill")
      expandedOpen = false
    elseif fs == 0 and hiddenByFullscreen then
      hiddenByFullscreen = false
      noctalia.layer.show(alertVisible and "notch_alert" or "notch_pill")
    end
  end)
end

-- ── Clima MET Norway (cache 30 min) + FX (cache 12h) ─────────────────────────
local lastWeatherFetch = 0
local function fetchWeather(force)
  local now = os.time()
  if not force and (now - lastWeatherFetch) < 1800 then return end
  lastWeatherFetch = now
  local lat = prefVal("latitude", "4.7110")
  local lon = prefVal("longitude", "-74.0721")
  local url = "https://api.met.no/weatherapi/locationforecast/2.0/compact?lat="
    .. noctalia.string.urlEncode(tostring(lat))
    .. "&lon=" .. noctalia.string.urlEncode(tostring(lon))
  noctalia.http({
    url = url,
    method = "GET",
    headers = { "User-Agent: nux/0.3 github.com/programadorisgod/configuracion" },
  }, function(resp)
    if not resp.ok or resp.status ~= 200 then return end
    local parsed = noctalia.json.decode(resp.body)
    if parsed and parsed.properties and parsed.properties.timeseries and parsed.properties.timeseries[1] then
      local cur = parsed.properties.timeseries[1].data
      local details = cur.instant and cur.instant.details or {}
      local sym = (cur.next_1_hours and cur.next_1_hours.summary and cur.next_1_hours.summary.symbol_code) or "clear"
      local info = {
        temp_c = details.air_temperature or 0,
        humidity = details.relative_humidity or 0,
        wind_ms = details.wind_speed or 0,
        symbol = sym,
        updated_at = os.date("%H:%M"),
      }
      saveJson(WEATHER_CACHE, info)
      noctalia.state.set("weather_json", noctalia.json.encode(info) or "{}")
    end
  end)
end

local lastFxFetch = 0
local function fetchFxRates(force)
  local now = os.time()
  if not force and (now - lastFxFetch) < 43200 then return end
  lastFxFetch = now
  noctalia.http({ url = "https://open.er-api.com/v6/latest/USD", method = "GET" }, function(resp)
    if not resp.ok or resp.status ~= 200 then return end
    local parsed = noctalia.json.decode(resp.body)
    if parsed and parsed.rates then
      local data = { base = "USD", date = todayKey(), rates = parsed.rates }
      saveJson(FX_CACHE, data)
      noctalia.state.set("fx_json", noctalia.json.encode(data) or "{}")
    end
  end)
end

-- ── Telemetría Sistema (CPU/RAM/Disco/Red) para widget `system` ──────────────
local lastSysPoll = 0
local prevNetIface, prevNetRx, prevNetTx, prevNetTs = "", 0, 0, 0
local prevCpuTot, prevCpuIdle = 0, 0

pollSystem = function(force)
  local now = os.time()
  local interval = expandedOpen and 3 or 60
  if not force and (now - lastSysPoll) < interval then return end
  lastSysPoll = now
  noctalia.runAsync({ "bash", "-c", [[
    cpu_c=0; acpi_c=0; gpu_c=0
    for d in /sys/class/hwmon/hwmon*; do
      n=$(cat "$d/name" 2>/dev/null || echo "")
      t=$(cat "$d/temp1_input" 2>/dev/null || echo "0")
      tc=$((t / 1000))
      if [ "$n" = "coretemp" ] || [ "$n" = "k10temp" ]; then cpu_c=$tc
      elif [ "$n" = "acpitz" ]; then acpi_c=$tc
      elif [ "$n" = "amdgpu" ] || [ "$n" = "nouveau" ]; then gpu_c=$tc; fi
    done
    read -r _ u ni sy id io ir si st _ < /proc/stat
    c_tot=$((u + ni + sy + id + io + ir + si + st))
    c_idle=$((id + io))
    mem_tot=$(awk '/MemTotal:/ {print $2}' /proc/meminfo)
    mem_av=$(awk '/MemAvailable:/ {print $2}' /proc/meminfo)
    mem_used=$((mem_tot - mem_av))
    load1=$(awk '{print $1}' /proc/loadavg)
    read -r d_tot d_used d_pct < <(df -BG / | awk 'NR==2 {gsub("G","",$2); gsub("G","",$3); gsub("%","",$5); print $2, $3, $5}')
    iface=$(ip -o -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')
    rx=0; tx=0
    if [ -n "$iface" ] && [ -r "/sys/class/net/$iface/statistics/rx_bytes" ]; then
      rx=$(cat "/sys/class/net/$iface/statistics/rx_bytes" 2>/dev/null || echo 0)
      tx=$(cat "/sys/class/net/$iface/statistics/tx_bytes" 2>/dev/null || echo 0)
    else
      iface="offline"
    fi
    printf '{"cpu_c":%d,"acpi_c":%d,"gpu_c":%d,"cpu_tot":%s,"cpu_idle":%s,"ram_used_mb":%d,"ram_total_mb":%d,"load1":"%s","disk_used_g":%d,"disk_total_g":%d,"disk_pct":%d,"net_iface":"%s","net_rx":%s,"net_tx":%s}\n' \
      "$cpu_c" "$acpi_c" "$gpu_c" "$c_tot" "$c_idle" "$((mem_used / 1024))" "$((mem_tot / 1024))" "$load1" \
      "${d_used:-0}" "${d_tot:-0}" "${d_pct:-0}" "$iface" "$rx" "$tx"
  ]] }, function(res)
    if res.exitCode == 0 and res.stdout ~= "" then
      local parsed = noctalia.json.decode(noctalia.string.trim(res.stdout))
      if type(parsed) == "table" then
        local cTot = tonumber(parsed.cpu_tot) or 0
        local cIdle = tonumber(parsed.cpu_idle) or 0
        local cpuPct = 0
        if prevCpuTot > 0 and cTot > prevCpuTot and cIdle >= prevCpuIdle then
          local dtC = cTot - prevCpuTot
          local diC = cIdle - prevCpuIdle
          cpuPct = math.max(0, math.min(100, math.floor(((dtC - diC) / dtC) * 100 + 0.5)))
        end
        prevCpuTot, prevCpuIdle = cTot, cIdle
        parsed.cpu_pct = cpuPct
        local ts = os.time()
        local iface = tostring(parsed.net_iface or "offline")
        local rx = tonumber(parsed.net_rx) or 0
        local tx = tonumber(parsed.net_tx) or 0
        local rxKbs, txKbs = 0, 0
        if prevNetIface == iface and prevNetTs > 0 and ts > prevNetTs and rx >= prevNetRx and tx >= prevNetTx then
          local dt = ts - prevNetTs
          rxKbs = (rx - prevNetRx) / 1024 / dt
          txKbs = (tx - prevNetTx) / 1024 / dt
        end
        prevNetIface, prevNetRx, prevNetTx, prevNetTs = iface, rx, tx, ts
        parsed.net_rx_kbs = math.floor(rxKbs + 0.5)
        parsed.net_tx_kbs = math.floor(txKbs + 0.5)
        noctalia.state.set("sys_json", noctalia.json.encode(parsed) or "{}")
      end
    end
  end)
end

-- ── Google Calendar (.ics privado en Secret Service, cero argv plano) ────────
local gcalEvents = {}
local lastGcalFetch = 0

local function publishGcalCache()
  setStateIfChanged("gcal_events_json", noctalia.json.encode(gcalEvents) or "[]")
end

local function unescapeIcs(s)
  return tostring(s or "")
    :gsub("\\n", " ")
    :gsub("\\,", ",")
    :gsub("\\;", ";")
    :gsub("\\\\", "\\")
end

local function parseIcsDateTime(raw)
  local v = tostring(raw or ""):gsub("%s+$", "")
  local y, m, d, hh, mm, ss, z = v:match("^(%d%d%d%d)(%d%d)(%d%d)T(%d%d)(%d%d)(%d%d)(Z?)$")
  if y then
    if z == "Z" then
      local localT = os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = tonumber(hh), min = tonumber(mm), sec = tonumber(ss) })
      local nowT = os.time()
      local off = os.difftime(nowT, os.time(os.date("!*t", nowT)))
      local adj = os.date("*t", localT + off)
      return string.format("%04d-%02d-%02d", adj.year, adj.month, adj.day), string.format("%02d:%02d", adj.hour, adj.min), false
    end
    return string.format("%s-%s-%s", y, m, d), string.format("%s:%s", hh, mm), false
  end
  local dy, dm, dd = v:match("^(%d%d%d%d)(%d%d)(%d%d)")
  if dy then
    return string.format("%s-%s-%s", dy, dm, dd), "Todo el día", true
  end
  return nil
end

local function parseIcs(text)
  local unfolded = tostring(text or ""):gsub("\r\n", "\n"):gsub("\n[ \t]", "")
  local out = {}
  local inEvt = false
  local cur = {}
  local nowT = os.time()
  local minDate = os.date("%Y-%m-%d", nowT - 40 * 86400)
  local maxDate = os.date("%Y-%m-%d", nowT + 120 * 86400)

  for line in unfolded:gmatch("[^\n]+") do
    if line == "BEGIN:VEVENT" then
      inEvt = true
      cur = {}
    elseif line == "END:VEVENT" and inEvt then
      inEvt = false
      if cur.date and cur.summary and cur.date >= minDate and cur.date <= maxDate then
        table.insert(out, cur)
      end
      cur = {}
    elseif inEvt then
      local k, v = line:match("^([^:]+):(.*)$")
      if k and v then
        local baseKey = k:match("^([^;]+)") or k
        if baseKey == "DTSTART" then
          local dt, tm, allDay = parseIcsDateTime(v)
          if dt then cur.date = dt; cur.time = tm; cur.all_day = allDay end
        elseif baseKey == "SUMMARY" then
          cur.summary = noctalia.string.trim(unescapeIcs(v))
        elseif baseKey == "LOCATION" then
          cur.location = noctalia.string.trim(unescapeIcs(v))
        end
      end
    end
  end

  table.sort(out, function(a, b)
    if a.date ~= b.date then return a.date < b.date end
    return tostring(a.time or "") < tostring(b.time or "")
  end)
  return out
end

local function refreshGcalStatus()
  noctalia.runAsync({ "secret-tool", "lookup", "service", "nux", "key", "google_calendar_ics_url" }, function(res)
    local hasKey = (res.exitCode == 0 and noctalia.string.trim(res.stdout or "") ~= "")
    local hasCfg = (noctalia.string.trim(tostring(noctalia.getConfig("google_calendar_ics_url") or "")) ~= "")
    noctalia.state.set("gcal_configured", hasKey or hasCfg)
    if hasKey or hasCfg then
      noctalia.state.set("gcal_status", string.format("ICS listo · %d eventos", #gcalEvents))
    else
      noctalia.state.set("gcal_status", "Sin URL .ics configurada")
    end
  end)
end

local function fetchGoogleCalendar(force)
  if prefVal("enable_google_calendar", false) ~= true then return end
  local now = os.time()
  if not force and (now - lastGcalFetch) < 1800 then return end
  lastGcalFetch = now

  noctalia.state.set("gcal_status", "Sincronizando…")
  noctalia.runAsync({ "bash", "-c", [[
    url=$(secret-tool lookup service nux key google_calendar_ics_url 2>/dev/null || true)
    if [ -z "$url" ]; then exit 44; fi
    case "$url" in
      https://*|http://*) ;;
      *) exit 45 ;;
    esac
    printf 'url = "%s"\n' "$(printf '%s' "$url" | sed 's/\\/\\\\/g; s/"/\\"/g')" | curl -fsSL --max-time 15 -K -
  ]] }, function(res)
    if res.exitCode == 44 then
      local fallbackUrl = noctalia.string.trim(tostring(noctalia.getConfig("google_calendar_ics_url") or ""))
      if fallbackUrl == "" then
        noctalia.state.set("gcal_configured", false)
        noctalia.state.set("gcal_status", "Sin URL .ics configurada")
        return
      end
      noctalia.http({ url = fallbackUrl, method = "GET" }, function(resp)
        if resp.ok and resp.status == 200 and resp.body and resp.body:find("BEGIN:VCALENDAR", 1, true) then
          gcalEvents = parseIcs(resp.body)
          saveJson(GCAL_CACHE, { updated_at = os.date("%H:%M"), events = gcalEvents })
          publishGcalCache()
          noctalia.state.set("gcal_configured", true)
          noctalia.state.set("gcal_last_sync", os.date("%H:%M"))
          noctalia.state.set("gcal_status", string.format("OK %s · %d eventos", os.date("%H:%M"), #gcalEvents))
        else
          noctalia.state.set("gcal_status", "Error descargando .ics")
        end
      end)
      return
    elseif res.exitCode ~= 0 then
      noctalia.state.set("gcal_status", "Error descargando .ics (" .. tostring(res.exitCode) .. ")")
      return
    end
    local body = tostring(res.stdout or "")
    if not body:find("BEGIN:VCALENDAR", 1, true) then
      noctalia.state.set("gcal_status", "Respuesta .ics inválida")
      return
    end
    gcalEvents = parseIcs(body)
    saveJson(GCAL_CACHE, { updated_at = os.date("%H:%M"), events = gcalEvents })
    publishGcalCache()
    noctalia.state.set("gcal_configured", true)
    noctalia.state.set("gcal_last_sync", os.date("%H:%M"))
    noctalia.state.set("gcal_status", string.format("OK %s · %d eventos", os.date("%H:%M"), #gcalEvents))
  end)
end

local function saveGcalIcsFromFile(tmpPath)
  noctalia.runAsync({ "bash", "-c", [[
    f="$1"
    if [ ! -r "$f" ]; then echo "missing"; exit 1; fi
    url=$(tr -d '\r\n' < "$f")
    dd if=/dev/zero of="$f" bs=1 count="$(wc -c < "$f")" conv=notrunc status=none 2>/dev/null || true
    rm -f "$f"
    case "$url" in
      https://*|http://*) ;;
      *) echo "invalid_url"; exit 2 ;;
    esac
    printf '%s' "$url" | secret-tool store --label="Nux Google Calendar ICS" service nux key google_calendar_ics_url
  ]], "_", tostring(tmpPath or "") }, function(res)
    if res.exitCode == 0 then
      prefs["enable_google_calendar"] = true
      saveJson(PREFS_FILE, prefs)
      publishPrefs()
      noctalia.state.set("gcal_configured", true)
      noctalia.state.set("gcal_status", "URL guardada cifrada. Sincronizando…")
      fetchGoogleCalendar(true)
    elseif res.exitCode == 2 then
      noctalia.state.set("gcal_status", "URL inválida (usa https://…basic.ics)")
    else
      noctalia.state.set("gcal_status", "Error guardando en Secret Service")
    end
  end)
end

local function clearGcalIcs()
  noctalia.runAsync({ "secret-tool", "clear", "service", "nux", "key", "google_calendar_ics_url" }, function()
    gcalEvents = {}
    saveJson(GCAL_CACHE, { updated_at = "", events = {} })
    publishGcalCache()
    prefs["enable_google_calendar"] = false
    saveJson(PREFS_FILE, prefs)
    publishPrefs()
    noctalia.state.set("gcal_configured", false)
    noctalia.state.set("gcal_status", "URL .ics eliminada")
  end)
end

-- ── Tick & IPC ───────────────────────────────────────────────────────────────
local function boot()
  ensureDir()
  publishPrefs()
  publishWater()
  publishTodos()
  publishNotes()
  publishShelf()
  publishFocusHist()
  publishPomo()
  syncNativeNotifSuppression()
  local cw = loadJson(WEATHER_CACHE, nil)
  if cw then noctalia.state.set("weather_json", noctalia.json.encode(cw) or "{}") end
  local cf = loadJson(FX_CACHE, nil)
  if cf then noctalia.state.set("fx_json", noctalia.json.encode(cf) or "{}") end
  local cg = loadJson(GCAL_CACHE, nil)
  if cg and type(cg.events) == "table" then
    gcalEvents = cg.events
    publishGcalCache()
    if cg.updated_at and cg.updated_at ~= "" then
      noctalia.state.set("gcal_last_sync", tostring(cg.updated_at))
    end
  else
    publishGcalCache()
  end
  fetchWeather(true)
  fetchFxRates(false)
  pollMedia(true)
  pollBattery()
  pollSystem(true)
  refreshGcalStatus()
  fetchGoogleCalendar(true)
  noctalia.layer.show("notch_pill")
end

local booted = false
local lastSecondTick = 0

function update()
  if not booted then
    booted = true
    noctalia.setUpdateInterval(1000)
    boot()
  end

  local now = os.time()
  if now ~= lastSecondTick then
    lastSecondTick = now

    if pomo.date ~= todayKey() then
      pomo.date = todayKey()
      pomo.sessions_today = 0
    end

    if pomo.running then
      if pomo.remaining > 0 then
        pomo.remaining -= 1
        publishPomo()
      else
        pomo.running = false
        if pomo.mode == "focus" then
          pomo.sessions_today += 1
          recordFocusCompletion(math.max(1, math.floor(pomo.total / 60)))
          if pomo.step >= 4 then
            setPomoPhase("long", 4, false)
            showWaterAlert("pomo-long")
          else
            setPomoPhase("short", pomo.step, false)
            showWaterAlert("pomo-break")
          end
        elseif pomo.mode == "long" then
          setPomoPhase("focus", 1, false)
          showWaterAlert("pomo-focus")
        else
          setPomoPhase("focus", math.min(4, (pomo.step or 1) + 1), false)
          showWaterAlert("pomo-focus")
        end
        publishPomo()
      end
    end

    -- Auto-cierre para notificaciones del sistema no críticas (cola FIFO)
    if alertVisible and alertMode == "sys-notif" and sysNotifExpiresAt > 0 and now >= sysNotifExpiresAt then
      hideWaterAlert()
    end

    -- Motor automático de postura (persistente hasta pulsar Listo/Luego)
    if posture.date ~= todayKey() then
      posture.date = todayKey()
      posture.checks_today = 0
      publishPosture()
    end
    if postureEnabled() then
      local shouldTick = (not postureOnlyFocus()) or (pomo.running and pomo.mode == "focus")
      if shouldTick then
        posture.elapsed += 1
        if posture.elapsed >= postureIntervalSec() then
          triggerPostureAlert(false)
        end
      end
    end

    -- Motor automático de recordatorios de agua
    if waterAutoEnabled() and isWithinWaterWindow() and (water.ml or 0) < waterGoal() then
      if now >= (tonumber(water.next_reminder_at) or (now + waterIntervalSec())) then
        sendWaterReminder(false)
      end
    end
    -- Solo publicar water_next_in_sec cada segundo si el notch está abierto (en reposo actualiza cada 15s)
    if expandedOpen or (now % 15 == 0) then
      publishWater()
    end
  end

  pollMedia(false)
  pollBattery()
  pollSystem(false)
  pollFullscreen()
  pollHoverBounds()
  fetchWeather(false)
  fetchFxRates(false)
  fetchGoogleCalendar(false)
end

-- ── Dependencias multi-distro (nux-deps.sh) + Smart OCR seguro ───────────────
local lastDepsCmd = ""

local function depsHelperPath()
  return HOME .. "/.local/bin/nux-deps.sh"
end

local function installDepsFeature(feature)
  local feat = tostring(feature or "ocr")
  noctalia.state.set("deps_status", "Instalando " .. feat .. "…")
  noctalia.runAsync({ depsHelperPath(), "install", feat, "--mode", "auto" }, function(res)
    local parsed = noctalia.json.decode(res.stdout or "")
    if res.exitCode == 0 and parsed and parsed.ok then
      noctalia.state.set("deps_status", "Deps OK (" .. feat .. ")")
      noctalia.notify("Nux · Dependencias", "Instalación completada (" .. feat .. "). Ya puedes usarlo.")
    elseif parsed and parsed.cancelled then
      noctalia.state.set("deps_status", "Instalación cancelada")
    else
      local hint = (parsed and parsed.cmd and parsed.cmd ~= "") and parsed.cmd or "Revisa tu gestor de paquetes"
      noctalia.state.set("deps_status", "Error instalando " .. feat)
      noctalia.notifyError("Nux · Dependencias", "No se pudo instalar automáticamente.\n" .. hint)
    end
  end)
end

function onDepsAction(actionId, ctx)
  local feat = (ctx and ctx ~= "") and tostring(ctx) or "ocr"
  if actionId == "install" then
    installDepsFeature(feat)
  elseif actionId == "copy" and lastDepsCmd ~= "" then
    noctalia.copyToClipboard(lastDepsCmd, "text/plain")
    noctalia.notify("Nux · Dependencias", "Comando copiado al portapapeles.")
  end
end

local function notifyMissingDeps(feat, parsed)
  local missingTxt = "dependencias"
  if parsed and type(parsed.missing) == "table" and #parsed.missing > 0 then
    missingTxt = table.concat(parsed.missing, ", ")
  end
  local cmd = (parsed and type(parsed.cmd) == "string") and parsed.cmd or ""
  lastDepsCmd = cmd
  local distro = (parsed and type(parsed.distro) == "string") and parsed.distro or "Linux"
  local body = "Falta: " .. missingTxt .. " (" .. distro .. ")"
  local actions = {}
  if cmd ~= "" then
    body = body .. "\n" .. cmd
    table.insert(actions, { id = "install", label = "Instalar ahora" })
    table.insert(actions, { id = "copy", label = "Copiar comando" })
  end
  noctalia.state.set("deps_status", "Falta: " .. missingTxt)
  noctalia.notify("Nux · Faltan deps (" .. feat .. ")", body, {
    actions = actions,
    onAction = "onDepsAction",
    context = feat,
  })
end

local function checkDeps(feat, notifyIfOk)
  local f = tostring(feat or "all")
  noctalia.runAsync({ depsHelperPath(), "check", f }, function(res)
    local parsed = noctalia.json.decode(res.stdout or "")
    if parsed and parsed.ok then
      noctalia.state.set("deps_status", "Deps OK")
      if notifyIfOk then
        noctalia.notify("Nux · Dependencias", "Todas las dependencias están listas (" .. tostring(parsed.distro or "Linux") .. ").")
      end
    elseif parsed then
      notifyMissingDeps(f, parsed)
    else
      noctalia.state.set("deps_status", "Falta nux-deps.sh")
      noctalia.notifyError("Nux · Dependencias", "Ejecuta ./install.sh para instalar ~/.local/bin/nux-deps.sh")
    end
  end)
end

local function runSmartOcr()
  noctalia.runAsync({ depsHelperPath(), "check", "ocr" }, function(chk)
    local parsed = noctalia.json.decode(chk.stdout or "")
    if parsed and not parsed.ok then
      notifyMissingDeps("ocr", parsed)
      return
    end
    local ocrBin = HOME .. "/.local/bin/nux-ocr.sh"
    noctalia.runAsync({ "setsid", "-f", ocrBin }, function() end)
  end)
end

function onIpc(event, payload)
  if event == "water-add" then addWater(payload, false)
  elseif event == "water-alert-drank" then addWater(sipSize(), true)
  elseif event == "water-alert-refilled" then refillBottle()
  elseif event == "water-alert-snooze" then
    scheduleNextWaterReminder(10 * 60)
    hideWaterAlert()
    bumpNotchCmd("notify:Agua pospuesta 10m")
  elseif event == "water-alert-dismiss" then hideWaterAlert()
  elseif event == "water-alert-test-drink" then showWaterAlert("drink")
  elseif event == "water-alert-test-refill" then showWaterAlert("refill")
  elseif event == "water-step-bottle" then
    local step = tonumber(payload) or 0
    local nextB = math.max(250, math.min(3000, bottleSize() + step))
    setPref("water_bottle_ml", tostring(nextB))
    water.bottle_remaining_ml = math.min(nextB, tonumber(water.bottle_remaining_ml) or nextB)
    saveJson(WATER_FILE, water)
    publishWater()
  elseif event == "water-step-hour" then
    local which, deltaStr = tostring(payload or ""):match("^([^|]+)|(.*)$")
    local d = tonumber(deltaStr) or 0
    if which == "start" then
      local nh = math.max(0, math.min(waterEndH() - 1, waterStartH() + d))
      setPref("water_active_start", tostring(nh))
    elseif which == "end" then
      local nh = math.max(waterStartH() + 1, math.min(24, waterEndH() + d))
      setPref("water_active_end", tostring(nh))
    end
    publishWater()
  elseif event == "water-refill" then refillBottle()
  elseif event == "water-snooze" then scheduleNextWaterReminder((tonumber(payload) or 10) * 60)
  elseif event == "water-undo" then undoWater()
  elseif event == "water-reset" then resetWater()
  elseif event == "water-toggle-auto" then setPref("water_reminders_enabled", waterAutoEnabled() and "false" or "true")
  elseif event == "water-test-notify" then sendWaterReminder(true)
  elseif event == "pref-set" then
    local k, v = tostring(payload or ""):match("^([^=]+)=(.*)$")
    if k and v then
      setPref(k, v)
      publishWater()
      if k == "sys_notif_enabled" or k == "sys_notif_hide_native" then
        syncNativeNotifSuppression()
      end
    end
  elseif event == "pomo-start" then
    local mins = tonumber(payload)
    if mins and mins > 0 then setPomoMinutes(mins, "focus")
    else pomo.running = true; publishPomo() end
  elseif event == "pomo-pause" then pomo.running = false; publishPomo()
  elseif event == "pomo-reset" then
    if payload == "round" or (not pomo.running and pomo.remaining >= pomo.total) then
      setPomoPhase("focus", 1, false)
    else
      setPomoPhase(pomo.mode, pomo.step, false)
    end
  elseif event == "pomo-jump" then
    local pStr = tostring(payload or "")
    if pStr == "long" then
      setPomoPhase("long", 4, false)
    else
      local md, st = pStr:match("^([^|]+)|(%d+)$")
      if md and st then
        setPomoPhase(md, tonumber(st), false)
      end
    end
  elseif event == "pomo-break" then
    setPomoPhase("short", pomo.step, true, tonumber(payload))
  elseif event == "pomo-alert-start" then
    hideWaterAlert()
    pomo.running = true
    publishPomo()
  elseif event == "pomo-alert-test" then
    showWaterAlert(tostring(payload or "") ~= "" and tostring(payload) or "pomo-break")
  elseif event == "sys-notif" then
    local parsed = noctalia.json.decode(tostring(payload or ""))
    if type(parsed) == "table" then enqueueSysNotif(parsed) end
  elseif event == "sys-notif-dismiss" then
    hideWaterAlert()
  elseif event == "sys-notif-toggle" then
    local nextVal = not sysNotifEnabled()
    setPref("sys_notif_enabled", nextVal and "true" or "false")
    syncNativeNotifSuppression()
  elseif event == "sys-notif-test" then
    local urg = tonumber(payload) or 1
    enqueueSysNotif({
      app = (urg >= 2) and "Sistema" or "Discord",
      summary = (urg >= 2) and "Alerta crítica" or "Mensaje nuevo",
      body = (urg >= 2) and "Requiere tu confirmación" or "Hola desde el notch de Nux",
      urgency = urg,
    })
  elseif event == "posture-toggle" then
    setPref("posture_reminders_enabled", postureEnabled() and "false" or "true")
  elseif event == "posture-ack" then
    hideWaterAlert()
    posture.elapsed = 0
    posture.checks_today += 1
    publishPosture()
  elseif event == "posture-snooze" then
    hideWaterAlert()
    posture.elapsed = math.max(0, postureIntervalSec() - 300)
  elseif event == "posture-test" then
    local forced = tonumber(payload)
    if forced and forced >= 1 and forced <= 4 then
      posture.tip_idx = forced
      publishPosture()
      showWaterAlert("posture")
    else
      triggerPostureAlert(true)
    end
  elseif event == "todo-add" then addTodo(payload)
  elseif event == "todo-add-dated" then
    local dd, txt = tostring(payload or ""):match("^([^|]+)|(.*)$")
    if dd and txt then addTodo(txt, dd) else addTodo(payload) end
  elseif event == "gcal-save-file" then saveGcalIcsFromFile(payload)
  elseif event == "gcal-clear" then clearGcalIcs()
  elseif event == "gcal-sync" then fetchGoogleCalendar(true)
  elseif event == "gcal-status" then refreshGcalStatus()
  elseif event == "todo-toggle" then toggleTodo(payload)
  elseif event == "todo-remove" then removeTodo(payload)
  elseif event == "todo-clear-done" then clearDoneTodos()
  elseif event == "note-add" then
    local p = tostring(payload or "")
    local t, b = p:match("^([^|]*)|(.*)$")
    if t ~= nil then addNote(t, b) else addNote(p, "") end
  elseif event == "note-update" then
    local nid, t, b = tostring(payload or ""):match("^([^|]+)|([^|]*)|(.*)$")
    if nid then updateNote(nid, t, b) end
  elseif event == "note-pin" then togglePinNote(payload)
  elseif event == "note-delete" then removeNote(payload)
  elseif event == "note-copy" then copyNote(payload)
  elseif event == "note-open-editor" then openNoteInEditor(payload)
  elseif event == "note-quick-clip" then
    local txt = noctalia.string.trim(noctalia.clipboardText() or "")
    if txt ~= "" then
      local first, rest = txt:match("^([^\r\n]+)\r?\n?(.*)$")
      local title = utf8Clip(first or txt, 60)
      addNote(title, rest or "")
      openExpanded("notes", true)
    else
      openExpanded("notes-new", true)
    end
  elseif event == "shelf-add" then addShelfItem(payload)
  elseif event == "shelf-add-clip" then addShelfItem(noctalia.clipboardText() or "")
  elseif event == "shelf-remove" then removeShelfItem(payload)
  elseif event == "shelf-open" then
    if payload and payload ~= "" then noctalia.runAsync({ "xdg-open", payload }) end
  elseif event == "clip-clear-unpinned" then
    noctalia.runAsync({ HOME .. "/.local/bin/nux-clip", "clear" }, function()
      bumpNotchCmd("clip-refresh")
    end)
  elseif event == "weather-refresh" then fetchWeather(true)
  elseif event == "fx-refresh" then fetchFxRates(true)
  elseif event == "settings-refresh" then publishPrefs()
  elseif event == "notch-toggle" then
    if expandedOpen then finishCloseExpanded() else openExpanded(nil, true) end
  elseif event == "notch-open" then openExpanded(nil, payload == "pin")
  elseif event == "notch-close" then finishCloseExpanded()
  elseif event == "notch-tab" then openExpanded(tostring(payload or "media"), true)
  elseif event == "notch-pin" then
    local nextPin = not (noctalia.state.get("notch_pinned") == true)
    openExpanded(nil, nextPin)
  elseif event == "notch-notify" then bumpNotchCmd("notify:" .. tostring(payload or ""))
  elseif event == "notch-show" then
    noctalia.layer.show(expandedOpen and "notch_expanded" or "notch_pill")
  elseif event == "deps-check" then checkDeps(payload ~= "" and payload or "all", true)
  elseif event == "deps-install" then installDepsFeature(payload ~= "" and payload or "ocr")
  elseif event == "ocr" then
    runSmartOcr()
  end
end
