-- Snippet opcional para Hyprland 0.57+ (Lua) con Nux
-- Añade require("config.nux") o copia estas reglas a tu bindings/windowrules.

hl.bind("SUPER + N",         hl.dsp.exec_cmd("noctalia msg plugin programadorisgod/nux:nux-service all notch-toggle ''"))
hl.bind("SUPER + SHIFT + N", hl.dsp.exec_cmd("noctalia msg plugin programadorisgod/nux:nux-service all notch-tab notes"))
hl.bind("SUPER + ALT + N",   hl.dsp.exec_cmd("noctalia msg plugin programadorisgod/nux:nux-service all note-quick-clip ''"))
hl.bind("SUPER + ALT + T",   hl.dsp.exec_cmd("noctalia msg plugin programadorisgod/nux:nux-service all ocr ''"))

-- Animación nativa GPU (60 FPS, 0% CPU en reposo)
hl.layer_rule({
    name      = "nux-expanded-motion",
    match     = { namespace = "^noctalia-plugin:programadorisgod/nux:notch_expanded$" },
    no_anim   = false,
    animation = "slide top",
})

hl.layer_rule({
    name      = "nux-alert-motion",
    match     = { namespace = "^noctalia-plugin:programadorisgod/nux:notch_alert$" },
    no_anim   = false,
    animation = "slide top",
})
