#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PHASE="all"
DRY_RUN=0
INSTALL_DEPS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --phase) PHASE="${2:-all}"; shift 2 ;;
    --install-deps) INSTALL_DEPS=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help)
      echo "Uso: ./install.sh [--phase clip|plugin|ai|all] [--install-deps] [--dry-run]"
      exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; exit 1 ;;
  esac
done

run() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] $*"
  else
    "$@"
  fi
}

check_deps() {
  run mkdir -p "$HOME/.local/bin"
  run install -m 0755 "$ROOT/scripts/nux-deps.sh" "$HOME/.local/bin/nux-deps.sh"
  run install -m 0755 "$ROOT/scripts/nux-ocr.sh" "$HOME/.local/bin/nux-ocr.sh"
  local chk
  chk="$("$ROOT/scripts/nux-deps.sh" check all 2>/dev/null || true)"
  if printf '%s' "$chk" | grep -q '"ok":true'; then
    echo "[ok] Todas las dependencias del sistema están instaladas."
  else
    echo "[aviso] Dependencias faltantes: $chk"
    if [[ "$INSTALL_DEPS" -eq 1 ]]; then
      if [[ "$DRY_RUN" -eq 1 ]]; then
        "$ROOT/scripts/nux-deps.sh" install all --dry-run
      else
        "$ROOT/scripts/nux-deps.sh" install all --mode auto
      fi
    else
      echo "        Ejecuta ./install.sh --install-deps o '$HOME/.local/bin/nux-deps.sh install all' para instalarlas."
    fi
  fi
}

install_clip() {
  echo "==> [Nux] Compilando e instalando nux-clip"
  run cargo build --release --manifest-path "$ROOT/crates/nux-clip/Cargo.toml"
  run mkdir -p "$HOME/.local/bin" "$HOME/.config/systemd/user"
  run install -m 0755 "$ROOT/crates/nux-clip/target/release/nux-clip" "$HOME/.local/bin/nux-clip"
  run install -m 0644 "$ROOT/crates/nux-clip/systemd/nux-clipd.service" "$HOME/.config/systemd/user/nux-clipd.service"

  echo "==> [Nux] Compilando e instalando nux-notifd"
  run cargo build --release --manifest-path "$ROOT/crates/nux-notifd/Cargo.toml"
  run install -m 0755 "$ROOT/crates/nux-notifd/target/release/nux-notifd" "$HOME/.local/bin/nux-notifd"
  run install -m 0644 "$ROOT/crates/nux-notifd/systemd/nux-notifd.service" "$HOME/.config/systemd/user/nux-notifd.service"

  run systemctl --user daemon-reload
  run systemctl --user enable --now nux-clipd.service nux-notifd.service
}

install_plugin() {
  echo "==> [Nux] Registrando plugin Noctalia programadorisgod/nux"
  run noctalia plugins lint "$ROOT/plugin/nux"
  run noctalia msg plugins source add nux path "$ROOT/plugin" || true
  run noctalia msg plugins enable programadorisgod/nux
}

install_ai() {
  echo "==> [Nux] Compilando e instalando nux-ai-router"
  run cargo build --release --manifest-path "$ROOT/crates/nux-ai-router/Cargo.toml"
  run mkdir -p "$HOME/.local/bin" "$HOME/.local/share/nux-ai/models"
  run install -m 0755 "$ROOT/crates/nux-ai-router/target/release/nux-ai-router" "$HOME/.local/bin/nux-ai-router"
  if [[ ! -f "$HOME/.local/share/nux-ai/models/needle3.cact" ]]; then
    echo "[nota] Coloca needle3.cact en ~/.local/share/nux-ai/models/needle3.cact y cactus-engine en ~/.local/bin/cactus-engine para inferencia local."
  fi
}

check_deps
if [[ "$DRY_RUN" -eq 0 && -x "$ROOT/scripts/backup.sh" ]]; then
  "$ROOT/scripts/backup.sh" --phase "nux" || true
fi

case "$PHASE" in
  clip) install_clip ;;
  plugin) install_plugin ;;
  ai) install_ai ;;
  all) install_clip; install_plugin; install_ai ;;
  *) echo "Fase inválida: $PHASE (usa clip|plugin|ai|all)" >&2; exit 1 ;;
esac

echo "Listo. Verifica con: systemctl --user status nux-clipd.service && noctalia plugins lint $ROOT/plugin/nux"
