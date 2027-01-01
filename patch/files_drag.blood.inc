// Carries a drag that starts in one `files` split over to another split.
// `patch/drag.blood` appends this to Next's main.blood and main_tests.blood.
//
// `files` -> Next: `OSC 3008 ; start=next-files ; op=... ; key=value ST`
// Next -> `files`: bracketed paste `<token>;<message>`.

priv const FD_CONTEXT: str = "next-files"

priv struct FileDrag {
    source: Option<PaneId> = .None,
    over: Option<PaneId> = .None,
    over_row: u64 = 0u64,
    over_copy: bool = false,
    path: str = "",
    /// What the label beside the pointer shows.
    name: str = "",
    icon: str = "",
    color: u32 = 0u32,
    copy: bool = false,
    /// The SSH session the item comes from; empty for this machine.
    from: SshPane = SshPane {},
}

/// The label that follows the pointer during a drag. An empty `name` hides it.
@derive(std.Eq)
priv struct FileDragLabel {
    name: str = "",
    icon: str = "",
    color: u32 = 0u32,
    action: str = "",
    x: f32 = 0.0,
    y: f32 = 0.0,
}

priv fn fd_field(ctx: vt.ContextSignal, key: str) -> str {
    for f in ctx.fields {
        if f.key == key { return f.value.clone() }
    }
    ""
}

priv fn fd_is_hex(text: str) -> bool {
    if text.len() == 0u64 || text.len() % 2u64 != 0u64 || text.len() > 8192u64 { return false }
    for i in 0..text.len() {
        let b = text.byte(i)
        if !((b >= '0' && b <= '9') || (b >= 'a' && b <= 'f')) { return false }
    }
    true
}

priv fn fd_nibble(b: u8) -> u8 {
    if b >= 'a' { b - 'a' + 10u8 } else { b - '0' }
}

priv fn fd_decode(hex: str) -> str {
    let out = std.bytes.Bytes.with_capacity(hex.len() / 2u64)
    let i = 0u64
    while i + 1u64 < hex.len() {
        out.push_byte(fd_nibble(hex.byte(i)) * 16u8 + fd_nibble(hex.byte(i + 1u64)))
        i += 2u64
    }
    std.bytes.Bytes.into_str_lossy(move out)
}

/// Reads up to six hex digits, or 0.
priv fn fd_number(hex: str) -> u32 {
    if !fd_is_hex(hex) || hex.len() > 6u64 { return 0u32 }
    let n = 0u32
    for i in 0..hex.len() { n = n * 16u32 + fd_nibble(hex.byte(i)).to_u32() }
    n
}

/// Accepts only the icon ranges `files` uses.
priv fn fd_icon(hex: str) -> str {
    let cp = fd_number(hex)
    if vt.glyph_is_pua(cp) || (cp >= 0x2300u32 && cp <= 0x2BFFu32) || (cp >= 0x1F300u32 && cp <= 0x1FAFFu32) {
        return std.text.from_scalar(cp)
    }
    ""
}

priv fn fd_name(path: str) -> str {
    let start = path.len()
    while start > 0u64 && path.byte(start - 1u64) != '/' { start -= 1u64 }
    let name = ch_sanitize_long_middle(path[start..path.len()], 36u64)
    if name.len() == 0u64 { "item" } else { name }
}

priv fn fd_names(payload: str) -> str {
    let paths = payload.split("\x00")
    let names = ""
    for i in 0..std.num.min(paths.len(), 5u64) {
        if i > 0u64 { names.push("\n") }
        names.push(fd_name(paths[i]))
    }
    if paths.len() > 5u64 { names.push("\n+${paths.len() - 5u64} more") }
    names
}

priv fn fd_accepts_path(p: BtPaneEntry) -> bool {
    let modes = p.state.term.modes()
    (modes.mouse_tracking is vt.MouseTracking.X10) && modes.bracketed_paste
}

