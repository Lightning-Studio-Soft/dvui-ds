//! Geometry gate for the design system's own widgets.
//!
//! Run: `zig build test`.
//!
//! `zigame ui lint` reported 26 finding classes inside these widgets — icons on
//! fractional physical pixels at 1.75, a chat-row button under the 24 px hit
//! target, sibling gaps off the 4 px grid, an action row whose buttons sit off
//! its centre line. The engine can only see this repo through a pinned commit,
//! so each of those is reproduced here, over the widget alone, and the fix is
//! proven where it lives.
//!
//! Each test draws one widget on a bare page, arms dvui's frame capture, and
//! runs `test/ds_lint.zig` — the same rules and the same tolerances the engine
//! uses — filtered to the widget's own source file so a fixture's scaffolding
//! cannot mask or manufacture a finding.
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("dvui_ds");
const lint = @import("ds_lint.zig");

/// 1.0 proves nothing about snapping (a logical pixel *is* a physical one) but
/// everything about the grid and the hit target; 1.75 is where DPI rounding
/// actually bites; 2.0 is the retina case.
const scales = [_]f32{ 1.0, 1.75, 2.0 };

/// Draw `frame` at `scale` until it settles, then lint the widgets that came
/// from `source_file`.
fn lintAt(scale: f32, logical: dvui.Size, source_file: []const u8, frame: dvui.App.frameFunction) !lint.Counts {
    // As an app does before its first frame: `ds.init` also sets dvui's label
    // padding, which the `line` rule measures. Done here so a fixture sees the
    // app's configuration whatever an earlier test left installed.
    ds.init(ds.tokens.current);
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = logical.w * scale / 2, .h = logical.h * scale / 2 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    defer t.deinit();
    t.window.content_scale = scale / 2;
    _ = try dvui.testing.step(frame);
    try dvui.testing.settle(frame);

    // `captureFrame` arms the *next* `Window.begin`, and `step` runs a frame and
    // then begins the following one — so the armed frame is the second step.
    dvui.debug.captureFrame();
    _ = try dvui.testing.step(frame);
    _ = try dvui.testing.step(frame);
    defer dvui.debug.clearCaptures(std.testing.allocator);

    // Printing is on: when a residual moves, the test prints exactly which
    // widget and which edge moved, which is the whole point of keeping the
    // numbers rather than a "close enough" threshold.
    return lint.run(std.testing.allocator, scale, source_file, true);
}

fn expectClean(logical: dvui.Size, source_file: []const u8, frame: dvui.App.frameFunction) !void {
    try expectFindings(logical, source_file, frame, .{});
}

/// A ratchet, not a threshold. `expected` is what this widget still reports, and
/// the assertion is *equality*: fixing one more finding fails this test just as
/// loudly as breaking one, so the number can only move on purpose and with a
/// reason written next to it.
fn expectFindings(
    logical: dvui.Size,
    source_file: []const u8,
    frame: dvui.App.frameFunction,
    expected: Residual,
) !void {
    for (scales) |scale| {
        const counts = try lintAt(scale, logical, source_file, frame);
        const want: usize = if (scale > 1.9) expected.at_200 else if (scale > 1.01) expected.at_175 else 0;
        if (counts.total() != want) {
            std.debug.print(
                "{s} at scale {d}: {d} snapped, {d} grid, {d} row_centre, {d} hit_target, {d} line (expected {d})" ++ nl,
                .{ source_file, scale, counts.snapped, counts.grid, counts.row_centre, counts.hit_target, counts.line, want },
            );
        }
        try std.testing.expectEqual(want, counts.total());
    }
}

const nl = "\n";

/// Findings a widget still reports. Every one of them is a `snapped` finding, so
/// there are none at scale 1, where `snapped` does not apply — and the count can
/// differ between 1.75 and 2.0, because whether an inherited fractional y lands
/// on a whole physical pixel depends on the scale it is multiplied by.
const Residual = struct { at_175: usize = 0, at_200: usize = 0 };

