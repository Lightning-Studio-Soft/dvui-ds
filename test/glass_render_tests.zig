//! What a glass surface actually puts on screen, sampled in pixels.
//!
//! Run: `zig build test`.
//!
//! Geometry can be asserted from rects; *appearance* cannot. `.solid(true)` is
//! a user-facing setting — reduced transparency — and the only honest test of
//! it is that the pixels come out the same as the opaque arm and different from
//! the blurred one. So this file renders frames into an offscreen target and
//! reads them back, which is also the one way to catch a panel quietly ignoring
//! an option it was given.
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("dvui_ds");
const scales = [_]f32{ 1.0, 1.75, 2.0 };
const nl = "\n";
/// Render one settled frame at `scale` and hand back its pixels.
/// Caller owns the slice.
fn renderFrame(
    scale: f32,
    logical: dvui.Size,
    frame: dvui.App.frameFunction,
) !struct { pixels: []dvui.Color.PMA, width: u32, height: u32 } {
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = logical.w * scale / 2, .h = logical.h * scale / 2 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    defer t.deinit();
    t.window.content_scale = scale / 2;
    _ = try dvui.testing.step(frame);
    try dvui.testing.settle(frame);
    const cw = dvui.currentWindow();
    const area = dvui.windowRectPixels();
    const width: u32 = @intFromFloat(@round(area.w));
    const height: u32 = @intFromFloat(@round(area.h));
    const target = try dvui.textureCreateTarget(.{ .width = width, .height = height });
    const previous = dvui.renderTarget(.{ .texture = target, .offset = .{} });
    if (try frame() == .close) return error.closed;
    cw.endRendering(.{});
    _ = dvui.renderTarget(previous);
    const captured = try dvui.textureReadTarget(std.testing.allocator, target);
    target.destroyLater();
    _ = try cw.end(.{});
    try cw.begin(cw.frame_time_ns + 100 * std.time.ns_per_ms);
    return .{ .pixels = captured, .width = width, .height = height };
}
fn pixelAt(shot: anytype, x: f32, y: f32) dvui.Color.PMA {
    const column: u32 = @min(shot.width - 1, @as(u32, @intFromFloat(@max(0, x))));
    const row: u32 = @min(shot.height - 1, @as(u32, @intFromFloat(@max(0, y))));
    return shot.pixels[row * shot.width + column];
}
fn channelDistance(a: dvui.Color.PMA, b: dvui.Color.PMA) u32 {
    const dr = @abs(@as(i32, a.r) - @as(i32, b.r));
    const dg = @abs(@as(i32, a.g) - @as(i32, b.g));
    const db = @abs(@as(i32, a.b) - @as(i32, b.b));
    return @intCast(dr + dg + db);
}
// ─── the three arms ──────────────────────────────────────────────────────────
/// Three panels of identical size over one bright scene: blurred, `.solid`
/// under that same scene, and `.solid` with no scene at all. The middle one is
/// the case that was broken.
const Arms = struct {
    const stage: dvui.Rect = .{ .x = 0, .y = 0, .w = 300, .h = 120 };
    const panel_w: f32 = 80;
    const panel_h: f32 = 60;
    fn panelAt(index: f32) dvui.Rect {
        return .{ .x = 10 + index * 100, .y = 30, .w = panel_w, .h = panel_h };
    }
    /// Somewhere well inside a panel, in physical pixels.
    fn probe(index: f32, scale: f32) struct { x: f32, y: f32 } {
        const r = panelAt(index);
        return .{ .x = (r.x + r.w / 2) * scale, .y = (r.y + r.h / 2) * scale };
    }
    fn frame() !dvui.App.Result {
        var page = dvui.box(@src(), .{}, .{
            .expand = .both,
            .background = true,
            .color_fill = .{ .color = ds.tokens.current.surface_0 },
        });
        defer page.deinit();
        const scene = ds.glassScene(@src()).rect(stage).begin();
        // A bright, structured background, so "blurred" and "opaque" cannot
        // come out the same colour by accident.
        var canvas = dvui.box(@src(), .{}, .{
            .expand = .both,
            .background = true,
            .color_fill = .{ .color = .fromHex("#E8C070") },
        });
        inline for (.{ "#3C7FD0", "#D04C4C", "#4CD08C" }, 0..) |hex, index| {
            var bar = dvui.box(@src(), .{}, .{
                .id_extra = index,
                .rect = .{ .x = 10 + @as(f32, index) * 100, .y = 0, .w = 60, .h = 120 },
                .background = true,
                .color_fill = .{ .color = .fromHex(hex) },
            });
            bar.deinit();
        }
        canvas.deinit();
        {
            var blurred = ds.glass(@src()).rect(panelAt(0)).scene(scene).draw();
            blurred.deinit();
        }
        {
            // The bug: `.solid` on a panel that samples a shared scene.
            var solid_scene = ds.glass(@src()).rect(panelAt(1)).scene(scene).solid(true).draw();
            solid_scene.deinit();
        }
        {
            var solid_alone = ds.glass(@src()).rect(panelAt(2)).solid(true).draw();
            solid_alone.deinit();
        }
        scene.end();
        return .ok;
    }
};
test "solid is honoured on a panel that samples a shared scene" {
    for (scales) |scale| {
        const shot = try renderFrame(scale, .{ .w = 300, .h = 120 }, Arms.frame);
        defer std.testing.allocator.free(shot.pixels);
        const blurred_probe = Arms.probe(0, scale);
        const solid_scene_probe = Arms.probe(1, scale);
        const solid_alone_probe = Arms.probe(2, scale);
        const blurred = pixelAt(shot, blurred_probe.x, blurred_probe.y);
        const solid_scene = pixelAt(shot, solid_scene_probe.x, solid_scene_probe.y);
        const solid_alone = pixelAt(shot, solid_alone_probe.x, solid_alone_probe.y);
        // The two solid arms sit over differently-coloured bars, so they cannot
        // be compared to each other directly — what has to hold is that the one
        // under the scene is as opaque as the one without: it must be much
        // closer to the panel tint than the blurred arm is to it.
        const tint = ds.tokens.current.glass_tint orelse ds.tokens.current.surface_1;
        const opaque_tint: dvui.Color.PMA = .fromColor(tint);
        const solid_scene_gap = channelDistance(solid_scene, opaque_tint);
        const solid_alone_gap = channelDistance(solid_alone, opaque_tint);
        const blurred_gap = channelDistance(blurred, opaque_tint);
        // A `.solid` panel over a shared scene is as near the tint as a `.solid`
        // panel with no scene at all — within a few levels, not a bar's worth.
        try std.testing.expect(solid_scene_gap <= solid_alone_gap + 24);
        // …and the blurred one is visibly *not*, or the test would pass with
        // every arm drawing the same thing.
        try std.testing.expect(blurred_gap > solid_scene_gap + 24);
    }
}

