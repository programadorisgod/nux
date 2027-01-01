# Nux (`Nusa + Linux`)

Suite ultraligera inspirada en [Nusa](https://nusalabs.app/) construida nativamente para **Linux / Wayland (Hyprland + Noctalia Shell v5.8.0)**:

- **Notch vivo (`programadorisgod/nux`)**: plugin nativo Luau (`plugin_api = 43`) con triple `[[layer]]` inmutable (`notch_pill`, `notch_alert` de `300×46 px` y `notch_expanded` de `423×168 px` a `ui_scale = 1.20`), animaciones fluidas (`0% CPU` en reposo) y 9 pestañas con datos reales.
- **Portapapeles en Rust (`nux-clip`)**: daemon SQLite WAL con deduplicación SHA-256, pinning, blobs de imagen y búsqueda difusa (`nucleo-matcher`) con **`~3.5–5.3 MB RSS`**.
- **Router IA local-primero (`nux-ai-router`)**: **Cactus Compute `Needle 3`** (~34 MB, `~205 tok/s` en Haswell AVX2) con escalado opcional a **Gemini BYOK** cifrado en Secret Service.

> Los dotfiles de CachyOS + Hyprland + Noctalia se mantienen separados en [`programadorisgod/configuracion`](https://github.com/programadorisgod/configuracion/tree/main/linux/cachyos-noctalia).

---

## Características

- **Media & Letras**: control MPRIS, volumen con mute, letras sincronizadas (LRCLIB) y acceso rápido al progreso diario de agua.
- **Calendario & Google Calendar**: vista mensual integrada con eventos locales (tareas con fecha) y sincronización opcional de URL `.ics` privada.
- **Pomodoro por rondas**: ciclo de 4 sesiones (`1 • 2 • 3 • 4 Long`) con línea de tiempo interactiva, transiciones automáticas, alertas violetas inline y botón de activación rápida de postura (`30m`).
- **Recordatorio de agua**: plan automático calculado a partir de tamaño del termo, meta diaria y horario; anillo de progreso animado y alertas inline de beber/rellenar.
- **Recordatorio de postura**: monitoreo ergonómico durante toda la jornada (`30 min` por defecto, configurable de `5` a `90 min` o solo durante foco) con 4 consejos rotativos —incluyendo ponerse de pie y estirar 30 seg—, alerta teal persistente hasta pulsar **Listo** o **Luego** (`+5 min`) y aplazamiento automático en pantalla completa o cuando ya hay otra alerta visible.
- **To-do diario**: lista rápida de pendientes y completadas con fecha de vencimiento.
- **Widgets de sistema**: métricas en tiempo real de CPU, temperatura, RAM, disco y red junto con el estado del termo y recordatorios.
- **Shelf & Clipboard**: bandeja de archivos temporales junto al historial difuso de `nux-clip`.
- **Ask, Translate & Smart OCR**: consultas rápidas, traducción, cálculo/conversión de divisas y OCR desacoplado (`grim` + `slurp` + `tesseract`).
- **Idioma y personalización**: selector **ES / EN**, tamaños `S / M / L`, efecto glass, mascota y comprobador de dependencias multi-distro.

---

## Capturas en `DP-1` (`1600×900`)

### Barra superior con pill de Nux

![Barra superior con pill Nux](docs/screenshots/bar_dp1.png)

### Pestañas principales (`423×168 px` a `ui_scale = 1.20`)

| Media & Letras (MPRIS + LRCLIB) | Calendario mensual + Google Calendar `.ics` |
| :---: | :---: |
| ![Media y letras](docs/screenshots/notch_media.png) | ![Calendario mensual](docs/screenshots/notch_calendar.png) |
| **Pomodoro por rondas + toggle de postura (`30m`)** | **Agua & Termo** (plan automático y anillo animado) |
| ![Pomodoro](docs/screenshots/notch_focus.png) | ![Agua y termo](docs/screenshots/notch_water.png) |
| **Ajustes de Agua** (termo, meta, horario y cálculo) | **To-do** (`Pend. / Hechas`) |
| ![Ajustes de Agua](docs/screenshots/notch_water_settings.png) | ![Todo](docs/screenshots/notch_todo.png) |
| **Widgets** (`SYS`: CPU/RAM/Disco/Red + `WATER`) | **Shelf & Clip** (Rust `nux-clip` fuzzy) |
| ![Widgets](docs/screenshots/notch_widgets.png) | ![Shelf y Clip](docs/screenshots/notch_shelf.png) |
| **Ask, Translate & Smart OCR** (`Needle 3 → Gemini`) | |
| ![Ask y Translate](docs/screenshots/notch_ask.png) | |

### Sub-pestañas de Ajustes

| Agua | Google Calendar (`.ics`) |
| :---: | :---: |
| ![Ajustes Agua](docs/screenshots/notch_settings.png) | ![Ajustes GCal](docs/screenshots/notch_settings_gcal.png) |
| **API Key** (Secret Service) | **Notch** (tamaño, idioma, glass, mascota, deps) |
| ![Ajustes API Key](docs/screenshots/notch_settings_key.png) | ![Ajustes Notch](docs/screenshots/notch_settings_notch.png) |

### Alertas inline (`300×46 px`)

| Agua — Hora de beber | Agua — Hora de rellenar |
| :---: | :---: |
| ![Alerta beber agua](docs/screenshots/alert_drink.png) | ![Alerta rellenar termo](docs/screenshots/alert_refill.png) |
| **Pomodoro — Descanso corto** | **Pomodoro — Descanso largo** |
| ![Alerta descanso corto](docs/screenshots/alert_pomo_break.png) | ![Alerta descanso largo](docs/screenshots/alert_pomo_long.png) |
| **Postura — Postura recta / Relaja hombros** | **Postura — Ponte de pie / Estira 30 seg** |
| ![Alerta postura 1](docs/screenshots/alert_posture_1.png) | ![Alerta postura 4](docs/screenshots/alert_posture_4.png) |

---

## Arquitectura

```mermaid
flowchart LR
  Pill["notch_pill ([[layer]] inmutable)"]
  Alert["notch_alert ([[layer]] inline)"]
  Exp["notch_expanded (9 tabs)"]
  Svc["nux-service (service.luau)"]
  Clip["nux-clipd (Rust + SQLite WAL)"]
  AI["nux-ai-router (Rust)"]
  Cact["Cactus Needle 3 (~34 MB local)"]
  Key["Secret Service (secret-tool)"]
  Gem["Gemini API (BYOK)"]
  GCal["Google Calendar .ics (privado)"]

  Pill -- "hover / clic" --> Svc
  Svc --> Alert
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
├── scripts/                # backup.sh, restore.sh, nux-deps.sh, nux-ocr.sh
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
