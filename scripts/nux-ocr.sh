#!/usr/bin/env bash
# nux-ocr.sh — Smart OCR desacoplado de Noctalia runAsync (evita SIGTERM / exit 143).
# Se ejecuta en segundo plano con setsid -f para que slurp y tesseract no tengan límite de 5-10s.
set -uo pipefail

notify_ok() {
  local body="$1"
  command -v notify-send >/dev/null 2>&1 && notify-send -a "Nux" "Nux · Smart OCR" "$body" || true
  command -v noctalia >/dev/null 2>&1 && noctalia msg plugin programadorisgod/nux:nux-service all notch-notify "OCR copiado" >/dev/null 2>&1 || true
}

notify_err() {
  local body="$1"
  command -v notify-send >/dev/null 2>&1 && notify-send -u critical -a "Nux" "Nux · Smart OCR" "$body" || true
}

# Verificar que existan las herramientas
if ! command -v grim >/dev/null 2>&1 || ! command -v slurp >/dev/null 2>&1 || ! command -v tesseract >/dev/null 2>&1 || ! command -v wl-copy >/dev/null 2>&1; then
  notify_err "Faltan dependencias de OCR. Ejecuta: nux-deps.sh install ocr"
  exit 44
fi

# Selección de región (NUX_OCR_REGION permite test automatizado sin interacción)
if [ -n "${NUX_OCR_REGION:-}" ]; then
  region="$NUX_OCR_REGION"
else
  region="$(slurp 2>/dev/null)" || exit 0
  [ -z "$region" ] && exit 0
fi

tmp_png="$(mktemp --suffix=.png /tmp/nux-ocr-XXXXXX)"
trap 'rm -f "$tmp_png"' EXIT

if ! grim -g "$region" "$tmp_png" 2>/dev/null; then
  notify_err "No se pudo capturar la región seleccionada."
  exit 2
fi

langs="$(tesseract --list-langs 2>/dev/null || true)"
lang_arg="eng"
if printf '%s\n' "$langs" | grep -qx 'spa' && printf '%s\n' "$langs" | grep -qx 'eng'; then
  lang_arg="spa+eng"
elif printf '%s\n' "$langs" | grep -qx 'spa'; then
  lang_arg="spa"
fi

# OMP_THREAD_LIMIT=1 evita el bloqueo OpenMP de Tesseract 5.x en CPUs Haswell
out="$(OMP_THREAD_LIMIT=1 timeout 25 tesseract "$tmp_png" stdout -l "$lang_arg" --psm 6 2>/dev/null)"
trc=$?
if [ "$trc" -eq 124 ]; then
  notify_err "Tesseract tardó demasiado (25s). Selecciona un área más pequeña."
  exit 124
elif [ "$trc" -ne 0 ]; then
  notify_err "Error al procesar OCR (tesseract exit $trc)."
  exit "$trc"
fi

clean="$(printf '%s' "$out" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
if [ -z "$clean" ]; then
  notify_ok "No se detectó texto en la selección."
  exit 0
fi

printf '%s' "$clean" | wl-copy
preview="$(printf '%s' "$clean" | tr '\r\n' '  ' | awk '{print substr($0, 1, 60)}')"
if [ "$(printf '%s' "$clean" | wc -m)" -gt 60 ]; then preview="${preview}…"; fi
notify_ok "Copiado: $preview"