test "the glass edge over black is a one-pixel border and a one-pixel top line" {
    // Headless fixtures put chrome over a black picture, where every white
    // alpha reads at full contrast — the editor's status pills came back
    // wearing a bright double ring. Measured, the profile has to be: one
    // physical pixel of border, one physical pixel of highlight *inside it and
    // only along the top*, and interior everywhere else. Rounded up to two
    // physical pixels at 175 % (which `hairline` does, correctly, for
    // structure) it is twice the ink and reads as a band.
    const Local = struct {
        const panel: dvui.Rect = .{ .x = 20, .y = 20, .w = 200, .h = 40 };
        fn frame() !dvui.App.Result {
            var page = dvui.box(@src(), .{}, .{
                .expand = .both,
                .background = true,
                .color_fill = .{ .color = .black },
            });
            defer page.deinit();
            var strip = ds.glass(@src()).rect(panel).solid(true).radius(8).draw();
            strip.deinit();
            return .ok;
        }
    };

    for (scales) |scale| {
        const shot = try renderFrame(scale, .{ .w = 260, .h = 90 }, Local.frame);
        defer std.testing.allocator.free(shot.pixels);

        const mid_x = (Local.panel.x + Local.panel.w / 2) * scale;
        const left_x = Local.panel.x * scale;
        const top_y = Local.panel.y * scale;
        const mid_y = (Local.panel.y + Local.panel.h / 2) * scale;

        const border = pixelAt(shot, mid_x, top_y);
        const highlight = pixelAt(shot, mid_x, top_y + 1);
        const below = pixelAt(shot, mid_x, top_y + 2);
        const interior = pixelAt(shot, mid_x, mid_y);
        const side_border = pixelAt(shot, left_x, mid_y);
        const side_inside = pixelAt(shot, left_x + 1, mid_y);

        // The border is one physical pixel: the row after it is not border.
        try std.testing.expect(channelDistance(border, interior) > 0);
        // The highlight is one physical pixel, and it is *brighter* than the
        // interior — a hint, not a band.
        try std.testing.expect(channelDistance(highlight, interior) > 0);
        try std.testing.expectEqual(interior.r, below.r);
        try std.testing.expectEqual(interior.g, below.g);
        try std.testing.expectEqual(interior.b, below.b);
        // …and it does not run down the sides: one pixel in from the left edge
        // is already plain interior.
        try std.testing.expect(channelDistance(side_border, interior) > 0);
        try std.testing.expectEqual(interior.r, side_inside.r);
        try std.testing.expectEqual(interior.g, side_inside.g);
        try std.testing.expectEqual(interior.b, side_inside.b);
        // The highlight is low alpha: a few levels over the tint, not white.
        try std.testing.expect(channelDistance(highlight, interior) < 40);
    }
}