/// Quotes a path for a shell prompt. Paths with control characters are refused.
priv fn fd_shell_quote(path: str) -> str {
    if path.len() == 0u64 { return "" }
    let plain = true
    for i in 0..path.len() {
        let b = path.byte(i)
        if b < 0x20u8 || b == 0x7Fu8 { return "" }
        let safe = (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9')
            || b == '/' || b == '.' || b == '_' || b == '-' || b == '+' || b == ',' || b == ':' || b == '@'
        if !safe { plain = false }
    }
    if plain { return "${path} " }
    let out = std.bytes.Bytes.with_capacity(path.len() + 8u64)
    out.push_byte('\'')
    for i in 0..path.len() {
        let b = path.byte(i)
        if b == '\'' { out.push_str("'\\''") } else { out.push_byte(b) }
    }
    out.push_str("' ")
    std.bytes.Bytes.into_str_lossy(move out)
}

priv fn fd_frame(token: str, msg: str) -> str {
    "\x1b[200~${token};${msg}\x1b[201~"
}

priv fn fd_payload(kind: str, row: u64, copy: bool, path: str) -> str {
    let op = if copy { "copy" } else { "move" }
    "${kind};${row};${op};${path}"
}

/// A pane accepts drags only while its registered `files` still owns the screen.
priv fn fd_ready(p: BtPaneEntry) -> bool {
    if p.files_token.len() == 0u64 || p.is_remote || p.exited_banner { return false }
    let modes = p.state.term.modes()
    (modes.mouse_tracking is vt.MouseTracking.Any) && modes.bracketed_paste
}

priv fn fd_send(mut app: BtApp, wi: u64, pane: PaneId, msg: str, mux: view BtMux) needs { pty.PtySys, std.os.Libc, std.Log } {
    let .Some(pi) = bt_find_pane_idx(app.wins[wi].model.panes.view_of(), pane) else { return }
    if !fd_ready(app.wins[wi].model.panes[pi]) { return }
    let out = std.bytes.Bytes.new()
    out.push_str(fd_frame(app.wins[wi].model.panes[pi].files_token, msg))
    let mux_id = app.wins[wi].model.panes[pi].mux_id
    bt_send_pty_bytes(mut app, mux_id, move out, mux)
}

priv fn fd_reset(mut app: BtApp, wi: u64, mux: view BtMux) needs { pty.PtySys, std.os.Libc, std.Log } {
    let d = app.wins[wi].file_drag.clone()
    app.wins[wi].file_drag = FileDrag {}
    if d.over is .Some(o) { fd_send(mut app, wi, o, "leave", mux) }
    if d.source is .Some(s) { fd_send(mut app, wi, s, "end", mux) }
}

/// Handles an OSC context signal from `files`. Returns false for unrelated signals.
priv fn fd_on_signal(mut app: BtApp, wi: u64, pi: u64, pane: PaneId, ext: vt.OscExtEvent, mux: view BtMux) -> bool needs { pty.PtySys, std.os.Libc, std.Log } {
    let .ContextSignal(ctx) = ext else { return false }
    if ctx.id == SSH_CONTEXT {
        ssh_on_signal(mut app, wi, pi, pane, ctx, mux)
        return true
    }
    if ctx.id != FD_CONTEXT { return false }
    if app.wins[wi].model.panes[pi].is_remote { return true }
    // Output from a remote host must not act as a local `files`.
    if app.wins[wi].model.panes[pi].ssh.term { return true }
    match fd_field(ctx, "op") {
        "ready" => {
            let token = fd_field(ctx, "token")
            if fd_is_hex(token) && token.len() <= 64u64 {
                app.wins[wi].model.panes[pi].files_token = token
                app.wins[wi].model.panes[pi].ssh.fresh = true
            }
        },
        "back" => {
            if fd_ready(app.wins[wi].model.panes[pi]) && ly_active_pane(app.wins[wi].model.ws) == .Some(pane) {
                if ssh_group_of(app.wins[wi], pane) is .Some(g) && app.wins[wi].ssh_groups[g].shown {
                    let path = fd_field(ctx, "path")
                    let remote = app.wins[wi].model.panes[pi].ssh.id.len() > 0u64
                    app.wins[wi].ssh_groups[g].want = SSH_WANT_HIDE
                    app.wins[wi].ssh_groups[g].go = if remote && fd_is_hex(path) { path } else { "" }
                }
            }
        },
        "bye" => {
            app.wins[wi].model.panes[pi].files_token = ""
            if app.wins[wi].file_drag.source == .Some(pane) { fd_reset(mut app, wi, mux) }
        },
        "drag" | "drag-group" => {
            let path = fd_field(ctx, "path")
            // Only the split holding the left button may start a drag.
            if fd_is_hex(path) && fd_ready(app.wins[wi].model.panes[pi])
                && app.wins[wi].pane_capture_id == .Some(pane) && app.wins[wi].pane_buttons_down == 1u8 {
                let held = ui.terminal.mods_from_host_for(app.wins[wi].tracker.tracked_mods, app.platform)
                let name = fd_names(fd_decode(path))
                app.wins[wi].file_drag = FileDrag {
                    source: .Some(pane), path, name,
                    icon: fd_icon(fd_field(ctx, "icon")),
                    color: fd_number(fd_field(ctx, "color")),
                    copy: held.alt || held.ctrl,
                    from: app.wins[wi].model.panes[pi].ssh.clone(),
                }
                if fd_field(ctx, "op") == "drag-group" {
                    fd_send(mut app, wi, pane, "group-label", mux)
                }
            }
        },
        "cancel" => {
            if app.wins[wi].file_drag.source == .Some(pane) {
                let d = app.wins[wi].file_drag.clone()
                app.wins[wi].file_drag = FileDrag {}
                if d.over is .Some(o) { fd_send(mut app, wi, o, "leave", mux) }
            }
        },
        "split" => {
            let path = fd_field(ctx, "path")
            // Only the focused `files` split may ask for another one.
            if fd_is_hex(path) && fd_ready(app.wins[wi].model.panes[pi])
                && ly_active_pane(app.wins[wi].model.ws) == .Some(pane) {
                let cwd = fd_decode(path)
                if cwd.starts_with("/") {
                    app.wins[wi].file_split = FileSplit { pane: .Some(pane), down: fd_field(ctx, "side") == "down", cwd }
                    if fd_field(ctx, "shell") == "1" {
                        app.wins[wi].file_split.shell = true
                    } else {
                        ssh_plan_split(mut app.wins[wi], pi, path, fd_field(ctx, "local") == "1")
                    }
                }
            }
        },
        "close" => {
            // Only the focused `files` split may close itself.
            if fd_ready(app.wins[wi].model.panes[pi]) && ly_active_pane(app.wins[wi].model.ws) == .Some(pane) {
                app.wins[wi].file_split = FileSplit { pane: .Some(pane), close: true }
            }
        },
        "changed" => {
            if !fd_ready(app.wins[wi].model.panes[pi]) { return true }
            for w in 0..app.wins.len() {
                for p in 0..app.wins[w].model.panes.len() {
                    let other = app.wins[w].model.panes[p].id
                    if w != wi || other != pane { fd_send(mut app, w, other, "refresh", mux) }
                }
            }
        },
        _ => (),
    }
    true
}

priv fn fd_hit(app: BtApp, wi: u64, px: f32, py: f32) -> Option<LyPaneRect> {
    let bounds = bt_ws_bounds(app.wins[wi].model)
    let res = ly_compute_rects(app.wins[wi].model.ws, bounds, BT_DIVIDER_PT)
    bt_hit_pane(res.panes.view_of(), px, py)
}

priv fn fd_row(app: BtApp, wi: u64, pr: LyPaneRect, px: f32, py: f32) -> u64 {
    let .Some(pi) = bt_find_pane_idx(app.wins[wi].model.panes.view_of(), pr.pane) else { return 0u64 }
    let metrics = app.wins[wi].model.panes[pi].state.metrics
    let size = app.wins[wi].model.panes[pi].state.term.size()
    let (_col, row) = metrics.hit_cell(px - pr.rect.x, py - pr.rect.y, size)
    row
}

/// The `files` split and message for a Cmd-click on a list row. Mouse reports
/// cannot carry Cmd, and Next's link opener would skip the checks in `files`.
priv fn fd_ext_click(app: BtApp, wi: u64, ev: ui.engine.HostEvent) -> Option<(PaneId, str)> {
    if ev.kind != ui.engine.EV_DOWN || !bt_is_left_button(ev.mods) { return .None }
    if !(app.platform is ui.terminal.HostPlatform.MacOs) { return .None }
    if app.wins[wi].pane_buttons_down != 0u8 || app.wins[wi].bar_press_active { return .None }
    let mods = ui.terminal.mods_from_host_for(ev.mods | app.wins[wi].tracker.tracked_mods, app.platform)
    if !mods.super_key || mods.shift || mods.alt || mods.ctrl { return .None }
    let px: f32 = ev.a.to_f32() / 16.0
    let py: f32 = ev.b.to_f32() / 16.0
    let bar_h: f32 = bt_chrome_bar_height(app.wins[wi].model)
    if bar_h > 0.0 && py < bar_h { return .None }
    let res = ly_compute_rects(app.wins[wi].model.ws, bt_ws_bounds(app.wins[wi].model), BT_DIVIDER_PT)
    if bt_hit_divider(res.dividers.view_of(), px, py) is .Some(_) { return .None }
    let .Some(pr) = bt_hit_pane(res.panes.view_of(), px, py) else { return .None }
    let .Some(pi) = bt_find_pane_idx(app.wins[wi].model.panes.view_of(), pr.pane) else { return .None }
    let p = app.wins[wi].model.panes[pi]
    if !fd_ready(p) || !(p.state.overlay is ui.terminal.Overlay.None) { return .None }
    let size = p.state.term.size()
    let (col, row) = p.state.metrics.hit_cell(px - pr.rect.x, py - pr.rect.y, size)
    // The list in `files` starts on row 6 and ends above two footer rows.
    if row < 6u64 || row + 2u64 >= size.rows { return .None }
    .Some((pr.pane, "ext;${row};${col}"))
}

/// The focused `files` split when `ev` is Cmd+R on macOS, its rename shortcut.
priv fn fd_rename_key(app: BtApp, wi: u64, ev: ui.engine.HostEvent) -> Option<PaneId> {
    if ev.a != 114i32 && ev.a != 82i32 { return .None }
    fd_cmd_key(app, wi, ev)
}

/// The focused `files` split when `ev` is Cmd+Enter on macOS, which opens externally.
priv fn fd_ext_key(app: BtApp, wi: u64, ev: ui.engine.HostEvent) -> Option<PaneId> {
    if ev.a != ui.engine.HOST_KEY_ENTER && ev.a != 10i32 { return .None }
    fd_cmd_key(app, wi, ev)
}

/// The focused `files` split when `ev` is Cmd+Backspace or Cmd+Delete on macOS.
priv fn fd_delete_key(app: BtApp, wi: u64, ev: ui.engine.HostEvent) -> Option<(PaneId, str)> {
    let msg = if ev.a == ui.engine.HOST_KEY_BACKSPACE || ev.a == 8i32 {
        "delete-back"
    } else if ev.a == ui.engine.HOST_KEY_DELETE {
        "delete"
    } else {
        return .None
    }
    let .Some(pane) = fd_cmd_key(app, wi, ev) else { return .None }
    .Some((pane, msg))
}

/// The focused `files` split when `ev` is a key pressed with only Cmd on macOS.
priv fn fd_cmd_key(app: BtApp, wi: u64, ev: ui.engine.HostEvent) -> Option<PaneId> {
    if ev.kind != ui.engine.EV_KEY { return .None }
    if !(app.platform is ui.terminal.HostPlatform.MacOs) { return .None }
    let mods = ui.terminal.mods_from_host_for(ev.mods, app.platform)
    if !mods.super_key || mods.shift || mods.alt || mods.ctrl { return .None }
    let .Some(pane) = ly_active_pane(app.wins[wi].model.ws) else { return .None }
    let .Some(pi) = bt_find_pane_idx(app.wins[wi].model.panes.view_of(), pane) else { return .None }
    let p = app.wins[wi].model.panes[pi]
    if !fd_ready(p) || !(p.state.overlay is ui.terminal.Overlay.None) { return .None }
    .Some(pane)
}

/// Routes pointer events while a file drag is active. Returns true when consumed.
priv fn fd_on_event(mut app: BtApp, win_id: u64, wi: u64, ev: ui.engine.HostEvent, mux: view BtMux, now_ns: u64) -> bool needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.Log } {
    let .Some(source) = app.wins[wi].file_drag.source else {
        if ssh_toggle_key(app, wi, ev) {
            if (ev.mods & ui.engine.MOD_REPEAT) == 0u32 { app.wins[wi].model.pending_msgs.push(BtMsg.ToggleSshFiles) }
            return true
        }
        if fd_rename_key(app, wi, ev) is .Some(target) {
            fd_send(mut app, wi, target, "rename", mux)
            return true
        }
        if (ev.a == 122i32 || ev.a == 90i32) && fd_cmd_key(app, wi, ev) is .Some(target) {
            if (ev.mods & ui.engine.MOD_REPEAT) == 0u32 { fd_send(mut app, wi, target, "undo", mux) }
            return true
        }
        if fd_ext_key(app, wi, ev) is .Some(target) {
            // Holding the keys down should open the file once.
            if (ev.mods & ui.engine.MOD_REPEAT) == 0u32 { fd_send(mut app, wi, target, "ext", mux) }
            return true
        }
        if fd_delete_key(app, wi, ev) is .Some((target, msg)) {
            if (ev.mods & ui.engine.MOD_REPEAT) == 0u32 { fd_send(mut app, wi, target, msg, mux) }
            return true
        }
        let .Some((pane, msg)) = fd_ext_click(app, wi, ev) else { return false }
        if ly_active_pane(app.wins[wi].model.ws) != .Some(pane) && ly_focus_pane(mut app.wins[wi].model.ws, pane) {
            bt_sync_window_layout(mut app, win_id, mux, now_ns, false)
        }
        let .Some(w2) = bt_find_win_idx(app.wins.view_of(), win_id) else { return true }
        app.wins[w2].has_ptr = true
        app.wins[w2].pointer_x = ev.a.to_f32() / 16.0
        app.wins[w2].pointer_y = ev.b.to_f32() / 16.0
        // Swallow the matching release as well.
        app.wins[w2].chrome_buttons_down = app.wins[w2].chrome_buttons_down | bt_button_bit(ev.mods)
        fd_send(mut app, w2, pane, msg, mux)
        return true
    }
    if app.wins[wi].pane_capture_id != .Some(source) || ly_active_pane(app.wins[wi].model.ws) != .Some(source) {
        fd_reset(mut app, wi, mux)
        return false
    }
    if ev.kind == ui.engine.EV_KEY {
        if ev.a == ui.engine.HOST_KEY_ESCAPE {
            fd_reset(mut app, wi, mux)
            return true
        }
        return false
    }
    if ev.kind == ui.engine.EV_MODS {
        // Show Move or Copy as soon as the modifier changes.
        let held = ui.terminal.mods_from_host_for(ev.mods, app.platform)
        let now_copy = ssh_drag_copy(app.wins[wi], app.wins[wi].file_drag.over, held.alt || held.ctrl)
        app.wins[wi].file_drag.copy = now_copy
        if app.wins[wi].file_drag.over is .Some(o) && app.wins[wi].file_drag.over_copy != now_copy {
            app.wins[wi].file_drag.over_copy = now_copy
            let msg = ssh_payload("over", app.wins[wi].file_drag.over_row, now_copy, app.wins[wi].file_drag)
            fd_send(mut app, wi, o, msg, mux)
        }
        return false
    }
    if ev.kind != ui.engine.EV_MOVE && ev.kind != ui.engine.EV_UP { return false }
    let px: f32 = ev.a.to_f32() / 16.0
    let py: f32 = ev.b.to_f32() / 16.0
    let mods = ui.terminal.mods_from_host_for(ev.mods | app.wins[wi].tracker.tracked_mods, app.platform)
    let hit = fd_hit(app, wi, px, py)
    let under: Option<PaneId> = if hit is .Some(h) { .Some(h.pane) } else { .None }
    let copy = ssh_drag_copy(app.wins[wi], under, mods.alt || mods.ctrl)
    app.wins[wi].file_drag.copy = copy
    let d = app.wins[wi].file_drag.clone()

    if ev.kind == ui.engine.EV_MOVE {
        let target: Option<PaneId> = .None
        let row = 0u64
        let inside = false
        if hit is .Some(pr) {
            if pr.pane == source {
                inside = true
            } else {
                target = .Some(pr.pane)
                row = fd_row(app, wi, pr, px, py)
            }
        }
        if d.over != target {
            if d.over is .Some(o) { fd_send(mut app, wi, o, "leave", mux) }
        }
        app.wins[wi].file_drag.over = target
        if inside {
            if d.over is .Some(_) {
                // Force the source split to see a fresh position.
                if bt_find_pane_idx(app.wins[wi].model.panes.view_of(), source) is .Some(si) {
                    app.wins[wi].model.panes[si].state.last_mouse_cell = .None
                }
            }
            return false
        }
        app.wins[wi].has_ptr = true
        app.wins[wi].pointer_x = px
        app.wins[wi].pointer_y = py
        if target is .Some(t) {
            if d.over is .None { fd_send(mut app, wi, source, "away", mux) }
            if d.over != target || d.over_row != row || d.over_copy != copy {
                app.wins[wi].file_drag.over_row = row
                app.wins[wi].file_drag.over_copy = copy
                fd_send(mut app, wi, t, ssh_payload("over", row, copy, d), mux)
            }
        }
        return true
    }

    if !bt_is_left_button(ev.mods) { return false }
    if hit is .Some(pr) && pr.pane == source {
        app.wins[wi].file_drag = FileDrag {}
        if d.over is .Some(o) { fd_send(mut app, wi, o, "leave", mux) }
        return false
    }
    // Released outside the source split: end its gesture without a local drop.
    app.wins[wi].file_drag = FileDrag {}
    app.wins[wi].has_ptr = true
    app.wins[wi].pointer_x = px
    app.wins[wi].pointer_y = py
    app.wins[wi].pane_buttons_down = 0u8
    app.wins[wi].pane_capture_id = .None
    if bt_find_pane_idx(app.wins[wi].model.panes.view_of(), source) is .Some(si) {
        app.wins[wi].model.panes[si].state.drag = ui.terminal.DragState.None
    }
    fd_send(mut app, wi, source, "end", mux)
    let target: Option<PaneId> = match hit {
        .Some(pr) => .Some(pr.pane),
        .None => .None,
    }
    if d.over != target {
        if d.over is .Some(o) { fd_send(mut app, wi, o, "leave", mux) }
    }
    let .Some(pr) = hit else { return true }
    let .Some(ti) = bt_find_pane_idx(app.wins[wi].model.panes.view_of(), pr.pane) else { return true }
    if fd_ready(app.wins[wi].model.panes[ti]) {
        let row = fd_row(app, wi, pr, px, py)
        fd_send(mut app, wi, pr.pane, ssh_payload("drop", row, copy, d), mux)
    } else {
        // A shell prompt in the other split receives the quoted path.
        if !ssh_accepts_path(app.wins[wi], ti, d.from) { return true }
        let quoted = ""
        for path in fd_decode(d.path).split("\x00") {
            let word = fd_shell_quote(ssh_drop_text(d.from, app.wins[wi].model.panes[ti].ssh, path))
            if word.len() == 0u64 { return true }
            quoted.push(word)
        }
        if quoted.len() == 0u64 { return true }
        let actions: Vec<ui.terminal.PaneAction> = Vec.new<ui.terminal.PaneAction>()
        app.wins[wi].model.panes[ti].state.handle_input(ui.terminal.PaneInput.Paste(quoted), now_ns, mut actions)
        if actions.len() > 0u64 {
            bt_dispatch_pane_actions(mut app, win_id, pr.pane, mut actions, mux, now_ns, false, true)
        }
    }
    if bt_find_win_idx(app.wins.view_of(), win_id) is .Some(w2) {
        if ly_focus_pane(mut app.wins[w2].model.ws, pr.pane) {
            bt_sync_window_layout(mut app, win_id, mux, now_ns, false)
        }
    }
    true
}

priv fn fd_label(win: BtWin) -> FileDragLabel {
    let d = win.file_drag
    let .Some(source) = d.source else { return FileDragLabel {} }
    if win.pane_capture_id != .Some(source) || ly_active_pane(win.model.ws) != .Some(source) {
        return FileDragLabel {}
    }
    let action: str = if d.copy { "Copy" } else { "Move" }
    if d.over is .Some(o) {
        if bt_find_pane_idx(win.model.panes.view_of(), o) is .Some(oi) {
            if !fd_ready(win.model.panes[oi]) {
                action = if ssh_accepts_path(win, oi, d.from) { "Insert path" } else { "" }
            }
        }
    }
    FileDragLabel { name: d.name.clone(), icon: d.icon.clone(), color: d.color, action, x: win.pointer_x, y: win.pointer_y }
}

/// Runs before every frame, so the label follows the pointer and never outlives its drag.
priv fn fd_sync_label(mut win: BtWin) {
    if (win.file_drag.source is .None) && win.model.file_drag_label.name.len() == 0u64 { return }
    let next = fd_label(win)
    if next != win.model.file_drag_label {
        win.model.file_drag_label = next
        win.model.dirty = true
    }
}

priv const FD_LABEL_H: f32 = 28.0
priv const FD_LABEL_TEXT: f32 = 13.0

