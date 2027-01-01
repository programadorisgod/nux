#Requires AutoHotkey v2.0
; Atajos opcionales de Notas Rápidas para Windows (espejo de Nux en Linux)
; Archivo local: %USERPROFILE%\Documents\nux-notes.md
;   Ctrl + Alt + N  -> Abrir nux-notes.md
;   Win  + Shift + N -> Capturar nota rápida (o texto seleccionado/portapapeles)

global NotesFile := EnvGet("USERPROFILE") "\Documents\nux-notes.md"

^!n:: {
    if !FileExist(NotesFile)
        FileAppend("# Notas rápidas`n`n", NotesFile, "UTF-8")
    Run('notepad.exe "' NotesFile '"')
}

#+n:: {
    ib := InputBox("Escribe una nota rápida:", "Nux Notas", "w360 h120", A_Clipboard)
    if (ib.Result = "OK" && Trim(ib.Value) != "") {
        stamp := FormatTime(, "yyyy-MM-dd HH:mm")
        FileAppend("- **[" stamp "]** " Trim(ib.Value) "`n", NotesFile, "UTF-8")
        TrayTip("Nota guardada en nux-notes.md", "Nux Notas")
    }
}