// ─── the hairline, wherever the panel sits ───────────────────────────────────

/// A channel-for-channel distance from a grey level.
fn greyDistance(pixel: dvui.Color.PMA, level: u8) u32 {
    const target: i32 = level;
    return @intCast(@abs(@as(i32, pixel.r) - target) + @abs(@as(i32, pixel.g) - target) + @abs(@as(i32, pixel.b) - target));
}

test "the glass hairline lands on whole physical pixels wherever the panel sits" {
    // zigame's live drive at 175 % found the glass edge drawn as two
    // half-bright lines instead of one (docs/ROADMAP.md, Phase 9: "the glass
    // hairline strokes centred on its own edge"). Two things put it there, and
    // both are rounded in dvui now:
    //
    //  - a solid stroke round rounded corners goes to the SDF pipeline, whose
    //    rect is the OUTER edge of the band, and it was handed the stroke's
    //    CENTRE line — every rounded border half a stroke inside where it
    //    belongs, on the GPU only;
    //  - an inline panel inherits whatever origin the layout gives it, and a
    //    hand-rolled inset is 8.75 physical px at 175 %.
    //
    // dvui's SDF fallback now draws the band where the wgpu shader does, so
    // this CPU render is the picture the editor really gets. The profile has
    // to be exact on all four sides: page, then one pixel of FULL-strength
    // border, then the surface.
    const Local = struct {
        // Deliberately not whole physical pixels at any of the three scales.
        const floating: dvui.Rect = .{ .x = 20.3, .y = 16.7, .w = 150.4, .h = 40.9 };
        var floating_rect: dvui.Rect.Physical = .{};
        var inline_rect: dvui.Rect.Physical = .{};

        fn frame() !dvui.App.Result {
            var page = dvui.box(@src(), .{}, .{
                .expand = .both,
                .background = true,
                .color_fill = .{ .color = .black },
                // A raw inset, so the inline panel below starts on a fraction.
                .padding = .{ .x = 20.3, .y = 80.6 },
            });
            defer page.deinit();

            var strip = ds.glass(@src()).rect(floating).solid(true).radius(8).tag("floating").draw();
            strip.deinit();
            if (dvui.tagGet("floating")) |found| floating_rect = found.rect;

            var surface = ds.glass(@src()).radius(8).tag("inline").draw();
            _ = dvui.spacer(@src(), .{ .min_size_content = .{ .w = 150, .h = 20 } });
            surface.deinit();
            if (dvui.tagGet("inline")) |found| inline_rect = found.rect;
            return .ok;
        }
    };

    const border_level = ds.tokens.current.glass_border_alpha;
    for (scales) |scale| {
        const shot = try renderFrame(scale, .{ .w = 260, .h = 170 }, Local.frame);
        defer std.testing.allocator.free(shot.pixels);

        for ([_]dvui.Rect.Physical{ Local.floating_rect, Local.inline_rect }, [_][]const u8{ "floating", "inline" }) |rect, name| {
            // The geometry: all four edges whole.
            for ([_]f32{ rect.x, rect.y, rect.x + rect.w, rect.y + rect.h }) |edge| {
                if (@abs(edge - @round(edge)) > 0.01) {
                    std.debug.print("{s} at {d}: edge {d:.3} is not on a pixel" ++ nl, .{ name, scale, edge });
                    return error.TestUnexpectedResult;
                }
            }
            const left = rect.x;
            const top = rect.y;
            const right = rect.x + rect.w - 1;
            const bottom = rect.y + rect.h - 1;
            const mid_x = @floor(rect.x + rect.w / 2);
            const mid_y = @floor(rect.y + rect.h / 2);
            const interior = pixelAt(shot, mid_x, mid_y);

            // Each side: the page just outside, the full border on the edge
            // pixel, the surface just inside. The top's inside pixel is the
            // highlight, so it is only required to be lighter than the border
            // row would be at half strength — its exact value is the other
            // test's business.
            const Probe = struct { outside: dvui.Color.PMA, edge: dvui.Color.PMA, inside: dvui.Color.PMA, side: []const u8 };
            const probes = [_]Probe{
                .{ .outside = pixelAt(shot, mid_x, top - 1), .edge = pixelAt(shot, mid_x, top), .inside = pixelAt(shot, mid_x, top + 2), .side = "top" },
                .{ .outside = pixelAt(shot, left - 1, mid_y), .edge = pixelAt(shot, left, mid_y), .inside = pixelAt(shot, left + 1, mid_y), .side = "left" },
                .{ .outside = pixelAt(shot, right + 1, mid_y), .edge = pixelAt(shot, right, mid_y), .inside = pixelAt(shot, right - 1, mid_y), .side = "right" },
                .{ .outside = pixelAt(shot, mid_x, bottom + 1), .edge = pixelAt(shot, mid_x, bottom), .inside = pixelAt(shot, mid_x, bottom - 1), .side = "bottom" },
            };
            for (probes) |probe| {
                const outside_ok = greyDistance(probe.outside, 0) <= 3;
                const edge_ok = greyDistance(probe.edge, border_level) <= 6;
                const inside_ok = channelDistance(probe.inside, interior) <= 3;
                if (!(outside_ok and edge_ok and inside_ok)) {
                    std.debug.print(
                        "{s} at {d}, {s}: outside {d},{d},{d} edge {d},{d},{d} (want {d}) inside {d},{d},{d} (interior {d},{d},{d})" ++ nl,
                        .{ name, scale, probe.side, probe.outside.r, probe.outside.g, probe.outside.b, probe.edge.r, probe.edge.g, probe.edge.b, border_level, probe.inside.r, probe.inside.g, probe.inside.b, interior.r, interior.g, interior.b },
                    );
                    return error.TestUnexpectedResult;
                }
            }
        }
    }
}

