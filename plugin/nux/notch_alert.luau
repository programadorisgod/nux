--!nonstrict
-- Capa [[layer]] inmutable para alertas inline estilo Nusa (Time to Drink / Time to Refill).
-- Separada de notch_pill para nunca redimensionar superficies en Hyprland (0 bugs de origen/recorte).

local function sendService(ev, payload)
  noctalia.runAsync({
    "noctalia", "msg", "plugin",
    "programadorisgod/nux:nux-service",
    "all", ev, tostring(payload or ""),
  })
end

local function isEn()
  return tostring(noctalia.state.get("cfg_lang") or "es") == "en"
end

local function fmtLiters(ml)
  local v = tonumber(ml) or 0
  if v % 100 == 0 then return string.format("%.1f", v / 1000) end
  return string.format("%.2f", v / 1000)
end

local function getShellFill()
  return (noctalia.state.get("cfg_notch_glass") == true) and "#0b0f18df" or "#060608fa"
end

local alertAlpha = 0.25
local enterMs = 1
local exitMs = 0
local exitEv = ""
local pulseT = 0
local pulseActive = true
local MAX_PULSE_SEC = 20

local function easeOutCubic(t)
  local inv = 1 - math.max(0, math.min(1, t))
  return 1 - inv * inv * inv
end

local function hexByte(n)
  local v = math.max(0, math.min(255, math.floor(n + 0.5)))
  return string.format("%02x", v)
end

local function blendHex(a, b, t)
  local r1, g1, b1 = tonumber(a:sub(2, 3), 16) or 0, tonumber(a:sub(4, 5), 16) or 0, tonumber(a:sub(6, 7), 16) or 0
  local r2, g2, b2 = tonumber(b:sub(2, 3), 16) or 0, tonumber(b:sub(4, 5), 16) or 0, tonumber(b:sub(6, 7), 16) or 0
  local r = r1 + (r2 - r1) * t
  local g = g1 + (g2 - g1) * t
  local bl = b1 + (b2 - b1) * t
  return string.format("#%s%s%s", hexByte(r), hexByte(g), hexByte(bl))
end

local function startEnterAnim()
  alertAlpha = 0.25
  enterMs = 1
  exitMs = 0
  exitEv = ""
  pulseT = 0
  pulseActive = true
  layer.setNeedsFrameTick(true)
end

local function triggerExit(ev)
  if exitMs > 0 then return end
  exitEv = ev
  exitMs = 1
  pulseActive = false
  layer.setNeedsFrameTick(true)
end

function onFrameTick(deltaMs)
  local dt = math.min(50, tonumber(deltaMs) or 16)
  local keep = false

  if exitMs > 0 then
    exitMs += dt
    local p = exitMs / 115
    if p >= 1 then
      alertAlpha = 0.0
      local ev = exitEv
      exitMs = 0
      exitEv = ""
      layer.setNeedsFrameTick(false)
      render()
      sendService(ev, "")
      return
    else
      alertAlpha = 1.0 - (p * p)
      keep = true
    end
  else
    if enterMs > 0 then
      enterMs += dt
      local p = enterMs / 190
      if p >= 1 then
        alertAlpha = 1.0
        enterMs = 0
      else
        alertAlpha = 0.25 + 0.75 * easeOutCubic(p)
        keep = true
      end
    end
    if pulseActive and noctalia.state.get("water_alert_visible") ~= false then
      pulseT += dt / 1000
      if pulseT >= MAX_PULSE_SEC then
        pulseActive = false
      else
        keep = true
      end
    else
      pulseActive = false
    end
  end

  render()
  if not keep then layer.setNeedsFrameTick(false) end
end

local function pillBtn(key, label, fill, textColor, borderColor, onClickFn)
  return ui.row({
    key = key,
    height = 21,
    paddingH = 8,
    radius = 11,
    fill = fill,
    border = borderColor or "#00000000",
    borderWidth = borderColor and 1 or 0,
    align = "center",
    justify = "center",
    onClick = onClickFn,
  }, {
    ui.label({ text = label, fontSize = 9, fontWeight = "bold", color = textColor }),
  })
end

