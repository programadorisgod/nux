#!/usr/bin/env bash
# nux-deps.sh — Detección e instalación multi-distro de dependencias de Nux.
# Uso:
#   nux-deps.sh check [ocr|core|sys|all]
#   nux-deps.sh install [ocr|core|sys|all] [--mode auto|pkexec|term] [--dry-run]
# Variables de prueba (opcionales):
#   NUX_OS_RELEASE=/ruta/a/os-release  NUX_PM_OVERRIDE=pacman|apt-get|dnf|zypper|xbps-install|apk|none

set -uo pipefail

OS_RELEASE_FILE="${NUX_OS_RELEASE:-/etc/os-release}"
PM_OVERRIDE="${NUX_PM_OVERRIDE:-}"

json_escape() {
  local s="${1-}"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

json_array() {
  local first=1 out="["
  for item in "$@"; do
    if [ "$first" -eq 0 ]; then out+=","; fi
    first=0
    out+="\"$(json_escape "$item")\""
  done
  out+="]"
  printf '%s' "$out"
}

detect_distro() {
  local id="unknown" id_like="" pretty="Linux"
  if [ -r "$OS_RELEASE_FILE" ]; then
    # Parse safely without sourcing untrusted files
    id="$(awk -F= '/^ID=/{gsub(/"/,"",$2); print tolower($2); exit}' "$OS_RELEASE_FILE")"
    id_like="$(awk -F= '/^ID_LIKE=/{gsub(/"/,"",$2); print tolower($2); exit}' "$OS_RELEASE_FILE")"
    pretty="$(awk -F= '/^PRETTY_NAME=/{gsub(/"/,"",$2); print $2; exit}' "$OS_RELEASE_FILE")"
    [ -z "$pretty" ] && pretty="$(awk -F= '/^NAME=/{gsub(/"/,"",$2); print $2; exit}' "$OS_RELEASE_FILE")"
  fi
  DISTRO_ID="${id:-unknown}"
  DISTRO_LIKE="${id_like:-}"
  DISTRO_NAME="${pretty:-Linux}"

  if [ -n "$PM_OVERRIDE" ]; then
    PM="$PM_OVERRIDE"
    return
  fi

  case " $DISTRO_ID $DISTRO_LIKE " in
    *" arch "*|*" cachyos "*|*" manjaro "*|*" endeavouros "*|*" garuda "*|*" arcolinux "*)
      command -v pacman >/dev/null 2>&1 && PM="pacman" ;;
    *" debian "*|*" ubuntu "*|*" linuxmint "*|*" pop "*|*" kali "*|*" elementary "*|*" zorin "*)
      command -v apt-get >/dev/null 2>&1 && PM="apt-get" ;;
    *" fedora "*|*" rhel "*|*" centos "*|*" rocky "*|*" alma "*|*" nobara "*)
      command -v dnf >/dev/null 2>&1 && PM="dnf" ;;
    *" opensuse "*|*" suse "*|*" opensuse-tumbleweed "*|*" opensuse-leap "*)
      command -v zypper >/dev/null 2>&1 && PM="zypper" ;;
    *" void "*)
      command -v xbps-install >/dev/null 2>&1 && PM="xbps-install" ;;
    *" alpine "*)
      command -v apk >/dev/null 2>&1 && PM="apk" ;;
    *) PM="" ;;
  esac

  if [ -z "${PM:-}" ]; then
    for cand in pacman apt-get dnf zypper xbps-install apk; do
      if command -v "$cand" >/dev/null 2>&1; then
        PM="$cand"
        break
      fi
    done
  fi
  PM="${PM:-none}"
}

