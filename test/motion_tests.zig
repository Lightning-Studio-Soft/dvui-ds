//! Motion driven through dvui's testing backend, one 60 Hz frame at a time.
//!
//! Run: `zig build test`.
//!
//! For each kind of transition the design system owns: it starts at its first
//! state on the frame it is asked for, reaches its last within its token's
//! duration, turns around from where it is when reversed, and under reduced
//! motion is at its last state on the first frame. Plus the two promises that
//! keep motion from costing anything: a thing on its way out never takes a click
//! meant for what is under it, and nothing still asks for frames.
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("dvui_ds");

/// One frame of a 60 Hz display, in nanoseconds.
const frame_ns: i128 = 16_666_667;

/// What the frame draws, set by each test.
const Config = struct {
    shown: bool = true,
    /// Draw a glass panel over the button while present.
    panel: bool = false,
    /// Draw a popover hanging from the button instead.
    popover: bool = false,
    float_target: f32 = 0,
};
var config: Config = .{};

/// What the last frame saw.
var seen_phase: ?f32 = null;
var seen_float: f32 = 0;
var under_clicks: usize = 0;
var panel_clicks: usize = 0;

const thing_id: dvui.Id = @fromBackingInt(@intCast(0x5eed_0001));
const button_rect: dvui.Rect = .{ .x = 40, .y = 40, .w = 120, .h = 60 };
const panel_rect: dvui.Rect = .{ .x = 20, .y = 20, .w = 200, .h = 120 };

fn frame() !dvui.App.Result {
    var page = dvui.box(@src(), .{}, .{ .expand = .both, .background = true, .color_fill = .{ .color = ds.tokens.current.surface_0 } });
    defer page.deinit();

    var under: dvui.ButtonWidget = undefined;
    under.init(@src(), .{}, .{ .rect = button_rect, .tag = "under", .margin = .{}, .padding = .{} });
    under.processEvents();
    if (under.clicked()) under_clicks += 1;
    const anchor: dvui.Rect.Natural = .cast(dvui.windowRectScale().rectFromPhysical(under.data().borderRectScale().r));
    under.deinit();

    seen_float = ds.anim.float(thing_id, "float", config.float_target, .{ .duration = ds.motion.normal });

    if (config.popover) {
        if (config.shown) {
            var pop = ds.popover(@src()).anchor(anchor).width(160).tag("pop").open();
            defer pop.deinit();
            _ = dvui.spacer(@src(), .{ .min_size_content = .{ .w = 10, .h = 40 } });
        }
        return .ok;
    }

    seen_phase = null;
    if (ds.anim.presence(thing_id, "thing", config.shown, .{ .duration = ds.motion.normal })) |p| {
        seen_phase = p.phase;
        if (config.panel) {
            var scope = ds.appear(p);
            defer scope.end();
            var panel = ds.glass(@src()).rect(scope.lift(panel_rect)).tag("panel").draw();
            defer panel.deinit();
            var inside: dvui.ButtonWidget = undefined;
            inside.init(@src(), .{}, .{ .expand = .both, .tag = "panel.button" });
            inside.processEvents();
            if (inside.clicked()) panel_clicks += 1;
            inside.deinit();
        }
    }
    return .ok;
}

/// One 60 Hz frame (the testing backend's own step is 100 ms).
fn step() !?u32 {
    const cw = dvui.currentWindow();
    if (try frame() == .close) return error.closed;
    const wait = try cw.end(.{});
    try cw.begin(cw.frame_time_ns + frame_ns);
    return wait;
}

/// Frames a duration (µs) spans at 60 Hz, rounded up, plus the frame the
/// change is asked for on.
fn framesFor(duration_us: i32) usize {
    const ns: i128 = @as(i128, duration_us) * 1000;
    return @intCast(@divFloor(ns + frame_ns - 1, frame_ns) + 1);
}

fn open() !dvui.testing {
    const t = try dvui.testing.init(.{ .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() } });
    under_clicks = 0;
    panel_clicks = 0;
    return t;
}