priv fn fd_draw_label(m: BtWinModel, pal: ChPalette, mut v: ui.View<BtMsg>) {
    let l = m.file_drag_label
    if l.name.len() == 0u64 || !(m.overlay is BtOverlay.None) { return }
    let face = specimen_face(m)
    let lines = l.name.split("\n")
    let widest = 0u64
    for line in lines { widest = std.num.max(widest, ui.tokens.str_width_with(line, .Unicode)) }
    let cols = widest + ui.tokens.str_width_with(l.action, .Unicode)
    let height = FD_LABEL_H + (lines.len() - 1u64).to_f32() * 18.0
    let guess: f32 = cols.to_f32() * FD_LABEL_TEXT * 0.62 + 64.0
    let x = ch_clamp_f32(l.x, 0.0, std.f32.max(m.win_w, 0.0))
    let y = ch_clamp_f32(l.y, 0.0, std.f32.max(m.win_h, 0.0))
    let below = y + 18.0 + height + 4.0 <= m.win_h
    let top = if below { y + 18.0 } else { std.f32.max(y - height - 8.0, 0.0) }
    let flip = x + 14.0 + guess > m.win_w && x > m.win_w * 0.5
    let frame = if flip {
        ui.Box { w: .Fixed { pt: std.f32.max(x - 8.0, 1.0) }, h: .Fill, justify: .End, pad: ui.Insets { left: 0.0, top, right: 0.0, bottom: 0.0 } }
    } else {
        ui.Box { w: .Fill, h: .Fill, pad: ui.Insets { left: x + 14.0, top, right: 0.0, bottom: 0.0 } }
    }
    let tone = if l.action == "Copy" { ch_tone_ink(pal, .Success) } else { ch_tone_ink(pal, .Info) }
    let icon_ink = if pal.is_dark { ui.Color.from_rgb(l.color, 1.0) } else { ui.Color.over_srgb(ui.Color.from_rgb(l.color, 1.0), shade(1.0), 0.35) }
    v.row("bt_file_drag", frame) { mut v =>
        v.decorative()
        v.row("chip", ui.Box {
            w: .Hug, h: .Fixed { pt: height }, gap: 7.0, align: .Center, pad: ui.Insets.xy(10.0, 0.0),
            style: v.style(ui.Style {
                overlay: true, blocks_input: false, corners: .Squircle, radius: 8.0,
                bg: .Some(ch_tone(pal, 0x2C2F38, 0xFFFFFF)),
                border: .Some(tone.with_alpha(0.7)), border_w: 1.0,
                shadow_blur: 14.0, shadow_dy: 4.0, shadow_alpha: if pal.is_dark { 0.45 } else { 0.2 },
            }),
        }) { mut v =>
            if l.icon.len() > 0u64 {
                v.text("icon", l.icon, v.style(ui.Style { color: .Some(icon_ink), font: ui.Font.sized(15.0, face) }))
            }
            v.col("names", ui.Box { w: .Hug, h: .Hug, gap: 2.0 }) { mut v =>
                for i in 0..lines.len() {
                    v.text("name${i}", lines[i], ch_text_style(mut v, if i == 5u64 { tone } else { ch_ink(pal) }, FD_LABEL_TEXT, face))
                }
            }
            if l.action.len() > 0u64 {
                v.text("action", l.action, ch_text_style(mut v, tone, 11.5, ui.FACE_MEDIUM))
            }
        }
    }
}

/// A split, or with `close` the closing of `pane`, requested from the `files` toolbar.
/// Spawning needs services that output handling lacks, so `bt_drain_win_msgs` carries it out.
priv struct FileSplit {
    shell: bool = false,
    pane: Option<PaneId> = .None,
    down: bool = false,
    close: bool = false,
    cwd: str = "",
    /// Launch settings for a split inside SSH files mode.
    cmd: str = "",
    ssh: SshPane = SshPane {},
}

/// Stands in for a command: start the usual shell and have `.zshrc` open `files`.
priv const FD_SPLIT_CMD: str = "\x01next-files-split"

priv fn fd_run_split(mut app: BtApp, win_id: u64, mux: view BtMux, now_ns: u64) needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.sys.Env, std.sys.Fs, std.sys.Process, std.Log, std.sys.Net, std.sys.Poll, std.sys.Clock, std.sys.Random, std.sys.TlsRoots, http.HostLookup } {
    ssh_run(mut app, win_id, mux, now_ns)
    let .Some(wi) = bt_find_win_idx(app.wins.view_of(), win_id) else { return }
    let .Some(pane) = app.wins[wi].file_split.pane else { return }
    if app.wins[wi].file_split.close {
        app.wins[wi].file_split = FileSplit {}
        if ly_active_pane(app.wins[wi].model.ws) != .Some(pane) { return }
        let active = app.wins[wi].model.ws.active
        if ly_pane_count(app.wins[wi].model.ws.tabs[active]) > 1u64 {
            // The close button skips the confirmation that the shortcut may ask for.
            bt_close_pane_force(mut app, win_id, pane, mux, now_ns)
        } else {
            // Closing the only pane would close the tab, so leave `files` for its shell.
            fd_send(mut app, wi, pane, "quit", mux)
        }
        return
    }
    if ly_active_pane(app.wins[wi].model.ws) == .Some(pane) {
        let dir = if app.wins[wi].file_split.down { SplitDir.Vertical } else { SplitDir.Horizontal }
        bt_exec_split(mut app, win_id, dir, mux, now_ns)
    }
    if bt_find_win_idx(app.wins.view_of(), win_id) is .Some(w2) { app.wins[w2].file_split = FileSplit {} }
}

priv fn fd_split_cwd(win: BtWin, usual: str) -> str {
    if win.file_split.pane is .Some(_) { win.file_split.cwd.clone() } else { usual.clone() }
}

priv fn fd_split_cmd(win: BtWin) -> str {
    if win.file_split.shell { return "" }
    if win.file_split.cmd.len() > 0u64 { return win.file_split.cmd.clone() }
    if win.file_split.pane is .Some(_) { FD_SPLIT_CMD } else { "" }
}

// ---- SSH files mode ----
//
// The `ssh` wrapper and its remote helpers send `OSC 3008 ; start=next-ssh ; op=... ; token=... ST`.
// Files mode puts a group of `files` panes where the SSH pane was. Whichever side
// is hidden stays alive outside the layout.

priv const SSH_CONTEXT: str = "next-ssh"
priv const SSH_FILES_CMD: str = "\x01next-ssh-files;"
priv const SSH_FILES_RUN: str = "PATH=\"$$TERMINAL_ROOT/.blood/bin:$$PATH\"; export PATH; exec \"$$TERMINAL_ROOT/.blood/bin/files\" \"$$PWD\""
priv const SSH_BUTTON_W: f32 = 84.0
priv const SSH_WANT_NONE: u8 = 0u8
priv const SSH_WANT_SHOW: u8 = 1u8
priv const SSH_WANT_HIDE: u8 = 2u8
priv const SSH_WANT_END: u8 = 3u8

/// Which machine a pane shows. An empty `id` is this machine.
priv struct SshPane {
    id: str = "",
    host: str = "",
    dest: str = "",
    /// This pane is the SSH terminal itself.
    term: bool = false,
    /// This pane belongs to a session's files mode.
    grouped: bool = false,
    /// `files` registered and has not yet heard about the session.
    fresh: bool = false,
    /// The destination shown in the tab heading while the session lasts.
    label: str = "",
    /// Set while a login without files mode holds the label.
    label_id: str = "",
}

priv struct SshGroup {
    term: PaneId,
    id: str,
    host: str,
    dest: str,
    local_cwd: str,
    /// Hex paths: the shell's folder, and the one seen on the last visit.
    cwd: str = "",
    seen: str = "",
    idle: bool = false,
    /// The trigger was sent and the helper has not answered.
    asked: bool = false,
    /// The helper is waiting for an answer.
    waiting: bool = false,
    /// The helper leaves the shell at its prompt and takes a folder on request.
    free: bool = false,
    shown: bool = false,
    members: Vec<PaneId> = [],
    remote: Option<PaneId> = .None,
    /// Layout of the hidden files panes, rooted at 0.
    saved: Vec<LyNode> = [],
    focus: Option<PaneId> = .None,
    want: u8 = 0u8,
    /// Hex folder to open on the next visit.
    open: str = "",
    /// Hex folder to `cd` to on return.
    go: str = "",
    /// Message for the remote view once it is ready.
    pending: str = "",
}

priv fn ssh_has(list: Vec<PaneId>, p: PaneId) -> bool {
    for q in list {
        if q == p { return true }
    }
    false
}

priv fn ssh_group_of(win: BtWin, p: PaneId) -> Option<u64> {
    for g in 0..win.ssh_groups.len() {
        if win.ssh_groups[g].term == p || ssh_has(win.ssh_groups[g].members, p) { return .Some(g) }
    }
    .None
}

priv fn ssh_can_cd(grp: SshGroup) -> bool { grp.waiting || grp.asked || (grp.free && grp.idle) }

priv fn ssh_bit(b: bool) -> str { if b { "1" } else { "0" } }

// ---- top bar and shortcut ----

/// The tab heading for a pane in an SSH session, or empty for a local pane.
priv fn ssh_tab_label(p: SshPane) -> str {
    let dest = ch_sanitize_title(p.label)
    let name = if dest.starts_with("ssh://") { dest[6u64..dest.len()].clone() } else { dest }
    ch_truncate_utf8(name, CH_TAB_LABEL_CHARS)
}

/// 0 hides the button, 1 offers files mode, 2 offers the terminal.
priv fn ssh_bar_mode(m: BtWinModel) -> u8 {
    let .Some(p) = ly_active_pane(m.ws) else { return 0u8 }
    let .Some(pi) = bt_find_pane_idx(m.panes.view_of(), p) else { return 0u8 }
    if m.panes[pi].ssh.term { return 1u8 }
    if m.panes[pi].ssh.grouped { 2u8 } else { 0u8 }
}

priv fn ssh_button_room(m: BtWinModel) -> f32 {
    if ssh_bar_mode(m) == 0u8 { 0.0 } else { SSH_BUTTON_W + 2.0 * ACTION_INSET_PT }
}

priv fn ssh_draw_button(mut v: ui.View<BtMsg>, pal: ChPalette, mode: u8, size: f32, ground: ui.Color) {
    if mode == 0u8 { return }
    let label = if mode == 1u8 { "Files" } else { "Terminal" }
    v.button_box("ssh_files", label, .Fixed { pt: SSH_BUTTON_W }, .Fixed { pt: size }, v.style(ui.Style {
        corners: .Capsule, pad: ui.Insets.zero(), color: .Some(ch_ink(pal)),
        font: ui.Font.aligned(12.5, ui.FACE_MEDIUM, .Center), text_trim: .Cap,
        ..press_fills(pal, ground, .Idle)
    }), .ToggleSshFiles)
}

/// Cmd+E on macOS, Ctrl+Shift+B elsewhere, while an SSH session or its files are focused.
priv fn ssh_toggle_key(app: BtApp, wi: u64, ev: ui.engine.HostEvent) -> bool {
    if ev.kind != ui.engine.EV_KEY || app.wins[wi].ssh_groups.len() == 0u64 { return false }
    let mods = ui.terminal.mods_from_host_for(ev.mods, app.platform)
    if mods.alt { return false }
    let hit = match app.platform {
        .MacOs => (ev.a == 101i32 || ev.a == 69i32) && mods.super_key && !mods.shift && !mods.ctrl,
        .Other => (ev.a == 98i32 || ev.a == 66i32) && mods.ctrl && mods.shift && !mods.super_key,
    }
    if !hit { return false }
    let .Some(p) = ly_active_pane(app.wins[wi].model.ws) else { return false }
    ssh_group_of(app.wins[wi], p) is .Some(_)
}

// ---- signals ----

priv fn ssh_path(ctx: vt.ContextSignal, key: str) -> str {
    let hex = fd_field(ctx, key)
    if fd_is_hex(hex) && hex.starts_with("2f") { hex } else { "" }
}

priv fn ssh_write(mut app: BtApp, wi: u64, pane: PaneId, text: str, mux: view BtMux) needs { pty.PtySys, std.os.Libc, std.Log } {
    let .Some(pi) = bt_find_pane_idx(app.wins[wi].model.panes.view_of(), pane) else { return }
    let out = std.bytes.Bytes.new()
    out.push_str(text)
    let mux_id = app.wins[wi].model.panes[pi].mux_id
    bt_send_pty_bytes(mut app, mux_id, move out, mux)
}

/// Lets a waiting helper return to its prompt.
priv fn ssh_release(mut app: BtApp, wi: u64, g: u64, go: str, mux: view BtMux) needs { pty.PtySys, std.os.Libc, std.Log } {
    let term = app.wins[wi].ssh_groups[g].term
    if app.wins[wi].ssh_groups[g].free {
        if go.len() == 0u64 || !app.wins[wi].ssh_groups[g].idle { return }
        let .Some(pi) = bt_find_pane_idx(app.wins[wi].model.panes.view_of(), term) else { return }
        if app.wins[wi].model.panes[pi].state.term.is_alt_screen() { return }
        app.wins[wi].ssh_groups[g].seen = go.clone()
        ssh_write(mut app, wi, term, "\x1b[9998~${go};", mux)
        return
    }
    if !app.wins[wi].ssh_groups[g].waiting { return }
    app.wins[wi].ssh_groups[g].waiting = false
    if go.len() > 0u64 { app.wins[wi].ssh_groups[g].seen = go.clone() }
    // A newline ends the line even when the terminal is in raw mode.
    let line = "next-ssh:${app.wins[wi].ssh_groups[g].id}:${go}\n"
    ssh_write(mut app, wi, term, line, mux)
}

priv fn ssh_tell(mut app: BtApp, wi: u64, g: u64, mux: view BtMux) needs { pty.PtySys, std.os.Libc, std.Log } {
    let msg = "cancd;${ssh_bit(ssh_can_cd(app.wins[wi].ssh_groups[g]))}"
    let members = app.wins[wi].ssh_groups[g].members.clone()
    for p in members { fd_send(mut app, wi, p, msg, mux) }
}