/// A bare page: a themed background and nothing else, so the only findings can
/// come from the widget under test.
fn page(src: std.builtin.SourceLocation) *dvui.BoxWidget {
    return dvui.box(src, .{}, .{
        .expand = .both,
        .background = true,
        .color_fill = .{ .color = ds.tokens.current.surface_0 },
        .padding = dvui.Rect.all(8),
    });
}

// ─── button / icon_button ────────────────────────────────────────────────────

test "an icon-only button draws on whole physical pixels" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            var row = ds.row(@src()).gap(ds.tokens.current.space_sm).draw();
            defer row.deinit();
            _ = ds.iconButton(@src(), "paperclip", ds.icons.paperclip).variant(.ghost).size(.sm).draw();
            _ = ds.iconButton(@src(), "cog", ds.icons.cog).variant(.filled).size(.md).draw();
            _ = ds.iconButton(@src(), "bell", ds.icons.bell).variant(.outlined).size(.lg).draw();
            return .ok;
        }
    };
    try expectClean(.{ .w = 220, .h = 90 }, "button.zig", Local.frame);
}

test "an icon-only button clears the 24px hit target at every size" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            _ = ds.iconButton(@src(), "cog", ds.icons.cog).size(.sm).draw();
            return .ok;
        }
    };
    try expectClean(.{ .w = 120, .h = 80 }, "icon_button.zig", Local.frame);
}

test "a label+icon button draws on whole physical pixels" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            var column = ds.column(@src()).gap(ds.tokens.current.space_sm).draw();
            defer column.deinit();
            inline for (.{ ds.Size.sm, ds.Size.md, ds.Size.lg }, 0..) |size, index| {
                var row = dvui.box(@src(), .{ .dir = .horizontal, .gap = ds.tokens.current.space_sm }, .{ .id_extra = index });
                defer row.deinit();
                _ = ds.button(@src(), "Send").variant(.filled).size(size).icon("send", ds.icons.send).idExtra(index).draw();
                _ = ds.button(@src(), "Stop").variant(.danger).size(size).icon("square", ds.icons.square).iconFirst().idExtra(index).draw();
                _ = ds.button(@src(), "Off").variant(.outlined).size(size).icon("cog", ds.icons.cog).disabled(true).idExtra(index).draw();
                _ = ds.iconButton(@src(), "bell", ds.icons.bell).size(size).idExtra(index).draw();
            }
            return .ok;
        }
    };
    // Tall enough for all three rows (8 + 28 + 8 + 32 + 8 + 40 + 8): at 90 the
    // lg row was squeezed to nothing, which only the `line` rule noticed.
    try expectClean(.{ .w = 320, .h = 140 }, "button.zig", Local.frame);
}

test "a plain button clears the 24px hit target however it is padded" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            // The checkpoint row's button: horizontal padding only, which used
            // to leave it 18 px tall.
            _ = ds.button(@src(), "Undo")
                .variant(.accent_ghost)
                .size(.sm)
                .padding(ds.paddingXY(ds.tokens.current.space_sm, 0))
                .draw();
            return .ok;
        }
    };
    try expectClean(.{ .w = 160, .h = 80 }, "button.zig", Local.frame);
}

test "a label+icon button is snapped with a caption font that does not divide evenly" {
    // The reported survivor. Sizing the glyph from the button's *assumed*
    // content height is only even-remainder if the row is that height — and a
    // caption font with a taller line box makes the row taller, so the glyph
    // ends up centred in something else and lands on a half pixel.
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            var row = ds.row(@src()).gap(ds.tokens.current.space_sm).draw();
            defer row.deinit();
            _ = ds.button(@src(), "Send").variant(.filled).size(.sm).icon("send", ds.icons.send).draw();
            _ = ds.button(@src(), "Stop").variant(.danger).size(.sm).icon("square", ds.icons.square).iconFirst().draw();
            _ = ds.button(@src(), "Off").variant(.outlined).size(.sm).icon("cog", ds.icons.cog).disabled(true).draw();
            return .ok;
        }
    };

    const original = ds.tokens.current;
    defer ds.init(original);
    for ([_]u16{ 12, 13, 15, 17 }) |caption| {
        var theme = original;
        theme.font_size_sm = caption;
        ds.init(theme);
        try expectClean(.{ .w = 520, .h = 220 }, "button.zig", Local.frame);
    }
}