fn clickAt(point: dvui.Point.Physical) !void {
    _ = try dvui.currentWindow().addEventMouseMotion(.{ .pt = point });
    _ = try step();
    try dvui.testing.click(.left);
    _ = try step();
}

test "a thing shown for the first time starts at nothing and is fully in within motion.normal" {
    config = .{ .shown = false };
    defer config = .{};
    var t = try open();
    defer t.deinit();
    _ = try step();
    try std.testing.expectEqual(@as(?f32, null), seen_phase);

    config.shown = true;
    _ = try step();
    try std.testing.expectEqual(@as(?f32, 0), seen_phase);
    var last: f32 = 0;
    var frames: usize = 1;
    while (frames < framesFor(ds.motion.normal)) : (frames += 1) {
        _ = try step();
        const phase = seen_phase.?;
        try std.testing.expect(phase >= last);
        last = phase;
    }
    try std.testing.expectEqual(@as(f32, 1), last);
}

test "a thing put away goes out within motion.normal, then draws nothing" {
    config = .{};
    defer config = .{};
    var t = try open();
    defer t.deinit();
    for (0..framesFor(ds.motion.normal) + 1) |_| _ = try step();
    try std.testing.expectEqual(@as(?f32, 1), seen_phase);

    config.shown = false;
    _ = try step();
    // The frame it is put away it is still all there: its first state.
    try std.testing.expectEqual(@as(?f32, 1), seen_phase);
    var frames: usize = 1;
    while (seen_phase != null) : (frames += 1) _ = try step();
    try std.testing.expect(frames <= framesFor(ds.motion.normal));
}

test "a thing reversed half way turns around from where it is" {
    config = .{};
    defer config = .{};
    var t = try open();
    defer t.deinit();
    // Early, while the default curve is still moving fast.
    for (0..3) |_| _ = try step();
    const midway = seen_phase.?;
    try std.testing.expect(midway > 0.2 and midway < 0.8);

    config.shown = false;
    _ = try step();
    // No jump: the way out starts where the way in had got to on this frame
    // (one frame on from the last one shown), never back at either end.
    const turned = seen_phase.?;
    try std.testing.expect(turned >= midway and turned < 0.95);
    _ = try step();
    try std.testing.expect(seen_phase.? < turned);
    // And only the distance left: its share of the duration, not all of it.
    var frames: usize = 2;
    while (seen_phase != null) : (frames += 1) _ = try step();
    const share: i32 = @intFromFloat(@ceil(turned * @as(f32, @floatFromInt(ds.motion.normal))));
    try std.testing.expect(frames <= framesFor(share) + 1);
    try std.testing.expect(frames < framesFor(ds.motion.normal));

    // Turned around again on its way out, it comes back from there.
    config.shown = true;
    for (0..framesFor(ds.motion.normal)) |_| _ = try step();
    config.shown = false;
    for (0..2) |_| _ = try step();
    const going = seen_phase.?;
    try std.testing.expect(going > 0.2 and going < 0.8);
    config.shown = true;
    _ = try step();
    const back = seen_phase.?;
    try std.testing.expect(back <= going and back > 0.05);
    _ = try step();
    try std.testing.expect(seen_phase.? > back);
}

test "under reduced motion a thing is in on the frame it is shown and gone on the frame it is not" {
    config = .{ .shown = false };
    defer config = .{};
    ds.motion.setReduced(true);
    defer ds.motion.setReduced(false);
    var t = try open();
    defer t.deinit();
    _ = try step();
    config.shown = true;
    _ = try step();
    try std.testing.expectEqual(@as(?f32, 1), seen_phase);
    config.shown = false;
    _ = try step();
    try std.testing.expectEqual(@as(?f32, null), seen_phase);
}