priv fn ssh_on_signal(mut app: BtApp, wi: u64, pi: u64, pane: PaneId, ctx: vt.ContextSignal, mux: view BtMux) needs { pty.PtySys, std.os.Libc, std.Log } {
    if app.wins[wi].model.panes[pi].is_remote { return }
    let op = fd_field(ctx, "op")
    let token = fd_field(ctx, "token")
    if !fd_is_hex(token) || token.len() < 8u64 || token.len() > 64u64 { return }
    if op == "label" || op == "unlabel" {
        // A login passed straight to `ssh` only names the tab.
        if (ssh_group_of(app.wins[wi], pane) is .Some(_)) || app.wins[wi].model.panes[pi].ssh.grouped { return }
        let held = app.wins[wi].model.panes[pi].ssh.label_id.clone()
        if op == "label" && held.len() == 0u64 {
            app.wins[wi].model.panes[pi].ssh.label = fd_decode(fd_field(ctx, "dest"))
            app.wins[wi].model.panes[pi].ssh.label_id = token
            app.wins[wi].model.ssh_titled = true
            app.wins[wi].model.dirty = true
        } else if op == "unlabel" && held == token {
            app.wins[wi].model.panes[pi].ssh = SshPane {}
            app.wins[wi].model.ssh_titled = true
            app.wins[wi].model.dirty = true
        }
        return
    }
    if op == "start" {
        // One session per pane: a nested login cannot take over.
        if (ssh_group_of(app.wins[wi], pane) is .Some(_)) || app.wins[wi].model.panes[pi].ssh.grouped { return }
        if app.wins[wi].model.panes[pi].ssh.label_id.len() > 0u64 { return }
        for other in app.wins[wi].ssh_groups {
            if other.id == token { return }
        }
        let host = fd_decode(fd_field(ctx, "host"))
        let dest = fd_decode(fd_field(ctx, "dest"))
        if host.len() == 0u64 || dest.len() == 0u64 { return }
        let cwd = ssh_path(ctx, "cwd")
        app.wins[wi].ssh_groups.push(SshGroup { term: pane, id: token.clone(), host: host.clone(), dest: dest.clone(), local_cwd: fd_decode(cwd) })
        app.wins[wi].model.panes[pi].ssh = SshPane { id: token, host, dest: dest.clone(), term: true, label: dest }
        app.wins[wi].model.panes[pi].files_token = ""
        app.wins[wi].model.ssh_titled = true
        app.wins[wi].model.dirty = true
        return
    }
    let .Some(g) = ssh_group_of(app.wins[wi], pane) else { return }
    if app.wins[wi].ssh_groups[g].term != pane || app.wins[wi].ssh_groups[g].id != token { return }
    if app.wins[wi].ssh_groups[g].want == SSH_WANT_END { return }
    let path = ssh_path(ctx, "path")
    match op {
        "end" => app.wins[wi].ssh_groups[g].want = SSH_WANT_END,
        "idle" => {
            app.wins[wi].ssh_groups[g].cwd = path
            app.wins[wi].ssh_groups[g].idle = true
            if app.wins[wi].ssh_groups[g].want == SSH_WANT_NONE { app.wins[wi].ssh_groups[g].go = "" }
            app.wins[wi].ssh_groups[g].asked = false
            app.wins[wi].ssh_groups[g].waiting = false
        },
        "busy" => {
            app.wins[wi].ssh_groups[g].idle = false
            app.wins[wi].ssh_groups[g].waiting = false
        },
        "ready" => {
            if path.len() > 0u64 { app.wins[wi].ssh_groups[g].cwd = path }
            app.wins[wi].ssh_groups[g].free = true
            app.wins[wi].ssh_groups[g].idle = true
            app.wins[wi].ssh_groups[g].asked = false
            app.wins[wi].ssh_groups[g].waiting = false
            if app.wins[wi].ssh_groups[g].shown {
                ssh_tell(mut app, wi, g, mux)
            } else {
                let go = app.wins[wi].ssh_groups[g].go.clone()
                app.wins[wi].ssh_groups[g].go = ""
                ssh_release(mut app, wi, g, go, mux)
            }
        },
        "browse" => {
            app.wins[wi].ssh_groups[g].free = true
            app.wins[wi].ssh_groups[g].idle = true
            app.wins[wi].ssh_groups[g].asked = false
            app.wins[wi].ssh_groups[g].waiting = false
            app.wins[wi].ssh_groups[g].open = path
            app.wins[wi].ssh_groups[g].want = SSH_WANT_SHOW
        },
        "wait" => {
            app.wins[wi].ssh_groups[g].free = false
            if path.len() > 0u64 { app.wins[wi].ssh_groups[g].cwd = path }
            app.wins[wi].ssh_groups[g].idle = false
            app.wins[wi].ssh_groups[g].asked = false
            app.wins[wi].ssh_groups[g].waiting = true
            if app.wins[wi].ssh_groups[g].shown {
                ssh_tell(mut app, wi, g, mux)
            } else {
                // The user already went back.
                let go = app.wins[wi].ssh_groups[g].go.clone()
                app.wins[wi].ssh_groups[g].go = ""
                ssh_release(mut app, wi, g, go, mux)
            }
        },
        "open" => {
            app.wins[wi].ssh_groups[g].free = false
            app.wins[wi].ssh_groups[g].idle = false
            app.wins[wi].ssh_groups[g].asked = false
            app.wins[wi].ssh_groups[g].waiting = true
            app.wins[wi].ssh_groups[g].open = path
            app.wins[wi].ssh_groups[g].want = SSH_WANT_SHOW
        },
        _ => (),
    }
}

/// Submitting a line makes the prompt busy before the helper can say so.
priv fn ssh_note_input(mut win: BtWin, pane: PaneId, bytes: [u8]) {
    for g in 0..win.ssh_groups.len() {
        if win.ssh_groups[g].term != pane { continue }
        for b in bytes {
            if b == 13u8 || b == 10u8 { win.ssh_groups[g].idle = false }
            if b == 3u8 {
                win.ssh_groups[g].asked = false
                win.ssh_groups[g].waiting = false
            }
        }
    }
}

// ---- layout ----

priv fn ssh_only(nodes: Vec<LyNode>, at: u64, members: Vec<PaneId>) -> bool {
    match nodes[at] {
        .Leaf(p) => ssh_has(members, p),
        .Split { first, second, .. } => ssh_only(nodes, first, members) && ssh_only(nodes, second, members),
    }
}

/// Copies the subtree at `from` into `out` and returns the copy's index.
priv fn ssh_graft(src: Vec<LyNode>, from: u64, mut out: Vec<LyNode>) -> u64 {
    let at = out.len()
    out.push(src[from])
    ssh_fill(src, from, mut out, at)
    at
}

priv fn ssh_fill(src: Vec<LyNode>, from: u64, mut out: Vec<LyNode>, at: u64) {
    match src[from] {
        .Leaf(p) => out[at] = LyNode.Leaf { pane: p },
        .Split { id, dir, ratio, first, second } => {
            let a = ssh_graft(src, first, mut out)
            let b = ssh_graft(src, second, mut out)
            out[at] = LyNode.Split { id, dir, ratio, first: a, second: b }
        },
    }
}

/// Puts the group's layout in place of its terminal pane.
priv fn ssh_insert(mut ws: LyWorkspace, grp: SshGroup) -> bool {
    if grp.saved.len() == 0u64 { return false }
    let .Some(found) = ly_find_pane(ws, grp.term) else { return false }
    let t = found.tab_idx
    ssh_fill(grp.saved, 0u64, mut ws.tabs[t].nodes, found.loc.node_idx)
    let .Some(first) = ly_first_leaf(grp.saved.view_of(), 0u64) else { return false }
    let focus = match grp.focus {
        .Some(f) => if ssh_has(grp.members, f) { f } else { first },
        .None => first,
    }
    if ws.tabs[t].focused == grp.term { ws.tabs[t].focused = focus }
    ws.tabs[t].zoomed = .None
    true
}

/// Takes the group's layout out and puts its terminal pane back.
priv fn ssh_extract(mut ws: LyWorkspace, mut grp: SshGroup) {
    for m in grp.members {
        let .Some(found) = ly_find_pane(ws, m) else { continue }
        let t = found.tab_idx
        let at = ssh_top(ws.tabs[t].nodes, ws.tabs[t].root, m, grp.members)
        let saved: Vec<LyNode> = []
        let _ = ssh_graft(ws.tabs[t].nodes, at, mut saved)
        grp.saved = saved
        ws.tabs[t].nodes[at] = LyNode.Leaf { pane: grp.term }
        let root = ws.tabs[t].root
        ly_compact_tab(mut ws.tabs[t], root)
        if ssh_has(grp.members, ws.tabs[t].focused) {
            grp.focus = .Some(ws.tabs[t].focused)
            ws.tabs[t].focused = grp.term
        }
        if ws.tabs[t].zoomed is .Some(z) && ssh_has(grp.members, z) { ws.tabs[t].zoomed = .None }
        return
    }
}

priv fn ssh_holds(nodes: Vec<LyNode>, at: u64, p: PaneId) -> bool {
    match nodes[at] {
        .Leaf(q) => q == p,
        .Split { first, second, .. } => ssh_holds(nodes, first, p) || ssh_holds(nodes, second, p),
    }
}

/// The highest subtree holding `p` and only group members.
priv fn ssh_top(nodes: Vec<LyNode>, at: u64, p: PaneId, members: Vec<PaneId>) -> u64 {
    if ssh_only(nodes, at, members) { return at }
    match nodes[at] {
        .Leaf(_) => at,
        .Split { first, second, .. } => ssh_top(nodes, if ssh_holds(nodes, first, p) { first } else { second }, p, members),
    }
}

priv fn ssh_hide(mut app: BtApp, wi: u64, g: u64, go: str, mux: view BtMux) needs { pty.PtySys, std.os.Libc, std.Log } {
    if app.wins[wi].ssh_groups[g].shown {
        let grp = app.wins[wi].ssh_groups[g].clone()
        ssh_extract(mut app.wins[wi].model.ws, mut grp)
        grp.shown = false
        app.wins[wi].ssh_groups[g] = grp
        app.wins[wi].model.dirty = true
    }
    if app.wins[wi].ssh_groups[g].asked { app.wins[wi].ssh_groups[g].go = go.clone() }
    ssh_release(mut app, wi, g, go, mux)
}

// ---- launching ----

priv fn ssh_cmd(id: str, dir: str, can_cd: bool) -> str {
    "${SSH_FILES_CMD}${id};${dir};${ssh_bit(can_cd)}"
}

priv fn ssh_files_env(spec: str, mut env: Vec<(str, str)>) {
    let parts = spec.split(";")
    if parts.len() != 3u64 { return }
    env.push(("TERMINAL_FILES_PAIRED", "1"))
    env.push(("TERMINAL_FILES_REMOTE", parts[0].clone()))
    env.push(("TERMINAL_FILES_DIR", fd_decode(parts[1])))
    env.push(("TERMINAL_FILES_CANCD", parts[2].clone()))
}

priv fn ssh_member(grp: SshGroup, remote: bool) -> SshPane {
    if remote { SshPane { id: grp.id.clone(), host: grp.host.clone(), dest: grp.dest.clone(), grouped: true, label: grp.dest.clone() } } else { SshPane { grouped: true, label: grp.dest.clone() } }
}

priv fn ssh_plan_split(mut win: BtWin, pi: u64, path: str, local: bool) {
    let pane = win.model.panes[pi].id
    let .Some(g) = ssh_group_of(win, pane) else { return }
    let grp = win.ssh_groups[g].clone()
    let remote = !local && win.model.panes[pi].ssh.id.len() > 0u64
    win.file_split.cwd = grp.local_cwd.clone()
    win.file_split.cmd = if remote { ssh_cmd(grp.id, path, ssh_can_cd(grp)) } else { ssh_cmd("", "", false) }
    win.file_split.ssh = ssh_member(grp, remote)
}

/// Any split made inside files mode belongs to that group.
priv fn ssh_join_split(mut win: BtWin, from: Option<PaneId>, pane: PaneId) {
    let .Some(f) = from else { return }
    let .Some(g) = ssh_group_of(win, f) else { return }
    if win.ssh_groups[g].shown { win.ssh_groups[g].members.push(pane) }
}

priv fn ssh_tag_split(mut win: BtWin, pane: PaneId) {
    if ssh_group_of(win, pane) is .None { return }
    let .Some(pi) = bt_find_pane_idx(win.model.panes.view_of(), pane) else { return }
    win.model.panes[pi].ssh = win.file_split.ssh.clone()
    win.model.panes[pi].ssh.grouped = true
    if ssh_group_of(win, pane) is .Some(g) { win.model.panes[pi].ssh.label = win.ssh_groups[g].dest.clone() }
}