function render()
  local mode = tostring(noctalia.state.get("water_alert_mode") or "drink")
  local sip = tonumber(noctalia.state.get("water_sip_calc")) or tonumber(noctalia.state.get("cfg_water_sip")) or 42
  local ml = tonumber(noctalia.state.get("water_ml")) or 0
  local goal = tonumber(noctalia.state.get("water_goal")) or 1500
  local en = isEn()

  local title, sub, iconName, primaryLbl, primaryEv, showSnooze
  local isPomo = (mode == "pomo-break" or mode == "pomo-long" or mode == "pomo-focus")
  local isPosture = (mode == "posture")
  local isGoal = (mode == "goal")
  local isSys = (mode == "sys-notif")
  local isCrit = false
  if mode == "refill" then
    title = en and "Time to Refill" or "Hora de rellenar"
    sub = en and "Bottle likely empty" or "Termo vacío"
    iconName = "droplet-plus"
    primaryLbl = en and "Refilled" or "Rellené"
    primaryEv = "water-alert-refilled"
    showSnooze = true
  elseif mode == "goal" then
    title = en and "Goal Reached!" or "¡Meta lograda!"
    sub = string.format("%s / %s L %s", fmtLiters(ml), fmtLiters(goal), en and "today" or "hoy")
    iconName = "check"
    primaryLbl = "OK"
    primaryEv = "water-alert-dismiss"
    showSnooze = false
  elseif mode == "posture" then
    local tipIdx = math.max(1, math.min(4, tonumber(noctalia.state.get("posture_tip_idx")) or 1))
    local tipsEs = {
      { "Postura recta", "Relaja hombros" },
      { "Espalda apoyada", "Cuello neutro" },
      { "Pies al suelo", "Suelta mandíbula" },
      { "Ponte de pie", "Estira 30 seg" },
    }
    local tipsEn = {
      { "Check posture", "Drop shoulders" },
      { "Back supported", "Neck neutral" },
      { "Feet flat", "Unclench jaw" },
      { "Stand briefly", "Stretch 30 sec" },
    }
    local pair = (en and tipsEn or tipsEs)[tipIdx]
    title = pair[1]
    sub = pair[2]
    iconName = (tipIdx == 4) and "walk" or "activity"
    primaryLbl = en and "Done" or "Listo"
    primaryEv = "posture-ack"
    showSnooze = true
  elseif mode == "pomo-break" then
    title = en and "Focus Done" or "¡Foco listo!"
    sub = en and "Short break time" or "Descanso corto"
    iconName = "coffee"
    primaryLbl = en and "Break" or "Ir"
    primaryEv = "pomo-alert-start"
    showSnooze = true
  elseif mode == "pomo-long" then
    title = en and "Round Done!" or "¡Ronda lista!"
    sub = en and "Long break time" or "Descanso largo"
    iconName = "sparkles"
    primaryLbl = en and "Start" or "Ir"
    primaryEv = "pomo-alert-start"
    showSnooze = true
  elseif mode == "pomo-focus" then
    title = en and "Break Done" or "Fin descanso"
    sub = en and "Back to focus" or "Vuelve al foco"
    iconName = "flame"
    primaryLbl = en and "Focus" or "Foco"
    primaryEv = "pomo-alert-start"
    showSnooze = true
  elseif mode == "sys-notif" then
    local raw = noctalia.state.get("sys_notif_json")
    local sn = (raw and noctalia.json.decode(raw)) or {}
    local app = tostring(sn.app or "")
    local sum = tostring(sn.summary or "")
    local body = tostring(sn.body or "")
    local urg = tonumber(sn.urgency) or 1
    local qLen = tonumber(sn.queue_len) or 0
    isCrit = (urg >= 2)
    local appLc = app:lower()
    if isCrit then
      iconName = "alert-triangle"
    elseif appLc:find("whatsapp") or appLc:find("telegram") or appLc:find("discord") or appLc:find("signal") or appLc:find("slack") or appLc:find("chat") or appLc:find("message") then
      iconName = "message-circle"
    elseif appLc:find("mail") or appLc:find("thunderbird") or appLc:find("gmail") then
      iconName = "mail"
    elseif appLc:find("battery") or appLc:find("power") then
      iconName = "battery"
    elseif appLc:find("spotify") or appLc:find("vlc") or appLc:find("music") then
      iconName = "music"
    else
      iconName = "bell"
    end
    local function utf8Trunc(str, maxChars)
      if utf8 and utf8.len and utf8.offset then
        local n = utf8.len(str)
        if n and n > maxChars then
          local cut = utf8.offset(str, maxChars)
          if cut then return str:sub(1, cut - 1) .. "…" end
        end
        return str
      end
      return (#str > maxChars) and (str:sub(1, maxChars - 1) .. "…") or str
    end
    local tTxt = (sum ~= "") and sum or app
    title = utf8Trunc(tTxt, 22)
    local sTxt = ""
    if app ~= "" and body ~= "" then sTxt = app .. " · " .. body
    elseif body ~= "" then sTxt = body
    else sTxt = app end
    sub = utf8Trunc(sTxt, 28)
    primaryLbl = (qLen > 0) and ("OK +" .. tostring(qLen)) or "OK"
    primaryEv = "sys-notif-dismiss"
    showSnooze = false
  else
    title = en and "Time to Drink" or "Hora de beber"
    sub = string.format("%s · %d ml", en and "Stay hydrated!" or "¡Hidrátate!", sip)
    iconName = "droplet"
    primaryLbl = en and "Drank" or "Bebí"
    primaryEv = "water-alert-drank"
    showSnooze = true
  end

  local wave = pulseActive and (0.5 - 0.5 * math.cos(pulseT * 3.1)) or 0.35
  local accentBase = isCrit and "#fb7185" or (isGoal and "#4ade80" or (isPosture and "#2dd4bf" or (isPomo and "#a78bfa" or "#38bdf8")))
  local accentPeak = isCrit and "#ffe4e6" or (isGoal and "#bbf7d0" or (isPosture and "#ccfbf1" or (isPomo and "#ede9fe" or "#e0f2fe")))
  local accent = blendHex(accentBase, accentPeak, wave * 0.65)
  local ringBg = blendHex(isCrit and "#2c0d16" or (isGoal and "#0c2216" or (isPosture and "#0a2422" or (isPomo and "#18102e" or "#061524"))), isCrit and "#4c1122" or (isGoal and "#154026" or (isPosture and "#114440" or (isPomo and "#2e1b5c" or "#0d3559"))), wave)
  local innerBg = blendHex("#050910", isCrit and "#3b101d" or (isGoal and "#0e2b1a" or (isPosture and "#0c3330" or (isPomo and "#1f1240" or "#08223a"))), wave * 0.85)
  local outerBdr = (isCrit and "#f43f5e" or (isGoal and "#22c55e" or (isPosture and "#14b8a6" or (isPomo and "#8b5cf6" or "#38bdf8")))) .. hexByte(48 + wave * 125)
  local innerBdr = (isCrit and "#fb7185" or (isGoal and "#4ade80" or (isPosture and "#2dd4bf" or (isPomo and "#a78bfa" or "#28b6f6")))) .. hexByte(80 + wave * 145)
  local shellBdr = (isCrit and "#e11d48" or (isGoal and "#22c55e" or (isPosture and "#0d9488" or (isPomo and "#7c5cff" or "#28b6f6")))) .. hexByte(60 + wave * 60)
  local primaryFill = isCrit and "#3b101d" or (isGoal and "#143522" or (isPosture and "#0e3330" or (isPomo and "#28194f" or "#0c2848")))
  local dropletSize = (wave > 0.68) and 12 or 11

  local buttons = {}
  if showSnooze then
    local snzLbl = isPosture and (en and "Later" or "Luego") or (isPomo and (en and "Skip" or "Omitir") or (en and "Snooze" or "Posponer"))
    local snzEv = isPosture and "posture-snooze" or (isPomo and "water-alert-dismiss" or "water-alert-snooze")
    table.insert(buttons, pillBtn(
      "na-snooze",
      snzLbl,
      "#1c1f28",
      "#e2e8f0",
      "#ffffff14",
      function() triggerExit(snzEv) end
    ))
  end
  table.insert(buttons, pillBtn(
    "na-primary",
    primaryLbl,
    primaryFill,
    accentBase,
    innerBdr,
    function() triggerExit(primaryEv) end
  ))

  layer.render(ui.row({
    key = "nux-alert-fixed",
    width = 250,
    height = 38,
    paddingH = 7,
    paddingV = 4,
    gap = 6,
    radius = 14,
    opacity = alertAlpha,
    fill = getShellFill(),
    border = shellBdr,
    borderWidth = 1,
    align = "center",
    justify = "space_between",
  }, {
    ui.row({ gap = 6, align = "center", flexGrow = 1 }, {
      ui.row({ width = 26, height = 26, radius = 13, fill = ringBg, border = outerBdr, borderWidth = 1, align = "center", justify = "center" }, {
        ui.row({ width = 18, height = 18, radius = 9, fill = innerBg, border = innerBdr, borderWidth = 1, align = "center", justify = "center" }, {
          ui.glyph({ name = iconName, size = dropletSize, color = accent }),
        }),
      }),
      ui.column({ gap = 0, flexGrow = 1 }, {
        ui.label({ text = title, fontSize = 10, fontWeight = "bold", color = "#f8fafc" }),
        ui.label({ text = sub, fontSize = 8, color = "#94a3b8" }),
      }),
    }),
    ui.row({ gap = 4, align = "center" }, buttons),
  }))
end

noctalia.state.watch("water_alert_visible", function(v)
  if v == true then startEnterAnim(); render()
  else pulseActive = false; layer.setNeedsFrameTick(false) end
end)
noctalia.state.watch("water_alert_mode", function() startEnterAnim(); render() end)
noctalia.state.watch("sys_notif_json", function() render() end)
noctalia.state.watch("posture_tip_idx", function() render() end)
noctalia.state.watch("water_sip_calc", function() render() end)
noctalia.state.watch("water_ml", function() render() end)
noctalia.state.watch("cfg_lang", function() render() end)
noctalia.state.watch("cfg_notch_glass", function() render() end)

startEnterAnim()
render()
