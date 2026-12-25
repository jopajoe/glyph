-- Glyph — what the shell needs from Hyprland (Lua config, Hyprland 0.57+).
-- install.sh offers to paste this into ~/.config/hypr/hyprland.lua or to copy it next to it and load it with dofile.
-- If a key is already taken in your config, change it here (or in the copy).

-- autostart: the whole shell as one process under a supervisor (restarts it after a crash)
hl.on("hyprland.start", function()
    hl.exec_cmd("$HOME/.config/quickshell/qs-run")
end)

-- keybinds
hl.bind("SUPER + R", hl.dsp.global("qs:launcher"))                     -- launcher
hl.bind("SUPER + A", hl.dsp.global("qs:windows"))                      -- all windows in a grid
hl.bind("SUPER + D", hl.dsp.global("qs:dict"))                         -- dictionary / translator
hl.bind("SUPER + X", hl.dsp.exec_cmd("qs ipc call shell toggleBar"))   -- hide / show the bar
hl.bind(" + Print",  hl.dsp.exec_cmd("qs ipc call screenshot shoot"))  -- screenshot / screen recording
-- volume keys: a second bind next to your own (wpctl … stays as is) — at 100% and at 0% the volume popup bumps into the wall
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("qs ipc call volume nudge"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("qs ipc call volume nudgeDown"), { locked = true, repeating = true })

-- tiling dwindle <-> scrolling, with the [ LAYOUT ] plate
hl.bind("SUPER + W", function()
    local ws = hl.get_active_workspace()
    if not ws then return end
    local next_layout = (ws.tiled_layout == "dwindle") and "scrolling" or "dwindle"
    hl.workspace_rule({ workspace = tostring(ws.name), layout = next_layout })
    hl.exec_cmd("qs ipc call layout tiling " .. next_layout)
end)

-- blur under the shell's panels
hl.layer_rule({
    name = "glyph-blur",
    match = {namespace = "qs-bar|qs-bar-menu|qs-bar-lyrics|qs-bar-edge|qs-notifications|qs-layout-osd|qs-layout-plate|qs-launcher|qs-desk-cards|qs-sharepicker|qs-windows|qs-settings|qs-keybinds|volume-osd"},
    blur = true,
    ignore_alpha = 0.3,
    blur_popups = true,
})
-- these windows animate themselves (otherwise they "blink" when closing)
hl.layer_rule({
    name = "glyph-noanim",
    match = {namespace = "qs-settings|qs-keybinds"},
    no_anim = true,
})
-- screenshot, screen-share picker and launcher overlays: fade only
hl.layer_rule({
    name = "glyph-fade",
    match = {namespace = "qs-screenshot|qs-sharepicker|qs-launcher"},
    animation = "fade",
})