pkg_for() {
  local pm="$1" dep="$2"
  case "$pm" in
    pacman)
      case "$dep" in
        grim) echo "grim" ;;
        slurp) echo "slurp" ;;
        wl-copy|wl-paste) echo "wl-clipboard" ;;
        tesseract) echo "tesseract" ;;
        tess-spa) echo "tesseract-data-spa" ;;
        tess-eng) echo "tesseract-data-eng" ;;
        secret-tool) echo "libsecret" ;;
        curl) echo "curl" ;;
        btop) echo "btop" ;;
      esac ;;
    apt-get)
      case "$dep" in
        grim) echo "grim" ;;
        slurp) echo "slurp" ;;
        wl-copy|wl-paste) echo "wl-clipboard" ;;
        tesseract) echo "tesseract-ocr" ;;
        tess-spa) echo "tesseract-ocr-spa" ;;
        tess-eng) echo "tesseract-ocr-eng" ;;
        secret-tool) echo "libsecret-tools" ;;
        curl) echo "curl" ;;
        btop) echo "btop" ;;
      esac ;;
    dnf)
      case "$dep" in
        grim) echo "grim" ;;
        slurp) echo "slurp" ;;
        wl-copy|wl-paste) echo "wl-clipboard" ;;
        tesseract) echo "tesseract" ;;
        tess-spa) echo "tesseract-langpack-spa" ;;
        tess-eng) echo "tesseract-langpack-eng" ;;
        secret-tool) echo "libsecret" ;;
        curl) echo "curl" ;;
        btop) echo "btop" ;;
      esac ;;
    zypper)
      case "$dep" in
        grim) echo "grim" ;;
        slurp) echo "slurp" ;;
        wl-copy|wl-paste) echo "wl-clipboard" ;;
        tesseract) echo "tesseract-ocr" ;;
        tess-spa) echo "tesseract-ocr-traineddata-spanish" ;;
        tess-eng) echo "tesseract-ocr-traineddata-english" ;;
        secret-tool) echo "libsecret-tools" ;;
        curl) echo "curl" ;;
        btop) echo "btop" ;;
      esac ;;
    xbps-install)
      case "$dep" in
        grim) echo "grim" ;;
        slurp) echo "slurp" ;;
        wl-copy|wl-paste) echo "wl-clipboard" ;;
        tesseract) echo "tesseract-ocr" ;;
        tess-spa) echo "tesseract-ocr-spa" ;;
        tess-eng) echo "tesseract-ocr-eng" ;;
        secret-tool) echo "libsecret" ;;
        curl) echo "curl" ;;
        btop) echo "btop" ;;
      esac ;;
    apk)
      case "$dep" in
        grim) echo "grim" ;;
        slurp) echo "slurp" ;;
        wl-copy|wl-paste) echo "wl-clipboard" ;;
        tesseract) echo "tesseract-ocr" ;;
        tess-spa) echo "tesseract-ocr-data-spa" ;;
        tess-eng) echo "tesseract-ocr-data-eng" ;;
        secret-tool) echo "libsecret" ;;
        curl) echo "curl" ;;
        btop) echo "btop" ;;
      esac ;;
    *) echo "" ;;
  esac
}

install_argv_for() {
  local pm="$1"; shift
  case "$pm" in
    pacman)       printf '%s\n' pacman -S --needed --noconfirm "$@" ;;
    apt-get)      printf '%s\n' env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" ;;
    dnf)          printf '%s\n' dnf install -y "$@" ;;
    zypper)       printf '%s\n' zypper --non-interactive install -y "$@" ;;
    xbps-install) printf '%s\n' xbps-install -Sy "$@" ;;
    apk)          printf '%s\n' apk add --no-cache "$@" ;;
    *)            return 1 ;;
  esac
}

display_cmd_for() {
  local pm="$1"; shift
  case "$pm" in
    pacman)       printf 'sudo pacman -S --needed %s' "$*" ;;
    apt-get)      printf 'sudo apt-get install %s' "$*" ;;
    dnf)          printf 'sudo dnf install %s' "$*" ;;
    zypper)       printf 'sudo zypper install %s' "$*" ;;
    xbps-install) printf 'sudo xbps-install -S %s' "$*" ;;
    apk)          printf 'sudo apk add %s' "$*" ;;
    *)            printf '' ;;
  esac
}

