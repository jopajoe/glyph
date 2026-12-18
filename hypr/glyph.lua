-- Glyph — всё, что оболочке нужно от Hyprland (конфиг на Lua, Hyprland 0.57+).
-- Скопируй в свой ~/.config/hypr/hyprland.lua (лучше в конец) или подключи файлом:
--   dofile(os.getenv("HOME") .. "/.config/quickshell/hypr/glyph.lua")
-- Если у тебя уже свои бинды на эти клавиши — поменяй клавиши здесь.

local mod = "SUPER"

-- автозапуск: вся оболочка одним процессом под супервизором (сам поднимет после падения)
hl.on("hyprland.start", function()
    hl.exec_cmd("$HOME/.config/quickshell/qs-run")
end)

-- бинды
hl.bind(mod .. " + R", hl.dsp.global("qs:launcher"))   -- лаунчер
hl.bind(mod .. " + A", hl.dsp.global("qs:windows"))    -- все окна сеткой
hl.bind(mod .. " + D", hl.dsp.global("qs:dict"))       -- словарь / переводчик
hl.bind(mod .. " + I", hl.dsp.global("qs:ai"))         -- ИИ-чат
hl.bind(mod .. " + X", hl.dsp.exec_cmd("qs ipc call shell toggleBar"))   -- спрятать/показать бар
hl.bind(" + Print", hl.dsp.exec_cmd("qs ipc call screenshot shoot"))     -- скриншот / запись экрана

-- переключение тайлинга dwindle <-> scrolling с плашкой [ LAYOUT ]
hl.bind(mod .. " + W", function()
    local ws = hl.get_active_workspace()
    if not ws then return end
    local next_layout = (ws.tiled_layout == "dwindle") and "scrolling" or "dwindle"
    hl.workspace_rule({ workspace = tostring(ws.name), layout = next_layout })
    hl.exec_cmd("qs ipc call layout tiling " .. next_layout)
end)

-- аварийно включить экран, если его погасил режим сна бара
hl.bind(mod .. " + ALT + D", hl.dsp.dpms({ action = "on" }), { locked = true })

-- громкость: OSD оболочка рисует сама, ей нужен только wpctl
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true })

-- блюр под панелями оболочки
hl.layer_rule({
    name = "glyph-blur",
    match = {namespace = "qs-bar|qs-bar-menu|qs-bar-lyrics|qs-bar-edge|qs-notifications|qs-layout-osd|qs-layout-plate|qs-launcher|qs-desk-cards|qs-sharepicker|qs-windows|qs-settings|qs-ai|volume-osd"},
    blur = true,
    ignore_alpha = 0.3,
    blur_popups = true,
})
-- эти окна анимируют себя сами (иначе при закрытии «подмигивают»)
hl.layer_rule({
    name = "glyph-noanim",
    match = {namespace = "qs-settings|qs-ai"},
    no_anim = true,
})
-- оверлеи скриншота, выбора окна для стрима и лаунчера: только затухание
hl.layer_rule({
    name = "glyph-fade",
    match = {namespace = "qs-screenshot|qs-sharepicker|qs-launcher"},
    animation = "fade",
})
