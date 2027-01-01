# Nux (`Nusa + Linux`)

Suite ultraligera inspirada en [Nusa](https://nusalabs.app/) construida nativamente para **Linux / Wayland (Hyprland + Noctalia Shell v5.8.0)**:

- **Notch vivo (`programadorisgod/nux`)**: plugin nativo Luau (`plugin_api = 43`) con doble `[[layer]]` inmutable (`notch_pill` + `notch_expanded` de `644×238`), motion a 60 FPS (`0% CPU` en reposo) y 9 pestañas con datos reales.
- **Portapapeles en Rust (`nux-clip`)**: daemon SQLite WAL con deduplicación SHA-256, pinning, blobs de imagen y búsqueda difusa (`nucleo-matcher`) con **`~3.5–5.3 MB RSS`**.
- **Router IA local-primero (`nux-ai-router`)**: **Cactus Compute `Needle 3`** (~34 MB, `~205 tok/s` en Haswell AVX2) con escalado opcional a **Gemini BYOK** cifrado en Secret Service.

> Los dotfiles de CachyOS + Hyprland + Noctalia se mantienen separados en [`programadorisgod/configuracion`](https://github.com/programadorisgod/configuracion/tree/main/linux/cachyos-noctalia).

---

## Capturas en `DP-1` (`1600×900`)

### Barra superior con pill inmutable de Nux

![Barra superior con pill Nux](docs/screenshots/bar_dp1.png)

### Las 9 pestañas (`644×238` inmutable)

| Media & Letras (MPRIS + LRCLIB) | Calendario mensual + Google Calendar `.ics` |
| :---: | :---: |
| ![Media y letras](docs/screenshots/notch_media.png) | ![Calendario mensual](docs/screenshots/notch_calendar.png) |
| **Reloj / Pomodoro** (historial real 7 d) | **Agua & Termo** (ETA, countdown y alertas) |
| ![Pomodoro](docs/screenshots/notch_focus.png) | ![Agua y termo](docs/screenshots/notch_water.png) |
| **Todo** (`Pend. / Hechas`, `due_date`) | **Widgets** (`SYSTEM`: CPU/RAM/Disco/Red + `WATER`) |
| ![Todo](docs/screenshots/notch_todo.png) | ![Widgets](docs/screenshots/notch_widgets.png) |
| **Shelf & Clip** (Rust `nux-clip` fuzzy) | **Ask, Translate & Smart OCR** (`Needle 3 → Gemini`) |
| ![Shelf y Clip](docs/screenshots/notch_shelf.png) | ![Ask y Translate](docs/screenshots/notch_ask.png) |

| Ajustes (`Agua · GCal · API Key · Notch`, cifrado en Secret Service) |
| :---: |
| ![Ajustes](docs/screenshots/notch_settings.png) |

---

## Arquitectura

```mermaid
flowchart LR
  Pill["notch_pill ([[layer]] inmutable)"]
  Exp["notch_expanded (644×238, 9 tabs)"]
  Svc["nux-service (service.luau)"]
  Clip["nux-clipd (Rust + SQLite WAL)"]
  AI["nux-ai-router (Rust)"]
  Cact["Cactus Needle 3 (~34 MB local)"]
  Key["Secret Service (secret-tool)"]
  Gem["Gemini API (BYOK)"]
  GCal["Google Calendar .ics (privado)"]

  Pill -- "hover / clic" --> Svc
  Svc --> Exp
  Svc --> Clip
  Svc --> AI
  AI --> Cact
  Cact -- "baja confianza" --> Gem
  Key --> AI
  Key --> Svc
  Svc -- "curl -K - (stdin)" --> GCal
```

### Estructura

```text
nux/
├── crates/
│   ├── nux-clip/           # Daemon + CLI portapapeles Wayland (Rust)
│   └── nux-ai-router/      # Router híbrido Needle 3 → Gemini BYOK (Rust)
├── plugin/nux/             # Plugin nativo Noctalia (Luau, API 43)
├── extras/hypr-nux.lua     # Atajos y layer_rule opcionales para Hyprland Lua
├── scripts/                # backup.sh y restore.sh con SHA-256
├── docs/screenshots/       # Capturas limpias recortadas de DP-1
└── install.sh              # Instalador idempotente por fases
```

---

## Seguridad

- `GEMINI_API_KEY` y la URL privada `.ics` de Google Calendar se guardan cifradas en **FreeDesktop Secret Service (`secret-tool` / `ksecretd`)**.
- Las descargas `.ics` usan `curl -K -` por stdin (ningún token aparece en `argv` ni en disco plano).
- `nux-clip` ignora entradas con `x-kde-passwordManagerHint`.
- `.gitignore` excluye `*.cact`, `history.db*`, `blobs/`, `secrets.env`, `gcal-cache.json`, `target/` y `vendor/`.

---

## Instalación rápida

```bash
chmod +x install.sh scripts/*.sh
./install.sh --phase all --dry-run       # previsualizar
./install.sh --phase all --install-deps  # detecta tu distro, instala deps faltantes y despliega Nux
```

### Detección multi-distro (`scripts/nux-deps.sh`)

Detecta `/etc/os-release` y el gestor disponible (**`pacman`**, **`apt-get`**, **`dnf`**, **`zypper`**, **`xbps-install`**, **`apk`**). Si falta alguna dependencia en tiempo de ejecución (ej. `tesseract`, `grim`, `slurp`, `wl-clipboard`, `secret-tool`, `curl`, `btop`), Nux muestra una notificación accionable (**`Instalar ahora`** vía Polkit/`pkexec` o terminal fallback · **`Copiar comando`**).

```bash
~/.local/bin/nux-deps.sh check all
~/.local/bin/nux-deps.sh install ocr --dry-run
```

Snippet opcional para Hyprland Lua: copia [`extras/hypr-nux.lua`](extras/hypr-nux.lua) (`SUPER + N`, `SUPER + ALT + T` y `layer_rule` `slide top`).

Launchers integrados en Noctalia: `/clip` (historial difuso) y `/nux` (comandos rápidos / Ask Nux).

---

## Tests y validación

```bash
cargo test --manifest-path crates/nux-clip/Cargo.toml
cargo test --manifest-path crates/nux-ai-router/Cargo.toml
noctalia plugins lint plugin/nux
systemctl --user status nux-clipd.service
```

---

## Licencia

MIT — ver [`LICENSE`](LICENSE).
