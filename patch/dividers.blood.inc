// ---- pkg/vt/ops.blood ----
/// Forgets prompt marks on the rows a display erase wipes, so no divider is left behind
/// after `clear` or Ctrl-L. The prompt carries its own mark and records it again on redraw.
priv fn op_drop_erased_marks(mut s: Screen, mode: u64) {
    if s.marks.len() == 0u64 || mode > 2u64 { return }
    if s.pages.deferred_scroll > 0u64 { s.flush_sb0_ring() }
    let top: u64 = s.live_abs_row(0u64)
    let here: u64 = s.live_abs_row(s.cursor.row)
    let end: u64 = top + s.rows
    // Below the cursor only: a shell may mark its prompt and then erase the rest of that row.
    let from: u64 = if mode == 0u64 { here + 1u64 } else { top }
    let stop: u64 = if mode == 1u64 { here } else { end }
    let count: u64 = s.marks.len()
    let targets: Vec<Option<MarkTarget>> = Vec.new<Option<MarkTarget>>()
    targets.reserve(count)
    let dropped: bool = false
    for i in 0u64..count {
        let .Some(mk) = s.marks.get(i) else { continue }
        if mk.abs_row >= from && mk.abs_row < stop {
            targets.push(.None)
            dropped = true
        } else {
            targets.push(.Some(MarkTarget { abs_row: mk.abs_row, col: mk.col, row_id: mk.row_id }))
        }
    }
    if dropped { s.marks.remap(targets[0u64..targets.len()]) }
}

// ---- pkg/ui/terminal/render.blood ----
priv const DIVIDER_HEIGHT_PT: f32 = 1.0
priv const DIVIDER_ALPHA: f32 = 0.25

/// Blood red for the line under a failed command, lifted a little on dark backgrounds.
priv fn failed_divider_color(state: PaneState) -> ui.Color {
    let ground = if state.snap_reverse_video {
        state.snap_palette.get(.Foreground)
    } else {
        state.snap_palette.get(.Background)
    }
    match srgb_appearance(rn_rgb_to_srgb(ground)) {
        .Dark => srgb_to_ui(Srgb { r: 178u8, g: 24u8, b: 38u8 }, 1.0),
        .Light => srgb_to_ui(Srgb { r: 150u8, g: 16u8, b: 30u8 }, 1.0),
    }
}

/// Index of the first prompt that gets a divider in this viewport. The first row of the
/// buffer has nothing above it to separate from.
priv fn first_divider(state: PaneState, rows: u64) -> Option<u64> {
    if !state.command_dividers || !(state.snap.screen is .Primary) || rows == 0u64 { return .None }
    let top_abs: u64 = rn_viewport_abs_row(state.snap, 0u64)
    let from: u64 = if top_abs == 0u64 { 1u64 } else { top_abs }
    let prompts = state.snap_prompts.view_of()
    let start = std.slice.partition_point(prompts, { entry: PromptEntry => entry.abs_row < from })
    if start >= prompts.len() || prompts[start].abs_row >= top_abs.saturating_add(rows) { return .None }
    .Some(start)
}

/// Draws a line across the pane above each prompt, separating one command and its output
/// from the next. The line sits on the row boundary, so text and click targets stay put.
priv fn emit_command_dividers<Msg>(
    mut v: ui.View<Msg>,
    state: PaneState,
    rows: u64,
    ink: Srgb,
    width: f32,
    padding_y: f32,
    cell_height: f32,
) {
    let .Some(start) = first_divider(state, rows) else { return }
    if !std.f32.is_finite(width) || !(width > 0.0) { return }
    let top_abs: u64 = rn_viewport_abs_row(state.snap, 0u64)
    let end_abs: u64 = top_abs.saturating_add(rows)
    let prompts = state.snap_prompts.view_of()
    let plain = srgb_to_ui(ink, DIVIDER_ALPHA)
    let failed = failed_divider_color(state)
    v.col("term_command_dividers", ui.Box.fill()) { v =>
        v.decorative()
        let i = start
        while i < prompts.len() && prompts[i].abs_row < end_abs {
            let row = prompts[i].abs_row - top_abs
            // This line closes the command above it.
            let fill = if i > 0 && (prompts[i - 1].status is .Failed) { failed } else { plain }
            let y = std.f32.max(0.0, padding_y + row.to_f32() * cell_height - DIVIDER_HEIGHT_PT * 0.5)
            let _ = v.paint_rect(ui.PaintRect {
                at: ui.Rect.new(0.0, y, width, DIVIDER_HEIGHT_PT),
                fill,
                radius: 0.0,
                pin_x: .Start,
                pin_y: .Start,
            })
            i += 1
        }
    }
}