// ─── chat widgets ────────────────────────────────────────────────────────────

test "a checkpoint row is snapped and its button is reachable" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            _ = ds.chat.checkpoint(@src(), "Checkpoint · 2 files").draw();
            return .ok;
        }
    };
    try expectClean(.{ .w = 360, .h = 80 }, "checkpoint.zig", Local.frame);
}

test "the composer's rows are on the grid and snapped" {
    const Local = struct {
        var buffer: [128]u8 = @splat(0);
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            _ = ds.chat.composer(@src(), &buffer).draw();
            return .ok;
        }
    };
    // Clean at every scale, and it did not use to be: this widget carried three
    // `snapped` findings — the frame's bottom edge and both buttons' tops — for
    // as long as its height was "however tall the text entry came out". Giving
    // the row one control height took the font metric out of the composer's
    // geometry entirely, so there is no fraction left to inherit.
    try expectClean(.{ .w = 420, .h = 160 }, "composer.zig", Local.frame);
}

test "the composer's control row with a model pill and the stop button is on the grid" {
    const Local = struct {
        var buffer: [128]u8 = @splat(0);
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            _ = ds.chat.composer(@src(), &buffer).modelLabel("Opus 4.1").busy(true).draw();
            return .ok;
        }
    };
    try expectClean(.{ .w = 420, .h = 160 }, "composer.zig", Local.frame);
}

test "a plan card's action row shares a centre line, a column and the grid" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            _ = ds.chat.planCard(@src(), "Frame the preview", "1. Add the frame.\n2. Blur the drawer.").draw();
            return .ok;
        }
    };
    // Clean at every scale. It was not: the action row inherited the sum of
    // three fractional line boxes — an eyebrow, a title and a markdown body —
    // and no amount of snapping the row could move it. Each of those blocks
    // now rounds its own height (`ds.snapHeightBox`), so the row below them
    // starts on a whole physical pixel.
    try expectClean(.{ .w = 420, .h = 260 }, "plan_card.zig", Local.frame);
}

test "a question card with a question's own Other open, and a note, is snapped, on the grid and reachable" {
    const Local = struct {
        const questions = [_]ds.chat.Question{
            .{ .header = "Scope", .question = "How long should the game be?", .options = &.{
                .{ .label = "One level", .description = "A single two-minute run" },
                .{ .label = "Three levels" },
            } },
            .{ .header = "Art style", .question = "Which look?", .options = &.{
                .{ .label = "Low-poly" },
                .{ .label = "Toon" },
            } },
            .{ .header = "Extras", .question = "What else?", .multi_select = true, .options = &.{
                .{ .label = "Music" },
                .{ .label = "A level select" },
            } },
        };
        var selections: [3]ds.chat.Selection = .{ .{ .chosen = .{ true, false, false, false, false, false, false, false } }, .{ .other = true }, .{ .other = true } };
        var words: [3][64]u8 = @splat(@splat(0));
        var buffers: [3][]u8 = .{ &words[0], &words[1], &words[2] };
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            _ = ds.chat.questionCard(@src(), &questions, &selections).other(&buffers).note("The agent stopped waiting. Your answers will be sent as your next message.").draw();
            return .ok;
        }
    };
    @memcpy(Local.words[1][0..4], "warm");
    try expectClean(.{ .w = 420, .h = 720 }, "question_card.zig", Local.frame);
}