collect_missing() {
  local feature="$1"
  MISSING=()
  local check_ocr=0 check_core=0 check_sys=0
  case "$feature" in
    ocr) check_ocr=1 ;;
    core) check_core=1 ;;
    sys) check_sys=1 ;;
    all|*) check_ocr=1; check_core=1; check_sys=1 ;;
  esac

  if [ "$check_ocr" -eq 1 ]; then
    command -v grim >/dev/null 2>&1 || MISSING+=("grim")
    command -v slurp >/dev/null 2>&1 || MISSING+=("slurp")
    command -v wl-copy >/dev/null 2>&1 || MISSING+=("wl-copy")
    if ! command -v tesseract >/dev/null 2>&1; then
      MISSING+=("tesseract" "tess-spa" "tess-eng")
    else
      local langs
      langs="$(tesseract --list-langs 2>/dev/null || true)"
      printf '%s\n' "$langs" | grep -qx 'spa' || MISSING+=("tess-spa")
      printf '%s\n' "$langs" | grep -qx 'eng' || MISSING+=("tess-eng")
    fi
  fi

  if [ "$check_core" -eq 1 ]; then
    command -v wl-paste >/dev/null 2>&1 || MISSING+=("wl-paste")
    command -v secret-tool >/dev/null 2>&1 || MISSING+=("secret-tool")
    command -v curl >/dev/null 2>&1 || MISSING+=("curl")
  fi

  if [ "$check_sys" -eq 1 ]; then
    command -v btop >/dev/null 2>&1 || MISSING+=("btop")
  fi

  PACKAGES=()
  local seen=" "
  local d p
  for d in "${MISSING[@]}"; do
    p="$(pkg_for "$PM" "$d")"
    if [ -n "$p" ] && [[ "$seen" != *" $p "* ]]; then
      seen+="$p "
      PACKAGES+=("$p")
    fi
  done
}

find_terminal() {
  for t in "${TERMINAL:-}" kitty alacritty foot wezterm gnome-terminal konsole xterm; do
    if [ -n "$t" ] && command -v "$t" >/dev/null 2>&1; then
      printf '%s' "$t"
      return 0
    fi
  done
  return 1
}

run_in_terminal() {
  local term="$1" cmd="$2"
  local wrap="$cmd; ec=\$?; echo; if [ \$ec -eq 0 ]; then echo 'Listo.'; else echo \"Error (exit \$ec)\"; fi; read -r -p 'Pulsa Enter para cerrar...' _"
  case "$term" in
    kitty)          kitty --class floating-term -e bash -c "$wrap" ;;
    alacritty)      alacritty --class floating-term -e bash -c "$wrap" ;;
    foot)           foot -a floating-term bash -c "$wrap" ;;
    wezterm)        wezterm start -- bash -c "$wrap" ;;
    gnome-terminal) gnome-terminal -- bash -c "$wrap" ;;
    konsole)        konsole -e bash -c "$wrap" ;;
    xterm)          xterm -e bash -c "$wrap" ;;
    *)              return 1 ;;
  esac
}

CMD="${1:-check}"
FEATURE="${2:-all}"
MODE="auto"
DRY_RUN=0