// ---- pkg/ui/terminal/render_tests.blood ----
/// Top edges of the dividers drawn in `shell`.
priv fn divider_edges(shell: ui.Window, width: f32) -> Vec<f32> {
    let edges = Vec.new<f32>()
    for quad in shell.core.fb.quads {
        let rect = std.simd.f32x4.to_array(quad.rect)
        if rect[0] == 0.0 && rect[2] == width && rect[3] == DIVIDER_HEIGHT_PT { edges.push(rect[1]) }
    }
    edges
}

priv fn drawn_dividers(app: RntApp) -> Vec<f32> {
    let text = ui.OutlineText { advance: 8.4 }
    let scene = ui.Scene.open<u8>(256, 400.0, 140.0)
    defer scene.close()
    scene.prefer(.Instant)
    let shell = ui.Window.headless(.Dark)
    let _ = scene.step_with(app, mut shell, text, rnt_app_draw)
    let width = app.pane.snap.size.cols.to_f32() * app.pane.metrics.cell_w + app.pane.metrics.pad_x * 2.0
    divider_edges(shell, width)
}

test "command dividers separate commands, including earlier output" {
    let pane = PaneState.new(6, 40, .Dark)
    pane.cursor_blink_enabled = false
    rnt_feed(mut pane, "\x1b]133;A\x1b\\$ ls\r\none\r\n\x1b]133;A\x1b\\$ pwd\r\n/\r\n\x1b]133;A\x1b\\$ ")
    let app = RntApp { pane: move pane }
    assert drawn_dividers(app).is_empty()

    app.pane.command_dividers = true
    let ch = app.pane.metrics.cell_h
    let pad = app.pane.metrics.pad_y
    let edges = drawn_dividers(app)
    assert edges.len() == 2
    assert edges[0] == pad + 2.0 * ch - 0.5
    assert edges[1] == pad + 4.0 * ch - 0.5

    rnt_feed(mut app.pane, "\x1b[?1049h")
    assert drawn_dividers(app).is_empty()
    rnt_feed(mut app.pane, "\x1b[?1049l")
    assert drawn_dividers(app).len() == 2

    // Clearing the screen drops the dividers that were on it.
    rnt_feed(mut app.pane, "\x1b[H\x1b[2J\x1b]133;A\x1b\\$ seq 3\r\n1\r\n2\r\n3\r\n")
    assert drawn_dividers(app).is_empty()

    // Dividers follow the scrollback.
    rnt_feed(mut app.pane, "\x1b]133;A\x1b\\$ seq 8\r\n1\r\n2\r\n3\r\n4\r\n5\r\n6\r\n7\r\n8\r\n")
    assert drawn_dividers(app).is_empty()
    let actions = Vec.new<PaneAction>()
    app.pane.handle_input(.Scroll { delta_lines: 5, mods: vt.KeyMods.none(), col: 0, row: 0, x_pt: 0.0, y_pt: 0.0 }, 200, mut actions)
    assert drawn_dividers(app).len() == 1

    app.pane.command_dividers = false
    assert drawn_dividers(app).is_empty()
}