test "a markdown block keeps its rows centred and snapped" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            ds.chat.markdown(@src(),
                \\A line with `inline code` in it.
                \\
                \\1. Spawn a sphere with a red MeshRenderer and give it a floor bounce, long enough that this item has to wrap.
                \\2. Second step
            ).draw();
            return .ok;
        }
    };
    try expectClean(.{ .w = 300, .h = 260 }, "markdown.zig", Local.frame);
}

test "a chat message is snapped" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            // Streaming, so the blinking caret — a 2 px bar sized from a font metric —
            // is drawn and measured too.
            ds.chat.message(@src(), .assistant, "Framed the preview and blurred the drawer.").streaming(true).draw();
            return .ok;
        }
    };
    // Clean at every scale, caret included: its own size was already snapped,
    // and the y it used to inherit from the markdown body above it is whole now
    // that the body rounds its own height.
    try expectClean(.{ .w = 420, .h = 160 }, "message.zig", Local.frame);
}

// ─── the new chrome widgets ──────────────────────────────────────────────────

test "chips and pills are snapped, on the grid and reachable" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            var strip = ds.row(@src()).gap(ds.tokens.current.space_2xs).draw();
            defer strip.deinit();
            _ = ds.chip(@src(), "undo", ds.icons.undo).idExtra(0).draw();
            _ = ds.chip(@src(), "redo", ds.icons.redo).state(.current).idExtra(1).draw();
            // A pill with a leading icon, which is the shape the editor's
            // status row uses and the one that carried the findings.
            ds.pill(@src(), "Ground · 2").tone(.accent).icon("box", ds.icons.box).draw();
            ds.pill(@src(), "60 fps").mono(true).idExtra(1).draw();
            return .ok;
        }
    };
    try expectClean(.{ .w = 260, .h = 80 }, "chip.zig", Local.frame);
    try expectClean(.{ .w = 260, .h = 80 }, "pill.zig", Local.frame);
}

test "a button lands on whole pixels whatever inset its container uses" {
    // `button.zig:526 snapped` survived in the editor's lint, and this is what
    // it was: not the button's geometry — its size comes out exactly 19x19 at
    // 175 % — but the *origin* it inherits. A container padded with a raw
    // `dvui.Rect.all(5)` starts at 8.75 physical px.
    //
    // This test used to pin the rule "use `ds.padding` for every inset", with
    // the raw container reporting at 1.75. dvui now rounds every laid-out
    // widget's border rect to whole physical pixels under `snap_to_pixels`
    // (`WidgetData.snappedRect`, and min sizes rounded up in
    // `minSizeSetAndRefresh`), so an inherited fraction stops at the first
    // widget it reaches. Both containers are clean at every scale — which is
    // also what closed the editor's last three `snapped` findings (a dropdown
    // centred in a property-grid cell and a label+icon button under text).
    // `ds.padding` is still right for a ds INSET: it keeps the padding itself
    // the size the token names, where dvui's rounding would split it unevenly.
    const Raw = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            var host = dvui.box(@src(), .{}, .{ .padding = dvui.Rect.all(5) });
            defer host.deinit();
            _ = ds.button(@src(), "Send").variant(.filled).size(.sm).icon("send", ds.icons.send).iconFirst().draw();
            return .ok;
        }
    };
    const Snapped = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            var host = dvui.box(@src(), .{}, .{ .padding = ds.padding(5) });
            defer host.deinit();
            _ = ds.button(@src(), "Send").variant(.filled).size(.sm).icon("send", ds.icons.send).iconFirst().draw();
            return .ok;
        }
    };

    try expectClean(.{ .w = 300, .h = 90 }, "button.zig", Snapped.frame);
    try expectClean(.{ .w = 300, .h = 90 }, "button.zig", Raw.frame);
}

