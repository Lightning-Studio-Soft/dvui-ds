//! `ds.popover` laid out and driven through dvui's testing backend.
//!
//! Run: `zig build test`.
//!
//! Where the card lands for an anchor (below it, left edges together, inside
//! the window, above it when there is no room below), how tall it is (its
//! content, capped at `maxHeight`), that its edges are whole physical pixels at
//! 1.0, 1.75 and 2.0, that it is drawn over the page (a click on it does not
//! reach the widget under it), that it takes the keyboard when it opens, and
//! when it reports `dismissed()`.
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("dvui_ds");

const scales = [_]f32{ 1.0, 1.75, 2.0 };
const window_logical: dvui.Size = .{ .w = 480, .h = 360 };

/// What the frame draws, set by each test.
const Config = struct {
    open: bool = true,
    anchor: dvui.Rect = .{ .x = 40, .y = 30, .w = 80, .h = 28 },
    content_height: f32 = 100,
    width: f32 = 240,
    max_height: f32 = 480,
    /// A button under the card's area, drawn on the page.
    under: dvui.Rect = .{ .x = 60, .y = 90, .w = 120, .h = 40 },
};
var config: Config = .{};

var dismissed_seen = false;
var under_clicked = false;
var anchor_clicked = false;

fn resetSeen() void {
    dismissed_seen = false;
    under_clicked = false;
    anchor_clicked = false;
}

fn frame() !dvui.App.Result {
    var page = dvui.box(@src(), .{}, .{
        .expand = .both,
        .background = true,
        .color_fill = .{ .color = ds.tokens.current.surface_0 },
        .margin = dvui.Rect.all(0),
        .padding = dvui.Rect.all(0),
    });
    defer page.deinit();

    var anchor_button: dvui.ButtonWidget = undefined;
    anchor_button.init(@src(), .{}, .{ .rect = config.anchor, .tag = "anchor", .margin = dvui.Rect.all(0), .padding = dvui.Rect.all(0) });
    anchor_button.processEvents();
    if (anchor_button.clicked()) anchor_clicked = true;
    const anchor_natural: dvui.Rect.Natural = .cast(dvui.windowRectScale().rectFromPhysical(anchor_button.data().borderRectScale().r));
    anchor_button.deinit();

    var under_button: dvui.ButtonWidget = undefined;
    under_button.init(@src(), .{}, .{ .rect = config.under, .tag = "under", .margin = dvui.Rect.all(0), .padding = dvui.Rect.all(0) });
    under_button.processEvents();
    if (under_button.clicked()) under_clicked = true;
    under_button.deinit();

    if (config.open) {
        var pop = ds.popover(@src()).anchor(anchor_natural).width(config.width).maxHeight(config.max_height).tag("pop").open();
        defer pop.deinit();
        _ = dvui.box(@src(), .{}, .{
            .expand = .horizontal,
            .min_size_content = .{ .w = 10, .h = config.content_height },
            .tag = "pop.content",
        }).deinit();
        if (pop.dismissed()) dismissed_seen = true;
    }
    return .ok;
}

fn open(scale: f32) !dvui.testing {
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = window_logical.w * scale / 2, .h = window_logical.h * scale / 2 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    t.window.content_scale = scale / 2;
    _ = try dvui.testing.step(frame);
    try dvui.testing.settle(frame);
    resetSeen();
    return t;
}

fn natural(tag: []const u8) !dvui.Rect.Natural {
    const data = try dvui.testing.tagGet(tag);
    return .cast(dvui.windowRectScale().rectFromPhysical(data.rect));
}

/// One physical pixel, in window natural px: the slack a snapped edge has.
fn onePixel() f32 {
    return 1 / dvui.windowNaturalScale();
}

fn clickAt(point: dvui.Point.Physical) !void {
    _ = try dvui.currentWindow().addEventMouseMotion(.{ .pt = point });
    _ = try dvui.testing.step(frame);
    try dvui.testing.click(.left);
    _ = try dvui.testing.step(frame);
    _ = try dvui.testing.step(frame);
}

fn isWhole(value: f32) bool {
    return @abs(value - @round(value)) < 0.01;
}