// ─── the capture ─────────────────────────────────────────────────────────────

/// A still scene, opened over a stack that holds something else every frame:
/// what a host does that builds each frame in two passes.
const Still = struct {
    const stage: dvui.Rect = .{ .x = 0, .y = 0, .w = 200, .h = 100 };
    var left_on_the_stack: u8 = 0;
    var captures: u32 = 0;

    fn frame() !dvui.App.Result {
        const scene = open(ds.glassScene(@src()).rect(stage).witness(7));
        captures += @intFromBool(scene.backdrop.?.dirty);
        var page = dvui.box(@src(), .{}, .{ .rect = stage, .background = true, .color_fill = .{ .color = .white } });
        page.deinit();
        scene.end();
        return .ok;
    }

    noinline fn open(plan: ds.GlassScene) ds.GlassSceneHandle {
        fillStack();
        return plan.begin();
    }

    noinline fn fillStack() void {
        var bytes: [8192]u8 = undefined;
        @memset(&bytes, left_on_the_stack);
        std.mem.doNotOptimizeAway(&bytes);
    }
};

test "a scene that does not change is captured once, whatever is left on the stack" {
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = 200, .h = 100 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    defer t.deinit();
    _ = try dvui.testing.step(Still.frame);
    try dvui.testing.settle(Still.frame);
    Still.captures = 0;
    for (1..9) |round| {
        Still.left_on_the_stack = @intCast(round * 17);
        _ = try dvui.testing.step(Still.frame);
    }
    try std.testing.expectEqual(@as(u32, 0), Still.captures);
}