test "a glass sheet puts its rows on whole pixels however its rect was computed" {
    // A sheet's rect is rarely a round number: it comes from a pane split, a
    // percentage, a `previewFrame.reserve`. If the panel keeps that fraction,
    // every row inside inherits it and no amount of snapping the list or the
    // rows can move them — which is what the editor's /assets sheet showed, six
    // half-pixel rows that were not the rows' fault.
    const Local = struct {
        // Deliberately not a whole number of physical pixels at any scale.
        const sheet_rect: dvui.Rect = .{ .x = 20.3, .y = 20.7, .w = 240.4, .h = 160.9 };

        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            const theme = ds.tokens.current;
            var sheet = ds.glass(@src())
                .rect(sheet_rect)
                .solid(true)
                .gap(theme.space_2xs)
                .draw();
            defer sheet.deinit();
            inline for (0..4) |index| {
                // A list row pins its own height, the way every ds control
                // does — a row as tall as whatever its text measured is the
                // other half of the same problem.
                const row_height = ds.snapPx(theme.chrome_control_height, ds.pixelScale());
                var row = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_sm }, .{
                    .id_extra = index,
                    .expand = .horizontal,
                    .background = true,
                    .color_fill = .{ .color = ds.alpha(.white, 20) },
                    .padding = ds.paddingXY(theme.space_sm, 0),
                    .min_size_content = .{ .w = 0, .h = row_height },
                    .max_size_content = .height(row_height),
                });
                defer row.deinit();
                ds.label(@src(), "row").style(.secondary).gravityY(0.5).draw();
            }
            return .ok;
        }
    };
    // Filtered to this file, so what is measured is the *rows* — the widgets
    // that inherit the sheet's origin.
    try expectClean(.{ .w = 300, .h = 220 }, "lint_tests.zig", Local.frame);
}

// ─── text_input ──────────────────────────────────────────────────────────────

// **A field's line box is measured in the font the field draws in.**
//
// A case seen in the engine: the welcome sheet's folder placeholder
// `C:\games\MyGame` was cut off at the bottom. `dvui.TextEntryWidget.init`
// sizes a single-line entry from `defaults.min_sizeM(defaultMWidth, 1)` and then
// CAPS it (`max_size_content = min_size_content`), and `defaults` carries no
// font — so the height came from the THEME's body font while the glyphs were
// drawn in the `md` face. `inputOpts` states the box now; this measures that it
// really fits, with the real font cache, at all three scales.
test "an input's box fits the line it draws, and is exactly its spec height" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            var buffer: [8]u8 = @splat(0);
            inline for (&[_]struct { ds.Size, u16, f32 }{
                .{ .sm, 12, 28 },
                .{ .md, 13, 32 },
                .{ .lg, 14, 40 },
            }) |row| {
                const options = ds.textInput(@src(), &buffer).size(row[0]).inputOpts(ds.tokens.current.border_input);
                const line = ds.font(row[1]).textHeight();
                const padding = options.padding.?;
                const border = options.border.?;
                const content = options.min_size_content.?.h;
                // The line the glyphs need really does fit…
                try std.testing.expect(content >= line - 0.001);
                // …and the control is exactly the height its CSS spec promises,
                // on a whole physical pixel at this scale.
                const total = content + padding.y + padding.h + border.y + border.h;
                try std.testing.expectApproxEqAbs(row[2], total, 0.001);
                try std.testing.expect(ds.isSnapped(total, ds.pixelScale()));
            }
            return .ok;
        }
    };
    for (scales) |scale| {
        var t = try dvui.testing.init(.{
            .window_size = .{ .w = 240 * scale / 2, .h = 160 * scale / 2 },
            .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
        });
        defer t.deinit();
        t.window.content_scale = scale / 2;
        _ = try dvui.testing.step(Local.frame);
        try dvui.testing.settle(Local.frame);
    }
}

