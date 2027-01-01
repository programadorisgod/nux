--!nonstrict
-- Proveedor de launcher /nux: comandos rápidos locales (agua, pomodoro, math/divisas) o router AI (Needle 3 → Gemini)

local function sendService(ev, payload)
  noctalia.runAsync({ "noctalia", "msg", "plugin", "programadorisgod/nux:nux-service", "all", ev, tostring(payload or "") })
end

local function evalSimpleMath(expr)
  local s = (expr or ""):gsub("%s+", ""):gsub("=$", "")
  if s == "" or #s > 96 or not s:match("^[%d%+%-%*/%(%)%.%^]+$") then
    return nil
  end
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
  local val = parseExpr()
  if not val or pos <= #s or val ~= val or math.abs(val) == math.huge then
    return nil
  end
  return tostring(val)
end

local function evalCurrency(expr)
  local amountStr, fromCur, toCur = expr:match("^([%d%.]+)%s*([a-zA-Z]+)%s+to%s+([a-zA-Z]+)%s*=?$")
  if not amountStr then
    return nil
  end
  local raw = noctalia.state.get("fx_json")
  local fx = raw and noctalia.json.decode(raw)
  if not fx or not fx.rates then
    return nil
  end
  local fromRate = fx.rates[fromCur:upper()]
  local toRate = fx.rates[toCur:upper()]
  local amt = tonumber(amountStr)
  if not amt or not fromRate or not toRate then
    return nil
  end
  local result = (amt / fromRate) * toRate
  return string.format("%.2f %s = %.2f %s", amt, fromCur:upper(), result, toCur:upper())
end

function onQuery(query)
  local q = noctalia.string.trim(query or "")
  local rows = {}

  if q == "" then
    rows = {
      { id = "water:250", title = "+250 ml agua", subtitle = "Registrar vaso de agua en Nux", glyph = "droplet" },
      { id = "pomo:25", title = "Iniciar Pomodoro (25 min)", subtitle = "Arranca sesión de foco en el notch", glyph = "clock" },
      { id = "notes:", title = "Notas rápidas", subtitle = "Abrir pestaña de notas locales en Nux", glyph = "notes" },
      { id = "ocr:", title = "Smart OCR", subtitle = "Capturar texto de pantalla offline (grim+slurp+tesseract)", glyph = "scan" },
      { id = "open:", title = "Abrir Nux", subtitle = "Desplegar panel completo", glyph = "layout-navbar" },
    }
    launcher.setResults(query, rows)
    return
  end

  local fxRes = evalCurrency(q)
  if fxRes then
    table.insert(rows, { id = "copy:" .. fxRes, title = fxRes, subtitle = "Enter para copiar resultado", glyph = "currency-dollar" })
  end

  local mathRes = evalSimpleMath(q)
  if mathRes then
    table.insert(rows, { id = "copy:" .. mathRes, title = "= " .. mathRes, subtitle = "Cálculo instantáneo — Enter para copiar", glyph = "calculator" })
  end

  local ml = q:lower():match("(%d+)%s*ml")
  if ml then
    table.insert(rows, { id = "water:" .. ml, title = "Registrar +" .. ml .. " ml de agua", subtitle = "Water tracker local", glyph = "droplet" })
  end

  local noteTxt = q:match("^nota%s+(.+)$") or q:match("^note%s+(.+)$")
  if noteTxt then
    table.insert(rows, { id = "note:" .. noteTxt, title = "Guardar nota: " .. noteTxt, subtitle = "Enter para guardar en ~/.local/state/nux/notes.json", glyph = "notes" })
  end

  table.insert(rows, { id = "ai:" .. q, title = "Ask Nux: " .. q, subtitle = "Router híbrido: Cactus Needle 3 → Gemini BYOK", glyph = "sparkles" })
  launcher.setResults(query, rows)
end

function onActivate(id)
  local kind, val = id:match("^(%w+):(.*)$")
  if kind == "water" then
    sendService("water-add", val)
  elseif kind == "pomo" then
    sendService("pomo-start", val)
  elseif kind == "notes" then
    sendService("notch-tab", "notes")
  elseif kind == "note" then
    sendService("note-add", val)
    noctalia.notify("Nux", "Nota guardada: " .. val)
  elseif kind == "ocr" then
    sendService("ocr", "")
  elseif kind == "open" then
    noctalia.togglePanel("programadorisgod/nux:island")
  elseif kind == "copy" then
    noctalia.copyToClipboard(val, "text/plain")
    noctalia.notify("Nux", "Copiado: " .. val)
  elseif kind == "ai" then
    local router = (noctalia.getenv("HOME") or "") .. "/.local/bin/nux-ai-router"
    noctalia.runAsync({ router, "route", val }, function(res)
      if res.exitCode == 0 then
        noctalia.notify("Ask Nux", noctalia.string.trim(res.stdout))
      else
        noctalia.notifyError("Ask Nux", "Router IA aún no configurado (~/.local/bin/nux-ai-router).")
      end
    end)
  end
end
