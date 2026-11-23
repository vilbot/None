-- The None desktop's actions by name. Their keys are in keys.json, bound by binds.lua;
-- by hand: `hyprctl eval 'Actions["window.close"]()'`. hyprland.lua makes the table global:
--   Actions = require("actions")({ tty = tty, programs = programs, desktops = 5 })

return function(opts)
    local P, N, tty = opts.programs, opts.desktops, opts.tty
    local A = {}
    local function run(dispatcher) return function() hl.dispatch(dispatcher) end end
    local function exec(cmd) return run(hl.dsp.exec_cmd(cmd)) end
    local shell = "qs -p " .. tty .. "shell ipc call "   -- None's shell (shell)

    -- Desktops 1..N, wrapping around (Hyprland's relative workspaces don't stop at N).
    local function step(delta)
        local id = (hl.get_active_workspace() or {}).id or 1
        return (id - 1 + delta) % N + 1
    end
    for n = 1, N do
        A["desktop.goto." .. n] = run(hl.dsp.focus({ workspace = n }))
        A["desktop.move." .. n] = run(hl.dsp.window.move({ workspace = n, follow = false })) -- you stay
        A["desktop.take." .. n] = run(hl.dsp.window.move({ workspace = n, follow = true }))
    end
    A["desktop.next"] = function() hl.dispatch(hl.dsp.focus({ workspace = step(1) })) end
    A["desktop.prev"] = function() hl.dispatch(hl.dsp.focus({ workspace = step(-1) })) end
    A["desktop.move.next"] = function() hl.dispatch(hl.dsp.window.move({ workspace = step(1), follow = false })) end
    A["desktop.move.prev"] = function() hl.dispatch(hl.dsp.window.move({ workspace = step(-1), follow = false })) end
    A["desktop.last"] = run(hl.dsp.focus({ workspace = "previous" }))
    A["scratchpad.toggle"] = run(hl.dsp.workspace.toggle_special("scratchpad"))
    A["scratchpad.move"] = run(hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }))

    -- Windows
    local resize = { left = { -60, 0 }, down = { 0, 60 }, up = { 0, -60 }, right = { 60, 0 } }
    for dir, xy in pairs(resize) do
        A["window.focus." .. dir] = run(hl.dsp.focus({ direction = dir }))
        A["window.move." .. dir] = run(hl.dsp.window.move({ direction = dir }))
        A["window.swap." .. dir] = run(hl.dsp.window.swap({ direction = dir }))
        A["window.resize." .. dir] = run(hl.dsp.window.resize({ x = xy[1], y = xy[2], relative = true }))
    end
    A["window.close"] = run(hl.dsp.window.close())
    A["window.fullscreen"] = run(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
    A["window.maximize"] = run(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
    A["window.float"] = run(hl.dsp.window.float({ action = "toggle" }))
    A["window.pin"] = run(hl.dsp.window.pin())
    A["window.center"] = run(hl.dsp.window.center())
    A["window.split"] = run(hl.dsp.layout("togglesplit"))
    A["group.toggle"] = run(hl.dsp.group.toggle())
    A["group.next"] = run(hl.dsp.group.next())
    A["group.prev"] = run(hl.dsp.group.prev())

    -- Universal clipboard (as in Omarchy): Super+C/V/X/A copy, paste, cut and select all in every
    -- app, by sending it its own key: Ctrl+C/V/X/A. A terminal gets Ctrl+Shift+C/V for copy and
    -- paste, so Ctrl+C stays its interrupt; None's shell (the launcher, where Ctrl+C erases) gets
    -- Ctrl+Insert / Shift+Insert.
    -- The key goes to whatever has the keyboard, down and then up: hl.dsp.send_shortcut can leave
    -- the sent key stuck or repeating (Hyprland discussion 14099)
    local function send(mods, key)
        hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))
        hl.timer(function()
            hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
        end, { timeout = 50, type = "oneshot" })
    end
    local terminals = { foot = true, footclient = true, kitty = true, Alacritty = true,
        ["com.mitchellh.ghostty"] = true, ["org.wezfurlong.wezterm"] = true }
    local function keyboard_in()   -- "shell", "terminal" or "app"
        for _, layer in ipairs(hl.get_layers()) do
            if layer.mapped and layer.keyboard_interactivity == 1 then return "shell" end   -- exclusive
        end
        local class = (hl.get_active_window() or {}).class or ""
        return (terminals[class] or class:find("^tty%-")) and "terminal" or "app"
    end
    local function clip(app, terminal, shell)
        local keys = { app = app, terminal = terminal or app, shell = shell or app }
        return function()
            local k = keys[keyboard_in()]
            send(k[1], k[2])
        end
    end
    A["clipboard.copy"] = clip({ "CTRL", "C" }, { "CTRL SHIFT", "C" }, { "CTRL", "Insert" })
    A["clipboard.paste"] = clip({ "CTRL", "V" }, { "CTRL SHIFT", "V" }, { "SHIFT", "Insert" })
    A["clipboard.cut"] = clip({ "CTRL", "X" })
    A["clipboard.selectall"] = clip({ "CTRL", "A" })

    -- Launching
    A["launcher"] = exec(P.launcher)
    A["terminal"] = exec(P.terminal)
    A["settings"] = exec(tty .. "settings.sh")                       -- the Settings app (settings)
    A["help.keys"] = exec(tty .. "settings.sh shortcuts")
    A["layout.next"] = exec("hyprctl switchxkblayout all next")
    A["screenshot.region"] = exec(tty .. "bin/screenshot")

    -- Function keys
    A["brightness.down"] = exec(shell .. "brightness down")
    A["brightness.up"] = exec(shell .. "brightness up")
    A["appearance.toggle"] = exec(tty .. "appearance.sh toggle")
    A["media.back"] = exec("playerctl position 5-")
    A["media.playpause"] = exec("playerctl play-pause")
    A["media.forward"] = exec("playerctl position 5+")
    A["media.next"] = exec("playerctl next")
    A["media.prev"] = exec("playerctl previous")
    A["volume.mute"] = exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
    A["volume.down"] = exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-")
    A["volume.up"] = exec("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+")
    A["panel.control"] = exec(tty .. "panel.sh")                     -- the control center (F5)

    -- Session. Logout ends None: greetd shows the login screen again (greeter)
    A["session.reload"] = run(hl.dsp.reload_config())
    A["session.exit"] = run(hl.dsp.exit())
    A["session.lock"] = exec(P.lock)
    A["session.sleep"] = exec(P.sleep)

    return A
end