// **The proof it can say no: the box dvui would have measured is too short.**
//
// `dvui.TextEntryWidget.init` calls `defaults.min_sizeM(defaultMWidth, 1)`
// BEFORE `options.override(opts)`, and `defaults` carries no font — so the
// height of a single-line entry was `themeGet().font_body`'s line box, in a
// widget that draws its text in `ds.font(12|13|14)`. dvui then CAPS the entry
// at what it measured, so the difference comes off the bottom of the glyphs.
//
// Whether it bites depends on which face the host's theme names, which is why
// it went unseen: on the storybook's own theme the body font is 13 px, so `md`
// matched by luck and `sm` had room to spare — but `lg` (18.20 px of line in a
// 16.90 px box) was cut off here too, and on the engine's theme (an 11 px body
// font, 14.30 px) all three sizes were.
test "the box dvui would size an lg field by is shorter than the line it draws" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            var buffer: [8]u8 = @splat(0);
            // What dvui measures a single-line entry with, whatever the caller's
            // `.font` says.
            const dvui_would_use = dvui.themeGet().font_body.textHeight();
            const lg_line = ds.font(14).textHeight();
            try std.testing.expect(lg_line > dvui_would_use + 0.5);
            // And what `inputOpts` states instead does fit.
            const options = ds.textInput(@src(), &buffer).size(.lg).inputOpts(ds.tokens.current.border_input);
            try std.testing.expect(options.min_size_content.?.h >= lg_line - 0.001);
            return .ok;
        }
    };
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = 160, .h = 90 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    defer t.deinit();
    _ = try dvui.testing.step(Local.frame);
}

// **`draw()` hands back the entry's own id.** A host that wants to focus the
// field, tag it or write down what it shows for its own layout lint cannot
// recompute that id: `draw` wraps the entry in a column, so it is extended from
// THAT parent and not from the caller's `@src()`.
test "a text input reports the id of the widget it drew" {
    const Local = struct {
        var buffer: [16]u8 = @splat(0);
        var frames: usize = 0;

        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            const field = ds.textInput(@src(), &buffer).placeholder("Folder").draw();
            try std.testing.expect(field.id != .zero);
            frames += 1;
            // On the second frame dvui has last frame's measurement for that id,
            // which is only true if the id really is the entry's.
            if (frames > 1) try std.testing.expect(dvui.minSizeGet(field.id) != null);
            return .ok;
        }
    };
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = 200, .h = 100 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    defer t.deinit();
    Local.frames = 0;
    _ = try dvui.testing.step(Local.frame);
    _ = try dvui.testing.step(Local.frame);
    try std.testing.expect(Local.frames >= 2);
}

// The field's own geometry: nothing it draws lands off the pixel grid, and its
// hit target clears 24 px at every size.
test "a text input draws on whole physical pixels" {
    const Local = struct {
        var name: [64]u8 = @splat(0);
        var email: [64]u8 = @splat(0);
        var folder: [64]u8 = @splat(0);

        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            var column = ds.column(@src()).gap(ds.tokens.current.space_sm).draw();
            defer column.deinit();
            _ = ds.textInput(@src(), &name).size(.sm).placeholder("My Game").draw();
            _ = ds.textInput(@src(), &email).size(.md).placeholder("C:\\games\\MyGame").draw();
            _ = ds.textInput(@src(), &folder).size(.lg).placeholder("you@example.com").draw();
            return .ok;
        }
    };
    try expectClean(.{ .w = 300, .h = 200 }, "text_input.zig", Local.frame);
}

test "a popover's card and its content are snapped" {
    const Local = struct {
        fn frame() !dvui.App.Result {
            var background = page(@src());
            defer background.deinit();
            var pop = ds.popover(@src()).anchor(.{ .x = 20.3, .y = 20, .w = 80, .h = 28 }).width(241.3).open();
            defer pop.deinit();
            ds.label(@src(), "Popover").style(.secondary).draw();
            _ = ds.button(@src(), "Done").variant(.filled).size(.sm).draw();
            return .ok;
        }
    };
    try expectClean(.{ .w = 420, .h = 200 }, "popover.zig", Local.frame);
}

