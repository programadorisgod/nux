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

local function pillBtn(key, label, fill, textColor, borderColor, onClickFn)
  return ui.row({
    key = key,
    height = 28,
    paddingH = 12,
    radius = 14,
    fill = fill,
    border = borderColor or "#00000000",
    borderWidth = borderColor and 1 or 0,
    align = "center",
    justify = "center",
    onClick = onClickFn,
  }, {
    ui.label({ text = label, fontSize = 11, fontWeight = "bold", color = textColor }),
  })
end

function render()
  local mode = tostring(noctalia.state.get("water_alert_mode") or "drink")
  local sip = tonumber(noctalia.state.get("water_sip_calc")) or tonumber(noctalia.state.get("cfg_water_sip")) or 42
  local ml = tonumber(noctalia.state.get("water_ml")) or 0
  local goal = tonumber(noctalia.state.get("water_goal")) or 1500
  local en = isEn()

  local title, sub, iconName, primaryLbl, primaryEv, showSnooze
  if mode == "refill" then
    title = en and "Time to Refill" or "Hora de rellenar"
    sub = en and "Your bottle is probably empty" or "Tu termo probablemente está vacío"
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
  else
    title = en and "Time to Drink" or "Hora de beber"
    sub = string.format("%s · %d ml", en and "Stay hydrated!" or "¡Hidrátate!", sip)
    iconName = "droplet"
    primaryLbl = en and "Drank" or "Bebí"
    primaryEv = "water-alert-drank"
    showSnooze = true
  end

  local accent = mode == "goal" and "#4ade80" or "#38bdf8"
  local ringBg = mode == "goal" and "#0c2216" or "#061524"
  local ringBdr = mode == "goal" and "#22c55e66" or "#28b6f655"
  local primaryFill = mode == "goal" and "#143522" or "#0c2848"

  local buttons = {}
  if showSnooze then
    table.insert(buttons, pillBtn(
      "na-snooze",
      en and "Snooze" or "Posponer",
      "#1c1f28",
      "#e2e8f0",
      "#ffffff14",
      function() sendService("water-alert-snooze", "") end
    ))
  end
  table.insert(buttons, pillBtn(
    "na-primary",
    primaryLbl,
    primaryFill,
    accent,
    ringBdr,
    function() sendService(primaryEv, "") end
  ))

  layer.render(ui.row({
    key = "nux-alert-fixed",
    width = 396,
    height = 56,
    paddingH = 12,
    paddingV = 8,
    gap = 10,
    radius = 18,
    fill = getShellFill(),
    border = "#28b6f644",
    borderWidth = 1,
    align = "center",
    justify = "space_between",
  }, {
    ui.row({ gap = 10, align = "center", flexGrow = 1 }, {
      ui.row({ width = 38, height = 38, radius = 19, fill = ringBg, border = "#28b6f62e", borderWidth = 1, align = "center", justify = "center" }, {
        ui.row({ width = 28, height = 28, radius = 14, fill = "#050910", border = ringBdr, borderWidth = 1, align = "center", justify = "center" }, {
          ui.glyph({ name = iconName, size = 14, color = accent }),
        }),
      }),
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = title, fontSize = 12, fontWeight = "bold", color = "#f8fafc" }),
        ui.label({ text = sub, fontSize = 10, color = "#94a3b8" }),
      }),
    }),
    ui.row({ gap = 6, align = "center" }, buttons),
  }))
end

noctalia.state.watch("water_alert_mode", function() render() end)
noctalia.state.watch("water_sip_calc", function() render() end)
noctalia.state.watch("water_ml", function() render() end)
noctalia.state.watch("cfg_lang", function() render() end)
noctalia.state.watch("cfg_notch_glass", function() render() end)

render()