priv fn ssh_spawn(mut app: BtApp, win_id: u64, pane: PaneId, grp: SshGroup, remote: bool, dir: str, mux: view BtMux, now_ns: u64) -> bool needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.sys.Env, std.sys.Fs, std.sys.Process, std.Log, std.sys.Net, std.sys.Poll, std.sys.Clock, std.sys.Random, std.sys.TlsRoots, http.HostLookup } {
    let .Some(wi) = bt_find_win_idx(app.wins.view_of(), win_id) else { return false }
    let rect = bt_pane_rect_for(app.wins[wi].model, pane)
    let metrics = bt_measure_metrics(app.wins[wi].sh, app.cfg, app.wins[wi].reg_face, app.is_headless)
    let size = metrics.grid_for(rect.w, rect.h)
    let cmd = if remote { ssh_cmd(grp.id, dir, ssh_can_cd(grp)) } else { ssh_cmd("", "", false) }
    let cwd = if app.is_demo || (try std.sys.Fs.exists(grp.local_cwd)).ok() == .Some(true) { grp.local_cwd.clone() } else { "" }
    if !bt_spawn_pane(mut app, win_id, pane, size, cwd, cmd, true, mux, now_ns) { return false }
    let .Some(w2) = bt_find_win_idx(app.wins.view_of(), win_id) else { return false }
    if bt_find_pane_idx(app.wins[w2].model.panes.view_of(), pane) is .Some(pi) {
        app.wins[w2].model.panes[pi].ssh = ssh_member(grp, remote)
    }
    true
}

priv fn ssh_show(mut app: BtApp, win_id: u64, term: PaneId, mux: view BtMux, now_ns: u64) needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.sys.Env, std.sys.Fs, std.sys.Process, std.Log, std.sys.Net, std.sys.Poll, std.sys.Clock, std.sys.Random, std.sys.TlsRoots, http.HostLookup } {
    let .Some(wi) = bt_find_win_idx(app.wins.view_of(), win_id) else { return }
    let .Some(g) = ssh_group_of(app.wins[wi], term) else { return }
    if app.wins[wi].ssh_groups[g].shown { return }
    let .Some(ti) = bt_find_pane_idx(app.wins[wi].model.panes.view_of(), term) else { return }
    let .Some(found) = ly_find_pane(app.wins[wi].model.ws, term) else {
        ssh_release(mut app, wi, g, "", mux)
        return
    }
    let grp = app.wins[wi].ssh_groups[g].clone()
    let count = ly_pane_count(app.wins[wi].model.ws.tabs[found.tab_idx])
    let need = if grp.members.len() > 2u64 { grp.members.len() } else { 2u64 }
    if count + need > LY_MAX_PANES_PER_TAB + 1u64 {
        ssh_release(mut app, wi, g, "", mux)
        bt_set_toast(mut app, win_id, "Too many splits to open files mode", now_ns)
        return
    }
    // `files` at a free prompt already reported the folder.
    let reported = grp.free && grp.open.len() > 0u64
    if grp.idle && !grp.waiting && !reported && !app.wins[wi].model.panes[ti].state.term.is_alt_screen() {
        grp.idle = false
        grp.asked = true
        grp.go = ""
        ssh_write(mut app, wi, term, "\x1b[9999~", mux)
    }
    // Follow the shell only when it moved since the last visit.
    let dir = grp.open.clone()
    if dir.len() == 0u64 && grp.cwd != grp.seen { dir = grp.cwd.clone() }
    grp.open = ""
    grp.seen = grp.cwd.clone()

    let fresh = grp.members.len() == 0u64
    let left: Option<PaneId> = .None
    let right: Option<PaneId> = .None
    if fresh {
        let a = ly_alloc_pane(mut app.wins[wi].model.ws)
        let b = ly_alloc_pane(mut app.wins[wi].model.ws)
        let id = ly_alloc_split(mut app.wins[wi].model.ws)
        grp.saved = [LyNode.Split { id, dir: .Horizontal, ratio: LY_DEFAULT_RATIO, first: 1u64, second: 2u64 }, LyNode.Leaf { pane: a }, LyNode.Leaf { pane: b }]
        grp.members = [a, b]
        grp.remote = .Some(b)
        grp.focus = .Some(b)
        left = .Some(a)
        right = .Some(b)
    } else {
        if dir.len() > 0u64 { grp.focus = grp.remote }
        grp.pending = "show;${dir};${ssh_bit(ssh_can_cd(grp))}"
    }
    if !ssh_insert(mut app.wins[wi].model.ws, grp) { return }
    grp.saved = []
    grp.shown = true
    app.wins[wi].ssh_groups[g] = grp.clone()
    bt_clear_win_pointer_state(mut app.wins[wi])
    if left is .Some(a) && right is .Some(b) {
        let start = if dir.len() > 0u64 { dir.clone() } else { grp.cwd.clone() }
        if !ssh_spawn(mut app, win_id, a, grp, false, "", mux, now_ns) || !ssh_spawn(mut app, win_id, b, grp, true, start, mux, now_ns) {
            if bt_find_win_idx(app.wins.view_of(), win_id) is .Some(w2) {
                if ssh_group_of(app.wins[w2], term) is .Some(g2) {
                    ssh_hide(mut app, w2, g2, "", mux)
                    ssh_drop_members(mut app, w2, g2, mux)
                }
            }
            bt_set_toast(mut app, win_id, "Failed to open files mode", now_ns)
        }
    }
    bt_sync_window_layout(mut app, win_id, mux, now_ns, false)
}

priv fn ssh_toggle(mut app: BtApp, win_id: u64, mux: view BtMux, now_ns: u64) needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.sys.Env, std.sys.Fs, std.sys.Process, std.Log, std.sys.Net, std.sys.Poll, std.sys.Clock, std.sys.Random, std.sys.TlsRoots, http.HostLookup } {
    let .Some(wi) = bt_find_win_idx(app.wins.view_of(), win_id) else { return }
    let .Some(p) = ly_active_pane(app.wins[wi].model.ws) else { return }
    let .Some(g) = ssh_group_of(app.wins[wi], p) else { return }
    if app.wins[wi].ssh_groups[g].want == SSH_WANT_END { return }
    if app.wins[wi].ssh_groups[g].shown {
        bt_clear_win_pointer_state(mut app.wins[wi])
        ssh_hide(mut app, wi, g, "", mux)
        bt_sync_window_layout(mut app, win_id, mux, now_ns, false)
    } else {
        ssh_show(mut app, win_id, p, mux, now_ns)
    }
}

// ---- closing ----

priv fn ssh_kill(mut app: BtApp, wi: u64, pane: PaneId, mux: view BtMux) needs { ui.WindowHost, pty.PtySys, std.os.Libc } {
    let .Some(pi) = bt_find_pane_idx(app.wins[wi].model.panes.view_of(), pane) else { return }
    let .Some(entry) = app.wins[wi].model.panes.try_remove(pi) else { return }
    let BtPaneEntry { state, mux_id, .. } = move entry
    state.release_gpu_media(mut app.wins[wi].sh)
    if mux_id != 0u64 { bt_remove_pty(mut app, mux_id, mux) }
}

priv fn ssh_drop_members(mut app: BtApp, wi: u64, g: u64, mux: view BtMux) needs { ui.WindowHost, pty.PtySys, std.os.Libc } {
    let members = app.wins[wi].ssh_groups[g].members.clone()
    app.wins[wi].ssh_groups[g].members = []
    app.wins[wi].ssh_groups[g].saved = []
    app.wins[wi].ssh_groups[g].remote = .None
    app.wins[wi].ssh_groups[g].focus = .None
    app.wins[wi].ssh_groups[g].pending = ""
    for m in members { ssh_kill(mut app, wi, m, mux) }
}

priv fn ssh_end(mut app: BtApp, wi: u64, g: u64, mux: view BtMux) needs { ui.WindowHost, pty.PtySys, std.os.Libc, std.Log } {
    app.wins[wi].ssh_groups[g].waiting = false
    ssh_hide(mut app, wi, g, "", mux)
    ssh_drop_members(mut app, wi, g, mux)
    let term = app.wins[wi].ssh_groups[g].term
    let _ = app.wins[wi].ssh_groups.try_remove(g)
    if bt_find_pane_idx(app.wins[wi].model.panes.view_of(), term) is .Some(pi) {
        app.wins[wi].model.panes[pi].ssh = SshPane {}
    }
    app.wins[wi].model.dirty = true
}

/// Removes one member from a group and from its saved layout.
priv fn ssh_forget(mut grp: SshGroup, pane: PaneId) {
    let kept: Vec<PaneId> = []
    for m in grp.members {
        if m != pane { kept.push(m) }
    }
    grp.members = kept
    if grp.remote == .Some(pane) { grp.remote = .None }
    if grp.focus == .Some(pane) { grp.focus = .None }
    if grp.members.len() == 0u64 {
        grp.saved = []
        grp.pending = ""
        return
    }
    if grp.saved.len() > 0u64 {
        let (ws, _unused) = ly_workspace_new()
        ws.tabs[0u64].nodes = grp.saved.clone()
        ws.tabs[0u64].root = 0u64
        ws.tabs[0u64].focused = grp.members[0u64]
        let _ = ly_close_pane(mut ws, pane)
        if ws.tabs.len() > 0u64 { grp.saved = ws.tabs[0u64].nodes.clone() }
    }
}

/// Asking to close a pane or tab that shows files mode returns to the terminal,
/// so the SSH session behind it stays connected.
priv fn ssh_close_back(mut app: BtApp, win_id: u64, wi: u64, pane: PaneId, mux: view BtMux, now_ns: u64) -> bool needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.Log } {
    let .Some(g) = ssh_group_of(app.wins[wi], pane) else { return false }
    if app.wins[wi].ssh_groups[g].term == pane || !app.wins[wi].ssh_groups[g].shown { return false }
    bt_clear_win_pointer_state(mut app.wins[wi])
    ssh_hide(mut app, wi, g, "", mux)
    bt_sync_window_layout(mut app, win_id, mux, now_ns, false)
    true
}

priv fn ssh_close_pane_back(mut app: BtApp, win_id: u64, wi: u64, pane: PaneId, mux: view BtMux, now_ns: u64) -> bool needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.Log } {
    // A view that already died is simply removed.
    if bt_find_pane_idx(app.wins[wi].model.panes.view_of(), pane) is .Some(pi) && app.wins[wi].model.panes[pi].exited_banner { return false }
    ssh_close_back(mut app, win_id, wi, pane, mux, now_ns)
}

priv fn ssh_close_tab_back(mut app: BtApp, win_id: u64, wi: u64, tab_idx: u64, mux: view BtMux, now_ns: u64) -> bool needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.Log } {
    let focused = app.wins[wi].model.ws.tabs[tab_idx].focused
    ssh_close_back(mut app, win_id, wi, focused, mux, now_ns)
}

priv fn ssh_before_close(mut app: BtApp, wi: u64, pane: PaneId, mux: view BtMux) needs { ui.WindowHost, pty.PtySys, std.os.Libc, std.Log } {
    let .Some(g) = ssh_group_of(app.wins[wi], pane) else { return }
    if app.wins[wi].ssh_groups[g].term == pane {
        ssh_end(mut app, wi, g, mux)
        return
    }
    // Closing the last files pane brings the terminal back.
    if app.wins[wi].ssh_groups[g].members.len() <= 1u64 { ssh_hide(mut app, wi, g, "", mux) }
    ssh_forget(mut app.wins[wi].ssh_groups[g], pane)
}

/// Adds the hidden panes of sessions in a closing tab.
priv fn ssh_close_hidden(mut win: BtWin, mut panes: Vec<PaneId>) {
    let g = win.ssh_groups.len()
    while g > 0u64 {
        g -= 1u64
        let grp = win.ssh_groups[g].clone()
        let all = grp.members.clone()
        all.push(grp.term)
        let inside = false
        for p in all {
            if ssh_has(panes, p) { inside = true }
        }
        if !inside { continue }
        for p in all {
            if !ssh_has(panes, p) { panes.push(p) }
        }
        let _ = win.ssh_groups.try_remove(g)
    }
}

priv fn ssh_on_exit(mut app: BtApp, win_id: u64, pane: PaneId, mux: view BtMux) needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.Log } {
    let .Some(wi) = bt_find_win_idx(app.wins.view_of(), win_id) else { return }
    let .Some(g) = ssh_group_of(app.wins[wi], pane) else { return }
    if app.wins[wi].ssh_groups[g].term == pane {
        ssh_end(mut app, wi, g, mux)
        bt_sync_window_layout(mut app, win_id, mux, 0u64, false)
    } else if !app.wins[wi].ssh_groups[g].shown {
        ssh_forget(mut app.wins[wi].ssh_groups[g], pane)
        ssh_kill(mut app, wi, pane, mux)
    }
}