/// The agent picker as a host draws it, shared by the plain and the hovered
/// lint tests.
const PickerFixture = struct {
    const Picker = ds.chat.AgentPicker;
    const providers = [_]Picker.Provider{ .{ .name = "Claude Code", .icon = ds.Source.namedIcon("sparkles", ds.icons.sparkles) }, .{ .name = "Codex CLI" } };
    const models = [_]Picker.Model{ .{ .label = "gpt-5.5", .detail = "Frontier model", .checked = true }, .{ .label = "o4-mini" }, .{ .label = "gpt-4.1", .hidden = true } };
    const efforts = [_]Picker.Effort{ .{ .label = "Low" }, .{ .label = "High", .checked = true } };
    const modes = [_]Picker.Mode{ .{ .label = "Ask first", .checked = true }, .{ .label = "Skip prompts", .danger = true } };
    var search: [64]u8 = @splat(0);
    var show_more = false;
    fn frame() !dvui.App.Result {
        var background = page(@src());
        defer background.deinit();
        _ = ds.chat.agentPicker(@src())
            .anchor(.{ .x = 8, .y = 8, .w = 80, .h = 28 })
            .providers(&providers, 0)
            .title("Codex CLI")
            .subtitle("0.160.0 · bundled list")
            .notice("Applies from the next turn.")
            .search(&search)
            .models(&models, &show_more)
            .efforts(&efforts, "gpt-5.5")
            .modes(&modes, "Edits stay here")
            .draw();
        return .ok;
    }
};

test "the agent picker's rows, rail, search and footer are on the grid and snapped" {
    try expectClean(.{ .w = 600, .h = 440 }, "agent_picker.zig", PickerFixture.frame);
}

/// `lintAt` with the pointer resting on the widget tagged `hover` until its
/// tooltip shows, which it checks: a tooltip is drawn among its trigger's
/// children, so where it lands is linted with them.
fn lintHoveredAt(scale: f32, logical: dvui.Size, source_file: []const u8, frame: dvui.App.frameFunction, hover: []const u8) !lint.Counts {
    ds.init(ds.tokens.current);
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = logical.w * scale / 2, .h = logical.h * scale / 2 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    defer t.deinit();
    t.window.content_scale = scale / 2;
    _ = try dvui.testing.step(frame);
    try dvui.testing.settle(frame);
    try dvui.testing.moveTo(hover);
    try dvui.testing.settle(frame);

    dvui.debug.captureFrame();
    _ = try dvui.testing.step(frame);
    _ = try dvui.testing.step(frame);
    defer dvui.debug.clearCaptures(std.testing.allocator);

    const nodes = try lint.snapshot(std.testing.allocator, scale);
    defer std.testing.allocator.free(nodes);
    var tooltips: usize = 0;
    for (nodes) |node| {
        if (std.mem.indexOf(u8, node.name, "ooltip") != null) tooltips += 1;
    }
    if (tooltips == 0) return error.NoTooltipShown;
    return lint.run(std.testing.allocator, scale, source_file, true);
}

test "the agent picker lints clean with the pointer on a rail button or a model row, tooltip shown" {
    // The selected provider, the first, has no tooltip: the title beside it is its name.
    const hovered = [_][]const u8{ ds.chat.agentPickerProviderTags[1], ds.chat.agentPickerModelTags[0] };
    for (hovered) |tag| {
        for ([_]f32{ 1.0, 1.25, 1.5, 1.75, 2.0 }) |scale| {
            const counts = try lintHoveredAt(scale, .{ .w = 600, .h = 440 }, "agent_picker.zig", PickerFixture.frame, tag);
            if (counts.total() != 0) std.debug.print("hovering {s} at scale {d}: {d} findings\n", .{ tag, scale, counts.total() });
            try std.testing.expectEqual(@as(usize, 0), counts.total());
        }
    }
}

