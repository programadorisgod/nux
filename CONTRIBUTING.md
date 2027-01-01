# Contribuir a Nux

Gracias por tu interés en contribuir a **Nux** (`Nusa + Linux`, con arquitectura pensada para soportar también Windows próximamente).

## Arquitectura rápida

- `crates/nux-clip/` — Daemon + CLI de portapapeles Wayland en Rust (`SQLite WAL`, `nucleo-matcher`).
- `crates/nux-notifd/` — Monitor pasivo D-Bus en Rust para notificaciones inline en el notch (worker thread no bloqueante, `0` zombies).
- `crates/nux-ai-router/` — Router IA local-primero (`Cactus Needle 3 → Gemini BYOK`).
- `plugin/nux/` — Plugin nativo Noctalia Shell (`Luau`, `plugin_api = 43`).
- `extras/` — Reglas/atajos opcionales para Hyprland Lua y script AutoHotkey v2 para Windows (`nux-notes-win.ahk`).
- `scripts/` — Backup/restore (`SHA-256`), detector multi-distro (`nux-deps.sh`) y OCR desacoplado (`nux-ocr.sh`).

## Requisitos para pruebas locales

```bash
cargo test --manifest-path crates/nux-clip/Cargo.toml
cargo test --manifest-path crates/nux-notifd/Cargo.toml
cargo test --manifest-path crates/nux-ai-router/Cargo.toml
bash -n install.sh scripts/*.sh
noctalia plugins lint plugin/nux
```

## Convenciones

- **Seguridad primero:** nunca subas `settings.toml`, claves API, URLs `.ics`, `*.db`, `*.cact`, `notes.json` ni `target/`.
- **Rendimiento en reposo:** evitar forks innecesarios en `service.luau`, usar `setStateIfChanged()` y truncado seguro UTF-8 (`utf8.len` / `utf8.offset`).
- **Sin `load()` / `eval`:** usar el parser aritmético recursivo (`safeEvalMath`) en expresiones rápidas.
- **Compatibilidad Windows:** al añadir lógica de dominio nueva (agua, Pomodoro, postura, notas, cola de notificaciones), mantenla desacoplada de comandos Linux (`busctl`, `wpctl`, `hyprctl`) para facilitar su extracción a un futuro `crates/nux-core`.