// ─── the scrim ───────────────────────────────────────────────────────────────

/// Black and white bars behind a scrim: the frosted one softens their edges,
/// the solid one (reduced transparency) only darkens them.
const ScrimArms = struct {
    const stage: dvui.Rect = .{ .x = 0, .y = 0, .w = 360, .h = 120 };
    const bar_w: f32 = 60;
    var solid: bool = false;

    fn frame() !dvui.App.Result {
        const scene = ds.glassScene(@src()).rect(stage).begin();
        // The black is inside the bracket: the capture has to be opaque. The
        // blur spreads anything drawn over transparent pixels, so bars on
        // nothing would frost into one even white.
        var page = dvui.box(@src(), .{}, .{ .rect = stage, .background = true, .color_fill = .{ .color = .black } });
        for (0..3) |index| {
            var bar = dvui.box(@src(), .{}, .{
                .id_extra = index,
                .rect = .{ .x = @as(f32, @floatFromInt(index)) * 2 * bar_w + bar_w, .y = 0, .w = bar_w, .h = stage.h },
                .background = true,
                .color_fill = .{ .color = .white },
            });
            bar.deinit();
        }
        page.deinit();
        _ = ds.scrim(@src()).rect(stage).scene(scene).solid(solid).draw();
        scene.end();
        return .ok;
    }
};

/// The steepest step between two neighbouring pixels along the row through the
/// stage's middle, over the row's whole range: 1 for an edge as sharp as a
/// pixel, small for a blurred one. Also answers that range (0-765).
fn edgeSharpness(shot: anytype, scale: f32) struct { sharpness: f32, range: u32 } {
    const row = ScrimArms.stage.h / 2 * scale;
    const width: f32 = ScrimArms.stage.w * scale;
    var lowest: u32 = std.math.maxInt(u32);
    var highest: u32 = 0;
    var steepest: u32 = 0;
    var previous: ?u32 = null;
    var x: f32 = 0;
    while (x < width) : (x += 1) {
        const pixel = pixelAt(shot, x, row);
        const level: u32 = @as(u32, pixel.r) + pixel.g + pixel.b;
        lowest = @min(lowest, level);
        highest = @max(highest, level);
        if (previous) |before| steepest = @max(steepest, if (level > before) level - before else before - level);
        previous = level;
    }
    const range = highest - lowest;
    if (range == 0) return .{ .sharpness = 0, .range = 0 };
    return .{ .sharpness = @as(f32, @floatFromInt(steepest)) / @as(f32, @floatFromInt(range)), .range = range };
}

test "a frosted scrim softens the edges behind it; the solid one only darkens them" {
    for (scales) |scale| {
        ScrimArms.solid = false;
        const frosted = try renderFrame(scale, .{ .w = ScrimArms.stage.w, .h = ScrimArms.stage.h }, ScrimArms.frame);
        defer std.testing.allocator.free(frosted.pixels);
        ScrimArms.solid = true;
        const solid = try renderFrame(scale, .{ .w = ScrimArms.stage.w, .h = ScrimArms.stage.h }, ScrimArms.frame);
        defer std.testing.allocator.free(solid.pixels);
        const soft = edgeSharpness(frosted, scale);
        const hard = edgeSharpness(solid, scale);
        std.debug.print("scrim at {d}: frosted sharpness {d:.2} range {d}, solid sharpness {d:.2} range {d}" ++ nl, .{ scale, soft.sharpness, soft.range, hard.sharpness, hard.range });
        // Under the solid scrim a bar still ends within a pixel or two…
        try std.testing.expect(hard.sharpness > 0.45);
        // …and it is darker than bare white on black, but still the bars.
        try std.testing.expect(hard.range > 300 and hard.range < 700);
        // Frosted, the same edge is spread over many pixels…
        try std.testing.expect(soft.sharpness < 0.2);
        // …and the bars still show through: a blur, not a wash.
        try std.testing.expect(soft.range > 60);
    }
}