/// Three tool cards in a column `width` logical px wide, each with details so
/// it draws its chevron: the editor's own (`set_component` and a short
/// summary), a long name over a long one-line plan, and that card with a link
/// in the summary's place.
const ToolCardFixture = struct {
    var width: f32 = 400;
    var open = false;
    var opened = false;
    const long_name = "project_set_component_override";
    const long_summary = "{\"steps\":[{\"op\":\"spawn\",\"name\":\"Ball\"},{\"op\":\"set_component\",\"entity\":3,\"component\":\"MeshRenderer\",\"color\":[1,0,0,1]}]}";
    fn frame() !dvui.App.Result {
        var background = page(@src());
        defer background.deinit();
        var column = dvui.box(@src(), .{ .dir = .vertical, .gap = ds.tokens.current.space_sm }, .{
            .min_size_content = .{ .w = width },
            .max_size_content = .width(width),
        });
        defer column.deinit();
        ds.chat.toolCard(@src(), "set_component", "entity 3 · MeshRenderer", .ok).details("{}").expanded(&open).draw();
        ds.chat.toolCard(@src(), long_name, long_summary, .ok).details(long_summary).expanded(&open).draw();
        ds.chat.toolCard(@src(), long_name, "", .failed).details(long_summary).expanded(&open).link(long_summary, &opened).draw();
        return .ok;
    }
};

test "a tool card fits any width: a long name and summary ellipsize, the chevron keeps its whole size" {
    const tool_card_file = "tool_card.zig";
    // 720 physical px at 1.75 is the editor's chat column.
    for ([_]f32{ 400, 720.0 / 1.75, 200 }) |width| {
        for (scales) |scale| {
            ToolCardFixture.width = width;
            defer ToolCardFixture.width = 400;
            ds.init(ds.tokens.current);
            var t = try dvui.testing.init(.{
                .window_size = .{ .w = (width + 40) * scale / 2, .h = 200 * scale / 2 },
                .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
            });
            defer t.deinit();
            t.window.content_scale = scale / 2;
            _ = try dvui.testing.step(ToolCardFixture.frame);
            try dvui.testing.settle(ToolCardFixture.frame);
            dvui.debug.captureFrame();
            _ = try dvui.testing.step(ToolCardFixture.frame);
            _ = try dvui.testing.step(ToolCardFixture.frame);
            defer dvui.debug.clearCaptures(std.testing.allocator);
            const nodes = try lint.snapshot(std.testing.allocator, scale);
            defer std.testing.allocator.free(nodes);

            var too_wide: usize = 0;
            var chevrons: usize = 0;
            var short_chevrons: usize = 0;
            const chevron_px = @round(ds.tokens.current.icon_sm * scale);
            for (nodes) |node| {
                if (!std.mem.eql(u8, node.src_file, tool_card_file)) continue;
                const wanted = dvui.minSizeGet(@fromBackingInt(@intCast(node.id))) orelse continue;
                // A card asks for no more width than it was given.
                const parent_is_card = if (node.parent) |slot| std.mem.eql(u8, nodes[slot].src_file, tool_card_file) else false;
                if (!parent_is_card and wanted.w > node.margin.w + lint.tolerance) {
                    std.debug.print("width {d} at {d}: a card wants {d:.2} px but has {d:.2}\n", .{ width, scale, wanted.w, node.margin.w });
                    too_wide += 1;
                }
                // The chevron: the one leaf with no text and no fill.
                if (node.children != 0 or node.text_size != 0 or node.background) continue;
                chevrons += 1;
                if (node.physical.w != chevron_px or node.physical.x != @round(node.physical.x)) {
                    std.debug.print("width {d} at {d}: a chevron is {d:.2} physical px wide at x {d:.2}, not {d}\n", .{ width, scale, node.physical.w, node.physical.x, chevron_px });
                    short_chevrons += 1;
                }
            }
            const counts = try lint.run(std.testing.allocator, scale, tool_card_file, true);
            const cut = lint.elided(nodes, tool_card_file, true);
            if (too_wide + short_chevrons + counts.total() + cut != 0 or chevrons != 3) {
                std.debug.print("width {d} at {d}: {d} cards too wide, {d} of {d} chevrons short, {d} lint findings, {d} elided\n", .{ width, scale, too_wide, short_chevrons, chevrons, counts.total(), cut });
                return error.ToolCardOverflows;
            }
        }
    }
}