shift || true
[ $# -gt 0 ] && shift || true
while [ $# -gt 0 ]; do
  case "$1" in
    --mode) MODE="${2:-auto}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    *) shift ;;
  esac
done

detect_distro
collect_missing "$FEATURE"

OK_STR="false"
[ "${#MISSING[@]}" -eq 0 ] && OK_STR="true"

DISP_CMD=""
if [ "${#PACKAGES[@]}" -gt 0 ] && [ "$PM" != "none" ]; then
  DISP_CMD="$(display_cmd_for "$PM" "${PACKAGES[@]}")"
fi

if [ "$CMD" = "check" ]; then
  printf '{"ok":%s,"feature":"%s","distro":"%s","distro_id":"%s","pm":"%s","missing":%s,"packages":%s,"cmd":"%s"}\n' \
    "$OK_STR" \
    "$(json_escape "$FEATURE")" \
    "$(json_escape "$DISTRO_NAME")" \
    "$(json_escape "$DISTRO_ID")" \
    "$(json_escape "$PM")" \
    "$(json_array "${MISSING[@]}")" \
    "$(json_array "${PACKAGES[@]}")" \
    "$(json_escape "$DISP_CMD")"
  exit 0
fi

if [ "$CMD" = "install" ]; then
  if [ "$OK_STR" = "true" ]; then
    printf '{"ok":true,"feature":"%s","pm":"%s","installed":[],"exit_code":0}\n' \
      "$(json_escape "$FEATURE")" "$(json_escape "$PM")"
    exit 0
  fi

  if [ "$PM" = "none" ] || [ "${#PACKAGES[@]}" -eq 0 ]; then
    printf '{"ok":false,"feature":"%s","pm":"%s","error":"Gestor de paquetes no soportado; instala manualmente","missing":%s,"exit_code":2}\n' \
      "$(json_escape "$FEATURE")" "$(json_escape "$PM")" "$(json_array "${MISSING[@]}")"
    exit 2
  fi

  mapfile -t INST_ARGV < <(install_argv_for "$PM" "${PACKAGES[@]}")
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '{"ok":true,"dry_run":true,"feature":"%s","pm":"%s","mode":"%s","cmd":"%s","packages":%s}\n' \
      "$(json_escape "$FEATURE")" "$(json_escape "$PM")" "$(json_escape "$MODE")" \
      "$(json_escape "$DISP_CMD")" "$(json_array "${PACKAGES[@]}")"
    exit 0
  fi

  EC=1
  if [ "$MODE" = "pkexec" ] || [ "$MODE" = "auto" ]; then
    if command -v pkexec >/dev/null 2>&1; then
      if [ "$PM" = "apt-get" ]; then
        pkexec env DEBIAN_FRONTEND=noninteractive apt-get install -y "${PACKAGES[@]}" >/dev/null 2>&1
      else
        pkexec "${INST_ARGV[@]}" >/dev/null 2>&1
      fi
      EC=$?
      # 126 = usuario canceló diálogo Polkit -> no reintentar en terminal
      if [ "$EC" -eq 0 ]; then
        printf '{"ok":true,"feature":"%s","pm":"%s","method":"pkexec","exit_code":0}\n' \
          "$(json_escape "$FEATURE")" "$(json_escape "$PM")"
        exit 0
      elif [ "$EC" -eq 126 ]; then
        printf '{"ok":false,"cancelled":true,"feature":"%s","pm":"%s","method":"pkexec","exit_code":126}\n' \
          "$(json_escape "$FEATURE")" "$(json_escape "$PM")"
        exit 126
      elif [ "$MODE" = "pkexec" ]; then
        printf '{"ok":false,"feature":"%s","pm":"%s","method":"pkexec","exit_code":%d}\n' \
          "$(json_escape "$FEATURE")" "$(json_escape "$PM")" "$EC"
        exit "$EC"
      fi
    fi
  fi

  if [ "$MODE" = "term" ] || [ "$MODE" = "auto" ]; then
    if TERM_BIN="$(find_terminal)"; then
      run_in_terminal "$TERM_BIN" "$DISP_CMD"
      EC=$?
      printf '{"ok":%s,"feature":"%s","pm":"%s","method":"term","term":"%s","exit_code":%d}\n' \
        "$([ "$EC" -eq 0 ] && echo true || echo false)" \
        "$(json_escape "$FEATURE")" "$(json_escape "$PM")" "$(json_escape "$TERM_BIN")" "$EC"
      exit "$EC"
    fi
  fi

  printf '{"ok":false,"feature":"%s","pm":"%s","cmd":"%s","error":"No se encontró pkexec ni terminal disponible","exit_code":127}\n' \
    "$(json_escape "$FEATURE")" "$(json_escape "$PM")" "$(json_escape "$DISP_CMD")"
  exit 127
fi

echo "Uso: nux-deps.sh <check|install> [ocr|core|sys|all] [--mode auto|pkexec|term] [--dry-run]" >&2
exit 1