test "a popover hangs below its anchor, left edges together, as tall as its content" {
    config = .{};
    defer config = .{};
    const theme = ds.tokens.current;
    for (scales) |scale| {
        var t = try open(scale);
        defer t.deinit();
        const anchor = try natural("anchor");
        const card = try natural("pop");
        const slack = onePixel();
        try std.testing.expectApproxEqAbs(anchor.x, card.x, slack);
        try std.testing.expectApproxEqAbs(anchor.y + anchor.h + theme.space_2xs, card.y, slack);
        try std.testing.expectApproxEqAbs(config.width, card.w, slack);
        // The content and one `space_sm` of inset (border and padding) above
        // and below it.
        try std.testing.expectApproxEqAbs(config.content_height + 2 * theme.space_sm, card.h, 2 * slack);
        const physical = (try dvui.testing.tagGet("pop")).rect;
        for ([_]f32{ physical.x, physical.y, physical.w, physical.h }) |edge| try std.testing.expect(isWhole(edge));
    }
}

test "a popover is never taller than maxHeight; its content is cut at the card" {
    config = .{ .content_height = 400, .max_height = 200 };
    defer config = .{};
    for (scales) |scale| {
        var t = try open(scale);
        defer t.deinit();
        const card = try natural("pop");
        try std.testing.expectApproxEqAbs(@as(f32, 200), card.h, onePixel());
    }
}

test "a popover with no room below its anchor opens above it" {
    config = .{ .anchor = .{ .x = 40, .y = 300, .w = 80, .h = 28 } };
    defer config = .{};
    const theme = ds.tokens.current;
    for (scales) |scale| {
        var t = try open(scale);
        defer t.deinit();
        const anchor = try natural("anchor");
        const card = try natural("pop");
        try std.testing.expectApproxEqAbs(anchor.y - theme.space_2xs, card.y + card.h, onePixel());
    }
}

test "a popover near the window's right edge is pulled back inside the margin" {
    config = .{ .anchor = .{ .x = 400, .y = 30, .w = 60, .h = 28 } };
    defer config = .{};
    const theme = ds.tokens.current;
    for (scales) |scale| {
        var t = try open(scale);
        defer t.deinit();
        const card = try natural("pop");
        const window = dvui.windowRect();
        try std.testing.expectApproxEqAbs(window.x + window.w - theme.space_sm, card.x + card.w, onePixel());
    }
}

test "a popover is drawn over the page: a click on it does not reach the widget under it" {
    config = .{};
    defer config = .{};
    var t = try open(1.75);
    defer t.deinit();
    const under = (try dvui.testing.tagGet("under")).rect;
    const card = (try dvui.testing.tagGet("pop")).rect;
    try std.testing.expect(card.contains(under.center()));
    try clickAt(under.center());
    try std.testing.expect(!under_clicked);
    try std.testing.expect(!dismissed_seen);

    // Closed, the same click lands on it.
    config.open = false;
    _ = try dvui.testing.step(frame);
    try clickAt(under.center());
    try std.testing.expect(under_clicked);
}

test "a popover takes the keyboard on the frame it opens" {
    config = .{ .open = false };
    defer config = .{};
    var t = try open(1.0);
    defer t.deinit();
    config.open = true;
    _ = try dvui.testing.step(frame);
    _ = try dvui.testing.step(frame);
    const card = try dvui.testing.tagGet("pop");
    try std.testing.expectEqual(card.id, dvui.focusedSubwindowId());
}

test "dismissed: a click outside the card and off the anchor, or Esc; not a click on either" {
    config = .{};
    defer config = .{};
    for ([_]f32{ 1.0, 1.75 }) |scale| {
        var t = try open(scale);
        defer t.deinit();

        try clickAt((try dvui.testing.tagGet("pop.content")).rect.center());
        try std.testing.expect(!dismissed_seen);

        try clickAt((try dvui.testing.tagGet("anchor")).rect.center());
        try std.testing.expect(!dismissed_seen);
        try std.testing.expect(anchor_clicked);

        const window = dvui.windowRectScale().r;
        try clickAt(.{ .x = window.x + window.w - 4, .y = window.y + window.h - 4 });
        try std.testing.expect(dismissed_seen);

        resetSeen();
        try dvui.testing.pressKey(.escape, .none);
        _ = try dvui.testing.step(frame);
        _ = try dvui.testing.step(frame);
        try std.testing.expect(dismissed_seen);
    }
}

test "a card of a fractional width still lands on whole physical pixels" {
    config = .{ .width = 241.3, .anchor = .{ .x = 41, .y = 30, .w = 80, .h = 28 } };
    defer config = .{};
    for (scales) |scale| {
        var t = try open(scale);
        defer t.deinit();
        const physical = (try dvui.testing.tagGet("pop")).rect;
        for ([_]f32{ physical.x, physical.y, physical.x + physical.w, physical.y + physical.h }) |edge| try std.testing.expect(isWhole(edge));
    }
}