test "anim.float under reduced motion is at its target on the first frame and asks for no frame" {
    config = .{ .shown = false };
    defer config = .{};
    var t = try open();
    defer t.deinit();
    for (0..4) |_| _ = try step();
    // With motion, a new target starts from where the value was…
    config.float_target = 1;
    _ = try step();
    try std.testing.expectEqual(@as(f32, 0), seen_float);
    for (0..framesFor(ds.motion.normal) + 1) |_| _ = try step();
    try std.testing.expectEqual(@as(f32, 1), seen_float);
    // …still, it is there at once, and nothing asks for the next frame.
    ds.motion.setReduced(true);
    defer ds.motion.setReduced(false);
    config.float_target = 0;
    const wait = try step();
    try std.testing.expectEqual(@as(f32, 0), seen_float);
    try std.testing.expect(wait == null or wait.? > 0);
}

test "nothing still asks for a frame: a thing at rest or never shown lets the window sleep" {
    config = .{};
    defer config = .{};
    var t = try open();
    defer t.deinit();
    // Moving: every frame asks for the next.
    _ = try step();
    try std.testing.expectEqual(@as(?u32, 0), try step());
    for (0..framesFor(ds.motion.normal) + 2) |_| _ = try step();
    const wait = try step();
    try std.testing.expect(wait == null or wait.? > 0);
}

test "a panel on its way out lets a click through to what is under it" {
    config = .{ .panel = true };
    defer config = .{};
    var t = try open();
    defer t.deinit();
    for (0..framesFor(ds.motion.normal) + 1) |_| _ = try step();
    const center = (try dvui.testing.tagGet("under")).rect.center();

    // In: the panel is over the button and takes the click.
    try clickAt(center);
    try std.testing.expectEqual(@as(usize, 0), under_clicks);
    try std.testing.expectEqual(@as(usize, 1), panel_clicks);

    // Going: still drawn, but the click lands on the button the same frame.
    config.shown = false;
    _ = try step();
    try clickAt(center);
    try std.testing.expect(seen_phase != null);
    try std.testing.expectEqual(@as(usize, 1), under_clicks);
    try std.testing.expectEqual(@as(usize, 1), panel_clicks);
}

test "a panel coming in takes the click on its first frames" {
    config = .{ .panel = true, .shown = false };
    defer config = .{};
    var t = try open();
    defer t.deinit();
    _ = try step();
    const center = (try dvui.testing.tagGet("under")).rect.center();
    config.shown = true;
    _ = try step();
    _ = try step();
    try clickAt(center);
    try std.testing.expect(seen_phase.? < 1);
    try std.testing.expectEqual(@as(usize, 1), panel_clicks);
    try std.testing.expectEqual(@as(usize, 0), under_clicks);
}

test "a panel rises into place on whole physical pixels and lands exactly" {
    config = .{ .panel = true, .shown = false };
    defer config = .{};
    var t = try open();
    defer t.deinit();
    _ = try step();
    config.shown = true;
    _ = try step();
    _ = try step();
    const first = (try dvui.testing.tagGet("panel")).rect;
    try std.testing.expect(first.y > panel_rect.y * dvui.windowNaturalScale());
    try std.testing.expectEqual(@round(first.y), first.y);
    for (0..framesFor(ds.motion.normal)) |_| _ = try step();
    const landed = (try dvui.testing.tagGet("panel")).rect;
    try std.testing.expectEqual(panel_rect.y * dvui.windowNaturalScale(), landed.y);
}

test "a popover fades in from its anchor and is in place within motion.fast" {
    config = .{ .popover = true, .shown = false };
    defer config = .{};
    var t = try open();
    defer t.deinit();
    _ = try step();
    config.shown = true;
    for (0..framesFor(ds.motion.fast) + 2) |_| _ = try step();
    const settled = (try dvui.testing.tagGet("pop")).rect;
    config.shown = false;
    _ = try step();
    _ = try step();
    config.shown = true;
    _ = try step();
    _ = try step();
    _ = try step();
    const early = (try dvui.testing.tagGet("pop")).rect;
    // Below its anchor, it starts nearer the anchor and glides down.
    try std.testing.expect(early.y < settled.y);
    for (0..framesFor(ds.motion.fast)) |_| _ = try step();
    try std.testing.expectEqual(settled.y, (try dvui.testing.tagGet("pop")).rect.y);
}