/// Carries out requests left by signals.
priv fn ssh_run(mut app: BtApp, win_id: u64, mux: view BtMux, now_ns: u64) needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.sys.Env, std.sys.Fs, std.sys.Process, std.Log, std.sys.Net, std.sys.Poll, std.sys.Clock, std.sys.Random, std.sys.TlsRoots, http.HostLookup } {
    let .Some(w0) = bt_find_win_idx(app.wins.view_of(), win_id) else { return }
    if app.wins[w0].model.ssh_titled {
        app.wins[w0].model.ssh_titled = false
        bt_sync_native_title(mut app.wins[w0])
    }
    if app.wins[w0].ssh_groups.len() == 0u64 && !app.wins[w0].model.ssh_bar { return }
    let terms: Vec<PaneId> = []
    for grp in app.wins[w0].ssh_groups { terms.push(grp.term) }
    for term in terms {
        let .Some(wi) = bt_find_win_idx(app.wins.view_of(), win_id) else { return }
        let .Some(g) = ssh_group_of(app.wins[wi], term) else { continue }
        let want = app.wins[wi].ssh_groups[g].want
        app.wins[wi].ssh_groups[g].want = SSH_WANT_NONE
        if want == SSH_WANT_END {
            ssh_end(mut app, wi, g, mux)
            bt_sync_window_layout(mut app, win_id, mux, now_ns, false)
            continue
        }
        if want == SSH_WANT_HIDE {
            let go = app.wins[wi].ssh_groups[g].go.clone()
            app.wins[wi].ssh_groups[g].go = ""
            bt_clear_win_pointer_state(mut app.wins[wi])
            ssh_hide(mut app, wi, g, go, mux)
            bt_sync_window_layout(mut app, win_id, mux, now_ns, false)
        } else if want == SSH_WANT_SHOW {
            if app.wins[wi].ssh_groups[g].shown {
                ssh_tell(mut app, wi, g, mux)
            } else {
                ssh_show(mut app, win_id, term, mux, now_ns)
            }
        }
        let .Some(w2) = bt_find_win_idx(app.wins.view_of(), win_id) else { return }
        let .Some(g2) = ssh_group_of(app.wins[w2], term) else { continue }
        // Forget members whose split failed to start.
        let members = app.wins[w2].ssh_groups[g2].members.clone()
        for m in members {
            let .Some(pi) = bt_find_pane_idx(app.wins[w2].model.panes.view_of(), m) else {
                ssh_forget(mut app.wins[w2].ssh_groups[g2], m)
                continue
            }
            if !fd_ready(app.wins[w2].model.panes[pi]) { continue }
            let can = ssh_can_cd(app.wins[w2].ssh_groups[g2])
            if app.wins[w2].ssh_groups[g2].remote == .Some(m) && app.wins[w2].ssh_groups[g2].pending.len() > 0u64 {
                let msg = app.wins[w2].ssh_groups[g2].pending.clone()
                app.wins[w2].ssh_groups[g2].pending = ""
                fd_send(mut app, w2, m, "${msg[0..msg.len() - 1u64]}${ssh_bit(can)}", mux)
            } else if app.wins[w2].model.panes[pi].ssh.fresh {
                fd_send(mut app, w2, m, "cancd;${ssh_bit(can)}", mux)
            }
            app.wins[w2].model.panes[pi].ssh.fresh = false
        }
    }
    // Windows without a title bar get one while a session is open.
    if bt_find_win_idx(app.wins.view_of(), win_id) is .Some(wi) {
        let bar = app.wins[wi].ssh_groups.len() > 0u64
        if bar != app.wins[wi].model.ssh_bar {
            app.wins[wi].model.ssh_bar = bar
            bt_sync_window_layout(mut app, win_id, mux, now_ns, false)
        }
    }
}

// ---- drags between machines ----

priv fn ssh_drag_copy(win: BtWin, over: Option<PaneId>, asked: bool) -> bool {
    if asked { return true }
    let .Some(o) = over else { return false }
    let .Some(pi) = bt_find_pane_idx(win.model.panes.view_of(), o) else { return false }
    win.model.panes[pi].ssh.host != win.file_drag.from.host
}

priv fn ssh_payload(kind: str, row: u64, copy: bool, d: FileDrag) -> str {
    let msg = fd_payload(kind, row, copy, d.path)
    if d.from.id.len() > 0u64 { "${msg};${d.from.id}" } else { msg }
}

priv fn ssh_accepts_path(win: BtWin, pi: u64, from: SshPane) -> bool {
    let p = win.model.panes[pi]
    if !p.ssh.term { return fd_accepts_path(p) }
    if from.id.len() == 0u64 { return false }
    let .Some(g) = ssh_group_of(win, p.id) else { return false }
    win.ssh_groups[g].idle && !p.state.term.is_alt_screen()
}

priv fn ssh_drop_text(from: SshPane, to: SshPane, path: str) -> str {
    if from.host == to.host { path.clone() } else { "${from.dest}:${path}" }
}

// ---- tests ----

priv fn fdt_signal(mut app: BtApp, pi: u64, text: str, mux: view BtMux) needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.Log } {
    let actions: Vec<ui.terminal.PaneAction> = Vec.new<ui.terminal.PaneAction>()
    app.wins[0u64].model.panes[pi].state.feed(text, 0u64, mut actions)
    let pane = app.wins[0u64].model.panes[pi].id
    bt_dispatch_pane_actions(mut app, 1u64, pane, mut actions, mux, 0u64, false, false)
}

priv fn fdt_ev(kind: u32, x: i32, y: i32) -> ui.engine.HostEvent {
    dmtm_host_event(kind, 0u32, x * 16i32, y * 16i32)
}

test "file drag messages are encoded and quoted safely" {
    assert fd_is_hex("2f61")
    assert !fd_is_hex("2f6")
    assert !fd_is_hex("zz")
    assert fd_decode("2f61") == "/a"
    assert fd_shell_quote("/tmp/a.txt") == "/tmp/a.txt "
    assert fd_shell_quote("/tmp/it's here") == "'/tmp/it'\\''s here' "
    assert fd_shell_quote("/tmp/a\nb") == ""
    assert fd_frame("ab", fd_payload("drop", 7u64, true, "2f")) == "\x1b[200~ab;drop;7;copy;2f\x1b[201~"
    assert fd_name("/tmp/notes.txt") == "notes.txt"
    assert fd_name("/") == "item"
    assert fd_names("/a\x00/b\x00/c\x00/d\x00/e\x00/f\x00/g\x00/h") == "a\nb\nc\nd\ne\n+3 more"
    assert fd_number("d5dae1") == 0xD5DAE1u32
    assert fd_number("") == 0u32
    assert fd_icon("0f0219") == std.text.from_scalar(0xF0219u32)
    assert fd_icon("000041") == ""
}

test "file drag crosses from one split to another" {
    provide {
        ui.WindowHost,
        pty.PtySys,
        std.os.Libc,
        std.sys.Env.Test,
        std.sys.Fs.Empty,
        std.sys.Process.Test,
        std.sys.Net.Live,
        std.sys.Poll.Test,
        std.sys.Random.Fixed,
        std.sys.TlsRoots.Empty,
        http.LiteralLookup,
        ui.desktop.Host.Memory,
        std.Log.Null,
        std.sys.Clock.Fixed,
    } {
        let mux: BtMux = BtMux.None
        defer bt_mux_release(move mux)
        let .Some(app) = dmtm_bt_app() else { assert false; return }
        defer bt_consume_app(move app)
        let p0: PaneId = app.wins[0u64].model.panes[0u64].id
        let p1: PaneId = app.wins[0u64].model.panes[1u64].id
        let ready = "\x1b[?1003h\x1b[?2004h\x1b]3008;start=next-files;op=ready;token=abcd\x1b\\"
        let start = "\x1b]3008;start=next-files;op=drag;path=2f61\x1b\\"
        fdt_signal(mut app, 0u64, ready, mux)
        fdt_signal(mut app, 1u64, ready, mux)
        assert app.wins[0u64].model.panes[0u64].files_token == "abcd"

        // No drag without a held button.
        fdt_signal(mut app, 0u64, start, mux)
        assert app.wins[0u64].file_drag.source is .None

        assert bt_handle_host_event(mut app, 1u64, fdt_ev(ui.engine.EV_DOWN, 100, 200), "", mux, 0u64)
        fdt_signal(mut app, 0u64, start, mux)
        assert app.wins[0u64].file_drag.source == .Some(p0)
        fdt_signal(mut app, 0u64, "\x1b]3008;start=next-files;op=drag-group;path=2f61002f62\x1b\\", mux)
        assert app.wins[0u64].file_drag.name == "a\nb"
        assert bt_handle_host_event(mut app, 1u64, fdt_ev(ui.engine.EV_MOVE, 650, 200), "", mux, 0u64)
        assert app.wins[0u64].file_drag.over == .Some(p1)
        fd_sync_label(mut app.wins[0u64])
        let label = app.wins[0u64].model.file_drag_label.clone()
        assert label.name == "a\nb" && label.action == "Move" && label.x == 650.0 && label.y == 200.0
        let scene = ui.Scene.open<BtMsg>(64u64, app.wins[0u64].model.win_w, app.wins[0u64].model.win_h)
        defer scene.close()
        let shell = ui.Window.headless(.Dark)
        let _ = scene.step_with(app.wins[0u64].model, mut shell, ui.OutlineText {}, bt_draw_window)
        let _ = bt_handle_host_event(mut app, 1u64, dmtm_host_event(ui.engine.EV_MODS, 4u32, 0i32, 0i32), "", mux, 0u64)
        assert fd_label(app.wins[0u64]).action == "Copy"
        let _ = bt_handle_host_event(mut app, 1u64, dmtm_host_event(ui.engine.EV_MODS, 0u32, 0i32, 0i32), "", mux, 0u64)
        assert fd_label(app.wins[0u64]).action == "Move"
        assert bt_handle_host_event(mut app, 1u64, fdt_ev(ui.engine.EV_MOVE, 100, 220), "", mux, 0u64)
        assert app.wins[0u64].file_drag.over is .None
        assert bt_handle_host_event(mut app, 1u64, fdt_ev(ui.engine.EV_UP, 650, 200), "", mux, 0u64)
        assert app.wins[0u64].file_drag.source is .None
        assert app.wins[0u64].pane_buttons_down == 0u8
        assert app.wins[0u64].model.panes[0u64].state.drag is ui.terminal.DragState.None
        assert ly_active_pane(app.wins[0u64].model.ws) == .Some(p1)
        fd_sync_label(mut app.wins[0u64])
        assert app.wins[0u64].model.file_drag_label.name == ""

        // Escape cancels.
        assert bt_handle_host_event(mut app, 1u64, fdt_ev(ui.engine.EV_DOWN, 650, 200), "", mux, 0u64)
        fdt_signal(mut app, 1u64, start, mux)
        assert app.wins[0u64].file_drag.source == .Some(p1)
        assert bt_handle_host_event(mut app, 1u64, dmtm_host_event(ui.engine.EV_KEY, 0u32, ui.engine.HOST_KEY_ESCAPE, 0i32), "", mux, 0u64)
        assert app.wins[0u64].file_drag.source is .None
    }
}

test "file drag toolbar split request opens a new split" {
    provide {
        ui.WindowHost,
        pty.PtySys,
        std.os.Libc,
        std.sys.Env.Test,
        std.sys.Fs.Empty,
        std.sys.Process.Test,
        std.sys.Net.Live,
        std.sys.Poll.Test,
        std.sys.Random.Fixed,
        std.sys.TlsRoots.Empty,
        http.LiteralLookup,
        ui.desktop.Host.Memory,
        std.Log.Null,
        std.sys.Clock.Fixed,
    } {
        let mux: BtMux = BtMux.None
        defer bt_mux_release(move mux)
        let .Some(app) = dmtm_bt_app() else { assert false; return }
        defer bt_consume_app(move app)
        app.is_demo = true
        let p0: PaneId = app.wins[0u64].model.panes[0u64].id
        let ask = "\x1b]3008;start=next-files;op=split;side=down;path=2f746d70\x1b\\"
        fdt_signal(mut app, 0u64, ask, mux)
        assert app.wins[0u64].file_split.pane is .None

        let ready = "\x1b[?1003h\x1b[?2004h\x1b]3008;start=next-files;op=ready;token=abcd\x1b\\"
        fdt_signal(mut app, 0u64, ready, mux)
        fdt_signal(mut app, 1u64, ready, mux)
        fdt_signal(mut app, 1u64, ask, mux)
        assert app.wins[0u64].file_split.pane is .None

        fdt_signal(mut app, 0u64, "\x1b]3008;start=next-files;op=split;side=right;shell=1;path=2f746d70\x1b\\", mux)
        assert fd_split_cwd(app.wins[0u64], "/x") == "/tmp"
        assert fd_split_cmd(app.wins[0u64]) == ""

        fdt_signal(mut app, 0u64, ask, mux)
        assert app.wins[0u64].file_split.pane == .Some(p0)
        assert app.wins[0u64].file_split.down
        assert fd_split_cwd(app.wins[0u64], "/x") == "/tmp"
        assert fd_split_cmd(app.wins[0u64]) == FD_SPLIT_CMD
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert app.wins[0u64].file_split.pane is .None
        assert fd_split_cmd(app.wins[0u64]) == ""
        assert app.wins[0u64].model.panes.len() == 3u64
        assert app.wins[0u64].model.panes[2u64].cwd == "/tmp"
        let .Some(p2) = ly_active_pane(app.wins[0u64].model.ws) else { assert false; return }
        assert p2 != p0
        let top = bt_pane_rect_for(app.wins[0u64].model, p0)
        let below = bt_pane_rect_for(app.wins[0u64].model, p2)
        assert below.x == top.x && below.y > top.y

        fdt_signal(mut app, 2u64, ready, mux)
        fdt_signal(mut app, 2u64, "\x1b]3008;start=next-files;op=split;side=right;path=2f746d70\x1b\\", mux)
        assert !app.wins[0u64].file_split.down
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert app.wins[0u64].model.panes.len() == 4u64
        let .Some(p3) = ly_active_pane(app.wins[0u64].model.ws) else { assert false; return }
        let left = bt_pane_rect_for(app.wins[0u64].model, p2)
        let right = bt_pane_rect_for(app.wins[0u64].model, p3)
        assert right.y == left.y && right.x > left.x
    }
}