test "the divider under a failed command is red" {
    let pane = PaneState.new(6, 40, .Dark)
    pane.cursor_blink_enabled = false
    pane.command_dividers = true
    rnt_feed(mut pane, "\x1b]133;A\x1b\\$ true\r\n\x1b]133;D;0\x1b\\\x1b]133;A\x1b\\$ false\r\n\x1b]133;D;1\x1b\\\x1b]133;A\x1b\\$ \r\n\x1b]133;A\x1b\\$ ")
    let app = RntApp { pane: move pane }
    let text = ui.OutlineText { advance: 8.4 }
    let scene = ui.Scene.open<u8>(256, 400.0, 140.0)
    defer scene.close()
    scene.prefer(.Instant)
    let shell = ui.Window.headless(.Dark)
    let _ = scene.step_with(app, mut shell, text, rnt_app_draw)
    let width = app.pane.snap.size.cols.to_f32() * app.pane.metrics.cell_w + app.pane.metrics.pad_x * 2.0
    let reds = Vec.new<bool>()
    for quad in shell.core.fb.quads {
        let rect = std.simd.f32x4.to_array(quad.rect)
        if rect[0] == 0.0 && rect[2] == width && rect[3] == DIVIDER_HEIGHT_PT {
            let fill = std.simd.f16x4.to_array(quad.fill)
            reds.push(fill[0].to_f32() > fill[1].to_f32() * 2.0)
        }
    }
    assert reds == [false, true, false]
}

// ---- apps/bterm/main.blood ----
/// Shows or hides command dividers in every pane and remembers the choice.
priv fn toggle_command_dividers(mut app: BtApp, win_id: u64, mux: view BtMux, now_ns: u64)
    needs { ui.WindowHost, ui.desktop.Host, pty.PtySys, std.os.Libc, std.sys.Fs, std.sys.Process, std.Log }
{
    let on = !app.cfg.command_dividers
    app.cfg.command_dividers = on
    bt_set_toast(mut app, win_id, if on { "Command dividers shown" } else { "Command dividers hidden" }, now_ns)
    bt_persist_field(mut app, win_id, "command_dividers", if on { "true" } else { "false" }, false, now_ns)
    bt_apply_config_all(mut app, mux, now_ns, false)
}

// ---- apps/bterm/main_tests.blood ----
test "command dividers toggle from the keyboard and persist in config" {
    let mac = km_default(.MacOs)
    assert km_match_event(mac, kmt_key_ev(KMT_MOD_PRIMARY, 108i32), .MacOs) == .Some(BtAction.ToggleDividers)
    let other = km_default(.Other)
    assert km_match_event(other, kmt_key_ev(KMT_MOD_PRIMARY | KMT_MOD_SHIFT, 108i32), .Other) == .Some(BtAction.ToggleDividers)
    assert bt_action_name(.ToggleDividers) == .Some("toggle_command_dividers")

    assert cfg_default().command_dividers
    match cfg_parse_toml("command_dividers = false\n") {
        .Ok(load) => {
            assert load.warnings.is_empty() && !load.config.command_dividers
            let copy = cfg_clone(load.config)
            assert !copy.command_dividers
            assert cfg_render_toml(copy).contains("command_dividers = false")
        }
        .Err(_) => assert false,
    }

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
        app.cfg.command_dividers = true
        let key = dmtm_host_event(ui.engine.EV_KEY, 1u32, 108i32, 0i32)
        assert bt_handle_host_event(mut app, 1u64, key, "", mux, 0u64)
        assert !app.cfg.command_dividers && !app.wins[0u64].model.cfg.command_dividers
        assert app.wins[0u64].model.toast == "Command dividers hidden"
        bt_handle_msg(mut app, 1u64, BtMsg.ToggleDividers, mux, 0u64)
        assert app.cfg.command_dividers
        for i in 0u64..app.wins[0u64].model.panes.len() {
            assert app.wins[0u64].model.panes[i].state.command_dividers
        }
    }
}