test "file drag toolbar close button closes the split without asking" {
    provide {
        ui.WindowHost,
        pty.PtySys,
        std.os.Libc,
        std.sys.Env.Test,
        std.sys.Fs.Empty,
        std.sys.Process.Test,
        std.sys.Net.Live,
        std.sys.Poll.Test,
        std.sys.Random.Fixed,
        std.sys.TlsRoots.Empty,
        http.LiteralLookup,
        ui.desktop.Host.Memory,
        std.Log.Null,
        std.sys.Clock.Fixed,
    } {
        let mux: BtMux = BtMux.None
        defer bt_mux_release(move mux)
        let .Some(app) = dmtm_bt_app() else { assert false; return }
        defer bt_consume_app(move app)
        app.cfg.confirm_close = true
        app.wins[0u64].model.panes[0u64].running = true
        app.wins[0u64].model.panes[1u64].running = true
        let p0: PaneId = app.wins[0u64].model.panes[0u64].id
        let p1: PaneId = app.wins[0u64].model.panes[1u64].id
        let ready = "\x1b[?1003h\x1b[?2004h\x1b]3008;start=next-files;op=ready;token=abcd\x1b\\"
        let ask = "\x1b]3008;start=next-files;op=close\x1b\\"
        fdt_signal(mut app, 0u64, ask, mux)
        assert app.wins[0u64].file_split.pane is .None
        fdt_signal(mut app, 0u64, ready, mux)
        fdt_signal(mut app, 1u64, ready, mux)
        fdt_signal(mut app, 1u64, ask, mux)
        assert app.wins[0u64].file_split.pane is .None

        assert bt_handle_host_event(mut app, 1u64, fdt_ev(ui.engine.EV_DOWN, 100, 200), "", mux, 0u64)
        fdt_signal(mut app, 0u64, ask, mux)
        assert app.wins[0u64].file_split.pane == .Some(p0)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert app.wins[0u64].model.overlay is BtOverlay.None
        assert app.wins[0u64].model.panes.len() == 1u64
        assert ly_active_pane(app.wins[0u64].model.ws) == .Some(p1)
        assert app.wins[0u64].pane_buttons_down == 0u8
        let _ = bt_handle_host_event(mut app, 1u64, fdt_ev(ui.engine.EV_UP, 100, 200), "", mux, 0u64)

        // The last pane stays open.
        fdt_signal(mut app, 0u64, ask, mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert app.wins.len() == 1u64
        assert app.wins[0u64].file_split.pane is .None
        assert ly_active_pane(app.wins[0u64].model.ws) == .Some(p1)
    }
}

test "file drag cmd-click in files is handed over for external opening" {
    provide {
        ui.WindowHost,
        pty.PtySys,
        std.os.Libc,
        std.sys.Env.Test,
        std.sys.Fs.Empty,
        std.sys.Process.Test,
        std.sys.Net.Live,
        std.sys.Poll.Test,
        std.sys.Random.Fixed,
        std.sys.TlsRoots.Empty,
        http.LiteralLookup,
        ui.desktop.Host.Memory,
        std.Log.Null,
        std.sys.Clock.Fixed,
    } {
        let mux: BtMux = BtMux.None
        defer bt_mux_release(move mux)
        let .Some(app) = dmtm_bt_app() else { assert false; return }
        defer bt_consume_app(move app)
        app.platform = ui.terminal.HostPlatform.MacOs
        let p1: PaneId = app.wins[0u64].model.panes[1u64].id
        let down = dmtm_host_event(ui.engine.EV_DOWN, 1u32, 650i32 * 16i32, 300i32 * 16i32)
        let up = dmtm_host_event(ui.engine.EV_UP, 1u32, 650i32 * 16i32, 300i32 * 16i32)
        assert fd_ext_click(app, 0u64, down) is .None
        fdt_signal(mut app, 1u64, "\x1b[?1003h\x1b[?2004h\x1b]3008;start=next-files;op=ready;token=abcd\x1b\\", mux)
        assert fd_ext_click(app, 0u64, fdt_ev(ui.engine.EV_DOWN, 650, 300)) is .None
        let .Some((pane, msg)) = fd_ext_click(app, 0u64, down) else { assert false; return }
        assert pane == p1 && msg.starts_with("ext;")
        assert bt_handle_host_event(mut app, 1u64, down, "", mux, 0u64)
        assert ly_active_pane(app.wins[0u64].model.ws) == .Some(p1)
        assert app.wins[0u64].pane_buttons_down == 0u8
        let _ = bt_handle_host_event(mut app, 1u64, up, "", mux, 0u64)
        assert app.wins[0u64].chrome_buttons_down == 0u8
        let cmd_r = dmtm_host_event(ui.engine.EV_KEY, 1u32, 114i32, 0i32)
        assert fd_rename_key(app, 0u64, cmd_r) == .Some(p1)
        assert fd_rename_key(app, 0u64, dmtm_host_event(ui.engine.EV_KEY, 0u32, 114i32, 0i32)) is .None
        assert fd_rename_key(app, 0u64, dmtm_host_event(ui.engine.EV_KEY, 1u32, 116i32, 0i32)) is .None
        assert bt_handle_host_event(mut app, 1u64, cmd_r, "", mux, 0u64)
        assert bt_handle_host_event(mut app, 1u64, dmtm_host_event(ui.engine.EV_KEY, 1u32, 122i32, 0i32), "", mux, 0u64)
        let cmd_enter = dmtm_host_event(ui.engine.EV_KEY, 1u32, ui.engine.HOST_KEY_ENTER, 0i32)
        assert fd_ext_key(app, 0u64, cmd_enter) == .Some(p1)
        assert fd_ext_key(app, 0u64, dmtm_host_event(ui.engine.EV_KEY, 0u32, ui.engine.HOST_KEY_ENTER, 0i32)) is .None
        // Cmd+Shift+Enter stays with split zoom.
        assert fd_ext_key(app, 0u64, dmtm_host_event(ui.engine.EV_KEY, 3u32, ui.engine.HOST_KEY_ENTER, 0i32)) is .None
        assert bt_handle_host_event(mut app, 1u64, cmd_enter, "", mux, 0u64)
        let cmd_bs = dmtm_host_event(ui.engine.EV_KEY, 1u32, ui.engine.HOST_KEY_BACKSPACE, 0i32)
        let cmd_del = dmtm_host_event(ui.engine.EV_KEY, 1u32, ui.engine.HOST_KEY_DELETE, 0i32)
        assert fd_delete_key(app, 0u64, cmd_bs) == .Some((p1, "delete-back"))
        assert fd_delete_key(app, 0u64, cmd_del) == .Some((p1, "delete"))
        assert fd_delete_key(app, 0u64, dmtm_host_event(ui.engine.EV_KEY, 0u32, ui.engine.HOST_KEY_BACKSPACE, 0i32)) is .None
        assert fd_delete_key(app, 0u64, dmtm_host_event(ui.engine.EV_KEY, 0u32, ui.engine.HOST_KEY_DELETE, 0i32)) is .None
        assert bt_handle_host_event(mut app, 1u64, cmd_bs, "", mux, 0u64)
        assert bt_handle_host_event(mut app, 1u64, cmd_del, "", mux, 0u64)
        app.platform = ui.terminal.HostPlatform.Other
        assert fd_ext_key(app, 0u64, cmd_enter) is .None
        assert fd_delete_key(app, 0u64, cmd_bs) is .None
        assert fd_delete_key(app, 0u64, cmd_del) is .None
        assert fd_rename_key(app, 0u64, cmd_r) is .None
        assert fd_ext_click(app, 0u64, down) is .None
    }
}
priv fn ssht_sig(mut app: BtApp, pane: PaneId, body: str, mux: view BtMux) needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.Log } {
    let .Some(pi) = bt_find_pane_idx(app.wins[0u64].model.panes.view_of(), pane) else { return }
    fdt_signal(mut app, pi, "\x1b]3008;start=next-ssh;${body}\x1b\\", mux)
}

priv fn ssht_files(mut app: BtApp, pane: PaneId, body: str, mux: view BtMux) needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.Log } {
    let .Some(pi) = bt_find_pane_idx(app.wins[0u64].model.panes.view_of(), pane) else { return }
    fdt_signal(mut app, pi, "\x1b[?1003h\x1b[?2004h\x1b]3008;start=next-files;${body}\x1b\\", mux)
}

priv fn ssht_in_layout(app: BtApp, pane: PaneId) -> bool {
    ly_find_pane(app.wins[0u64].model.ws, pane) is .Some(_)
}

priv const SSHT_START: str = "op=start;token=aabbccdd;host=6f6e65;dest=6f6e65;cwd=2f746d70"

test "ssh files mode swaps panes and keeps hidden ones" {
    provide {
        ui.WindowHost,
        pty.PtySys,
        std.os.Libc,
        std.sys.Env.Test,
        std.sys.Fs.Empty,
        std.sys.Process.Test,
        std.sys.Net.Live,
        std.sys.Poll.Test,
        std.sys.Random.Fixed,
        std.sys.TlsRoots.Empty,
        http.LiteralLookup,
        ui.desktop.Host.Memory,
        std.Log.Null,
        std.sys.Clock.Fixed,
    } {
        let mux: BtMux = BtMux.None
        defer bt_mux_release(move mux)
        let .Some(app) = dmtm_bt_app() else { assert false; return }
        defer bt_consume_app(move app)
        app.is_demo = true
        let p0: PaneId = app.wins[0u64].model.panes[0u64].id
        let key = dmtm_host_event(ui.engine.EV_KEY, 1u32, 101i32, 0i32)
        assert !ssh_toggle_key(app, 0u64, key)
        assert ssh_bar_mode(app.wins[0u64].model) == 0u8
        ssht_sig(mut app, p0, SSHT_START, mux)
        assert ssh_bar_mode(app.wins[0u64].model) == 1u8
        assert ssh_toggle_key(app, 0u64, key)
        app.platform = ui.terminal.HostPlatform.Other
        assert ssh_toggle_key(app, 0u64, dmtm_host_event(ui.engine.EV_KEY, 3u32, 98i32, 0i32))
        app.platform = ui.terminal.HostPlatform.MacOs

        // Remote output cannot pose as `files` or use another token.
        ssht_files(mut app, p0, "op=ready;token=abcd", mux)
        assert app.wins[0u64].model.panes[0u64].files_token == ""
        fdt_signal(mut app, 0u64, "\x1b[?1003l", mux)
        ssht_sig(mut app, p0, "op=open;token=11223344;path=2f61", mux)
        assert app.wins[0u64].ssh_groups[0u64].want == SSH_WANT_NONE
        ssht_sig(mut app, p0, "op=idle;token=aabbccdd;path=2f61", mux)
        assert app.wins[0u64].ssh_groups[0u64].idle

        let before = bt_pane_rect_for(app.wins[0u64].model, p0)
        assert bt_handle_host_event(mut app, 1u64, key, "", mux, 0u64)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert app.wins[0u64].model.panes.len() == 4u64
        assert !ssht_in_layout(app, p0)
        let left = app.wins[0u64].ssh_groups[0u64].members[0u64]
        let right = app.wins[0u64].ssh_groups[0u64].members[1u64]
        let l = bt_pane_rect_for(app.wins[0u64].model, left)
        let r = bt_pane_rect_for(app.wins[0u64].model, right)
        assert l.x == before.x && r.x > l.x && r.x + r.w <= before.x + before.w + 0.5
        assert ly_active_pane(app.wins[0u64].model.ws) == .Some(right)
        assert ssh_bar_mode(app.wins[0u64].model) == 2u8
        assert app.wins[0u64].model.panes[2u64].ssh.id == "" && app.wins[0u64].model.panes[3u64].ssh.id == "aabbccdd"
        assert app.wins[0u64].ssh_groups[0u64].asked
        ssht_sig(mut app, p0, "op=wait;token=aabbccdd;path=2f61", mux)
        assert app.wins[0u64].ssh_groups[0u64].waiting
        let scene = ui.Scene.open<BtMsg>(64u64, 800.0, 600.0)
        defer scene.close()
        let shell = ui.Window.headless(.Dark)
        let _ = scene.step_with(app.wins[0u64].model, mut shell, ui.OutlineText {}, bt_draw_window)

        ssht_files(mut app, left, "op=ready;token=abcd", mux)
        ssht_files(mut app, right, "op=ready;token=abcd", mux)
        ssht_files(mut app, right, "op=back;path=2f62", mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert ssht_in_layout(app, p0) && !ssht_in_layout(app, right)
        assert app.wins[0u64].model.panes.len() == 4u64
        assert !app.wins[0u64].ssh_groups[0u64].waiting

        // The shell is where it was sent, so the view stays put.
        ssht_sig(mut app, p0, "op=idle;token=aabbccdd;path=2f62", mux)
        bt_handle_msg(mut app, 1u64, BtMsg.ToggleSshFiles, mux, 0u64)
        assert ssht_in_layout(app, right) && app.wins[0u64].model.panes.len() == 4u64
        ssht_files(mut app, right, "op=bye", mux)
        bt_handle_msg(mut app, 1u64, BtMsg.ToggleSshFiles, mux, 0u64)
        ssht_sig(mut app, p0, "op=wait;token=aabbccdd;path=2f62", mux)
        assert !app.wins[0u64].ssh_groups[0u64].waiting
        ssht_sig(mut app, p0, "op=idle;token=aabbccdd;path=2f63", mux)
        bt_handle_msg(mut app, 1u64, BtMsg.ToggleSshFiles, mux, 0u64)
        assert app.wins[0u64].ssh_groups[0u64].pending == "show;2f63;1"

        // A split joins the group; closing the last member returns to the terminal.
        ssht_files(mut app, right, "op=ready;token=abcd", mux)
        ssht_files(mut app, right, "op=split;side=down;path=2f63", mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert app.wins[0u64].ssh_groups[0u64].members.len() == 3u64
        let third = app.wins[0u64].ssh_groups[0u64].members[2u64]
        assert app.wins[0u64].model.panes[4u64].ssh.id == "aabbccdd" && app.wins[0u64].model.panes[4u64].cwd == "/tmp"
        bt_handle_msg(mut app, 1u64, BtMsg.ToggleSshFiles, mux, 0u64)
        bt_close_pane_force(mut app, 1u64, third, mux, 0u64)
        bt_handle_msg(mut app, 1u64, BtMsg.ToggleSshFiles, mux, 0u64)
        assert ly_pane_count(app.wins[0u64].model.ws.tabs[0u64]) == 3u64
        bt_close_pane_force(mut app, 1u64, left, mux, 0u64)
        assert !ssht_in_layout(app, p0)
        bt_close_pane_force(mut app, 1u64, right, mux, 0u64)
        assert ssht_in_layout(app, p0) && app.wins[0u64].model.panes.len() == 2u64
        assert ly_active_pane(app.wins[0u64].model.ws) == .Some(p0)
    }
}

test "ssh files mode cleans up when the session or tab ends" {
    provide {
        ui.WindowHost,
        pty.PtySys,
        std.os.Libc,
        std.sys.Env.Test,
        std.sys.Fs.Empty,
        std.sys.Process.Test,
        std.sys.Net.Live,
        std.sys.Poll.Test,
        std.sys.Random.Fixed,
        std.sys.TlsRoots.Empty,
        http.LiteralLookup,
        ui.desktop.Host.Memory,
        std.Log.Null,
        std.sys.Clock.Fixed,
    } {
        let mux: BtMux = BtMux.None
        defer bt_mux_release(move mux)
        let .Some(app) = dmtm_bt_app() else { assert false; return }
        defer bt_consume_app(move app)
        app.is_demo = true
        let p0: PaneId = app.wins[0u64].model.panes[0u64].id
        let p1: PaneId = app.wins[0u64].model.panes[1u64].id
        ssht_sig(mut app, p0, SSHT_START, mux)
        ssht_sig(mut app, p0, "op=open;token=aabbccdd;path=2f61", mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert !ssht_in_layout(app, p0) && app.wins[0u64].ssh_groups[0u64].waiting
        ssht_sig(mut app, p0, "op=end;token=aabbccdd", mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert ssht_in_layout(app, p0) && app.wins[0u64].model.panes.len() == 2u64
        assert app.wins[0u64].ssh_groups.len() == 0u64 && ssh_bar_mode(app.wins[0u64].model) == 0u8

        // Closing the terminal closes its hidden files.
        ssht_sig(mut app, p0, SSHT_START, mux)
        ssh_toggle(mut app, 1u64, mux, 0u64)
        ssh_toggle(mut app, 1u64, mux, 0u64)
        assert app.wins[0u64].model.panes.len() == 4u64
        bt_close_pane_force(mut app, 1u64, p0, mux, 0u64)
        assert app.wins[0u64].model.panes.len() == 1u64

        // Closing a tab closes the hidden terminal.
        bt_exec_new_tab(mut app, 1u64, mux, 0u64)
        assert ly_focus_pane(mut app.wins[0u64].model.ws, p1)
        ssht_sig(mut app, p1, SSHT_START, mux)
        ssh_toggle(mut app, 1u64, mux, 0u64)
        assert app.wins[0u64].model.panes.len() == 4u64
        bt_close_tab_force(mut app, 1u64, 0u64, mux, 0u64)
        assert app.wins[0u64].model.panes.len() == 1u64 && app.wins[0u64].ssh_groups.len() == 0u64
    }
}

test "ssh drags between machines copy and name the host" {
    provide {
        ui.WindowHost,
        pty.PtySys,
        std.os.Libc,
        std.sys.Env.Test,
        std.sys.Fs.Empty,
        std.sys.Process.Test,
        std.sys.Net.Live,
        std.sys.Poll.Test,
        std.sys.Random.Fixed,
        std.sys.TlsRoots.Empty,
        http.LiteralLookup,
        ui.desktop.Host.Memory,
        std.Log.Null,
        std.sys.Clock.Fixed,
    } {
        let mux: BtMux = BtMux.None
        defer bt_mux_release(move mux)
        let .Some(app) = dmtm_bt_app() else { assert false; return }
        defer bt_consume_app(move app)
        app.is_demo = true
        let p0: PaneId = app.wins[0u64].model.panes[0u64].id
        let p1: PaneId = app.wins[0u64].model.panes[1u64].id
        ssht_sig(mut app, p0, SSHT_START, mux)
        ssh_toggle(mut app, 1u64, mux, 0u64)
        let left = app.wins[0u64].ssh_groups[0u64].members[0u64]
        let right = app.wins[0u64].ssh_groups[0u64].members[1u64]
        ssht_files(mut app, left, "op=ready;token=abcd", mux)
        ssht_files(mut app, right, "op=ready;token=abcd", mux)
        assert bt_handle_host_event(mut app, 1u64, fdt_ev(ui.engine.EV_DOWN, 300, 200), "", mux, 0u64)
        ssht_files(mut app, right, "op=drag;path=2f61", mux)
        assert app.wins[0u64].file_drag.from.id == "aabbccdd"
        assert bt_handle_host_event(mut app, 1u64, fdt_ev(ui.engine.EV_MOVE, 100, 200), "", mux, 0u64)
        assert app.wins[0u64].file_drag.over == .Some(left) && app.wins[0u64].file_drag.over_copy
        assert fd_label(app.wins[0u64]).action == "Copy"
        let _ = bt_handle_host_event(mut app, 1u64, dmtm_host_event(ui.engine.EV_MODS, 0u32, 0i32, 0i32), "", mux, 0u64)
        assert fd_label(app.wins[0u64]).action == "Copy"
        let d = app.wins[0u64].file_drag.clone()
        assert ssh_payload("drop", 7u64, true, d) == "drop;7;copy;2f61;aabbccdd"
        assert !ssh_drag_copy(app.wins[0u64], .Some(right), false)
        assert ssh_drop_text(d.from, SshPane {}, "/a") == "one:/a"
        assert ssh_drop_text(d.from, d.from, "/a") == "/a"
        ssht_sig(mut app, p1, "op=start;token=11223344;host=6f6e65;dest=6f6e65;cwd=2f", mux)
        assert !ssh_accepts_path(app.wins[0u64], 1u64, d.from)
        ssht_sig(mut app, p1, "op=idle;token=11223344;path=2f", mux)
        assert ssh_accepts_path(app.wins[0u64], 1u64, d.from)
        assert !ssh_accepts_path(app.wins[0u64], 1u64, SshPane {})
        ssh_note_input(mut app.wins[0u64], p1, b"\r")
        assert !ssh_accepts_path(app.wins[0u64], 1u64, d.from)
        let env: Vec<(str, str)> = []
        ssh_files_env("aabbccdd;2f61;1", mut env)
        assert env.len() == 4u64 && env[2u64].1 == "/a"
    }
}

priv fn ssht_label(app: BtApp) -> str {
    bt_tab_label(app.wins[0u64].model, app.wins[0u64].model.ws.tabs[0u64], 0u64)
}

test "ssh sessions name the tab after their destination" {
    assert ssh_tab_label(SshPane { label: "ssh://me@host" }) == "me@host"
    assert ssh_tab_label(SshPane {}) == ""
    provide {
        ui.WindowHost,
        pty.PtySys,
        std.os.Libc,
        std.sys.Env.Test,
        std.sys.Fs.Empty,
        std.sys.Process.Test,
        std.sys.Net.Live,
        std.sys.Poll.Test,
        std.sys.Random.Fixed,
        std.sys.TlsRoots.Empty,
        http.LiteralLookup,
        ui.desktop.Host.Memory,
        std.Log.Null,
        std.sys.Clock.Fixed,
    } {
        let mux: BtMux = BtMux.None
        defer bt_mux_release(move mux)
        let .Some(app) = dmtm_bt_app() else { assert false; return }
        defer bt_consume_app(move app)
        app.is_demo = true
        let p0: PaneId = app.wins[0u64].model.panes[0u64].id
        assert ly_focus_pane(mut app.wins[0u64].model.ws, p0)
        app.wins[0u64].model.panes[0u64].cwd = "/work/local"
        assert ssht_label(app) == "local"
        ssht_sig(mut app, p0, SSHT_START, mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert ssht_label(app) == "one" && !app.wins[0u64].model.ssh_titled
        // New tabs still open in the local folder.
        assert app.wins[0u64].model.panes[0u64].cwd == "/work/local"

        ssh_toggle(mut app, 1u64, mux, 0u64)
        assert ssht_label(app) == "one"
        let left = app.wins[0u64].ssh_groups[0u64].members[0u64]
        assert ly_focus_pane(mut app.wins[0u64].model.ws, left)
        assert ssht_label(app) == "one"
        ssht_sig(mut app, p0, "op=end;token=aabbccdd", mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert ssht_label(app) == "local" && !app.wins[0u64].model.ssh_titled

        // A login without files mode names the tab and offers no Files button.
        ssht_sig(mut app, p0, "op=label;token=11223344;dest=6f6e65", mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert ssht_label(app) == "one" && !app.wins[0u64].model.ssh_titled
        assert ssh_bar_mode(app.wins[0u64].model) == 0u8
        ssht_sig(mut app, p0, "op=unlabel;token=55667788", mux)
        assert ssht_label(app) == "one"
        ssht_sig(mut app, p0, "op=unlabel;token=11223344", mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert ssht_label(app) == "local" && !app.wins[0u64].model.ssh_titled
    }
}

test "ssh files mode close returns to a free shell" {
    provide {
        ui.WindowHost,
        pty.PtySys,
        std.os.Libc,
        std.sys.Env.Test,
        std.sys.Fs.Empty,
        std.sys.Process.Test,
        std.sys.Net.Live,
        std.sys.Poll.Test,
        std.sys.Random.Fixed,
        std.sys.TlsRoots.Empty,
        http.LiteralLookup,
        ui.desktop.Host.Memory,
        std.Log.Null,
        std.sys.Clock.Fixed,
    } {
        let mux: BtMux = BtMux.None
        defer bt_mux_release(move mux)
        let .Some(app) = dmtm_bt_app() else { assert false; return }
        defer bt_consume_app(move app)
        app.is_demo = true
        let p0: PaneId = app.wins[0u64].model.panes[0u64].id
        let p1: PaneId = app.wins[0u64].model.panes[1u64].id
        bt_close_pane_force(mut app, 1u64, p1, mux, 0u64)
        app.cfg.confirm_close = true
        app.wins[0u64].model.panes[0u64].running = true
        ssht_sig(mut app, p0, SSHT_START, mux)
        ssht_sig(mut app, p0, "op=idle;token=aabbccdd;path=2f61", mux)
        ssh_toggle(mut app, 1u64, mux, 0u64)
        ssht_sig(mut app, p0, "op=ready;token=aabbccdd;path=2f61", mux)
        assert ssh_can_cd(app.wins[0u64].ssh_groups[0u64]) && !app.wins[0u64].ssh_groups[0u64].waiting
        let right = app.wins[0u64].ssh_groups[0u64].members[1u64]
        ssht_files(mut app, right, "op=ready;token=abcd", mux)
        ssht_files(mut app, right, "op=back;path=2f62", mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert ssht_in_layout(app, p0) && app.wins[0u64].ssh_groups[0u64].seen == "2f62"

        ssht_sig(mut app, p0, "op=browse;token=aabbccdd;path=2f63", mux)
        bt_drain_win_msgs(mut app, 1u64, mux, 0u64)
        assert ssht_in_layout(app, right) && !app.wins[0u64].ssh_groups[0u64].asked
        bt_exec_action(mut app, 1u64, BtAction.ClosePane, mux, 0u64)
        assert ssht_in_layout(app, p0) && app.wins[0u64].model.panes.len() == 3u64

        ssh_toggle(mut app, 1u64, mux, 0u64)
        assert ssht_in_layout(app, right)
        bt_handle_msg(mut app, 1u64, BtMsg.CloseTab(0u64), mux, 0u64)
        assert ssht_in_layout(app, p0) && app.wins[0u64].ssh_groups.len() == 1u64
        assert app.wins[0u64].model.overlay is BtOverlay.None

        // From the terminal, closing the tab still asks first.
        bt_handle_msg(mut app, 1u64, BtMsg.CloseTab(0u64), mux, 0u64)
        assert !(app.wins[0u64].model.overlay is BtOverlay.None)
    }
}
