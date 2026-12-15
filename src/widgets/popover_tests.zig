/// Tests for the popover builder, its placement and its card styling.
const std = @import("std");
const dvui = @import("dvui");
const widget = @import("popover.zig");
const tokens = @import("../tokens.zig");

const window: dvui.Rect.Natural = .{ .x = 0, .y = 0, .w = 800, .h = 600 };

fn expectRect(want: dvui.Rect.Natural, got: dvui.Rect.Natural) !void {
    try std.testing.expectApproxEqAbs(want.x, got.x, 0.001);
    try std.testing.expectApproxEqAbs(want.y, got.y, 0.001);
    try std.testing.expectApproxEqAbs(want.w, got.w, 0.001);
    try std.testing.expectApproxEqAbs(want.h, got.h, 0.001);
}

test "popover builder defaults: no anchor, 320 wide, 480 at most, space_sm inside, untagged" {
    const pop = widget.popover(@src());
    try expectRect(.{}, pop.anchor_rect);
    try std.testing.expectApproxEqAbs(@as(f32, 320), pop.width_val, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 480), pop.max_height_val, 0.001);
    try std.testing.expectApproxEqAbs(tokens.current.space_sm, pop.padding_val, 0.001);
    try std.testing.expectEqual(@as(?[]const u8, null), pop.tag_val);
    try std.testing.expectEqual(@as(usize, 0), pop.id_extra);
}

test "popover setters copy on set" {
    const base = widget.popover(@src());
    const anchor: dvui.Rect.Natural = .{ .x = 10, .y = 20, .w = 30, .h = 28 };
    const set = base.anchor(anchor).width(520).maxHeight(400).padding(0).tag("picker").idExtra(3);
    try expectRect(.{}, base.anchor_rect);
    try std.testing.expectApproxEqAbs(@as(f32, 320), base.width_val, 0.001);
    try expectRect(anchor, set.anchor_rect);
    try std.testing.expectApproxEqAbs(@as(f32, 520), set.width_val, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 400), set.max_height_val, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 0), set.padding_val, 0.001);
    try std.testing.expectEqualStrings("picker", set.tag_val.?);
    try std.testing.expectEqual(@as(usize, 3), set.id_extra);
}

test "popoverRect: below the anchor, its left edge on the anchor's, one space_2xs under it" {
    const theme = tokens.current;
    const anchor: dvui.Rect.Natural = .{ .x = 100, .y = 50, .w = 80, .h = 28 };
    const placed = widget.popoverRect(anchor, .{ .w = 300, .h = 200 }, window);
    try expectRect(.{ .x = 100, .y = 78 + theme.space_2xs, .w = 300, .h = 200 }, placed);
}

test "popoverRect: clamped inside the window with a space_sm margin on either side" {
    const margin = tokens.current.space_sm;
    const near_right = widget.popoverRect(.{ .x = 700, .y = 50, .w = 80, .h = 28 }, .{ .w = 300, .h = 200 }, window);
    try std.testing.expectApproxEqAbs(800 - margin - 300, near_right.x, 0.001);
    const near_left = widget.popoverRect(.{ .x = 2, .y = 50, .w = 80, .h = 28 }, .{ .w = 300, .h = 200 }, window);
    try std.testing.expectApproxEqAbs(margin, near_left.x, 0.001);
    // Wider than the window: as wide as the window lets it be, from the margin.
    const too_wide = widget.popoverRect(.{ .x = 300, .y = 50, .w = 80, .h = 28 }, .{ .w = 900, .h = 200 }, window);
    try std.testing.expectApproxEqAbs(margin, too_wide.x, 0.001);
    try std.testing.expectApproxEqAbs(800 - 2 * margin, too_wide.w, 0.001);
}

test "popoverRect: flips above the anchor when there is no room below" {
    const theme = tokens.current;
    const anchor: dvui.Rect.Natural = .{ .x = 100, .y = 500, .w = 80, .h = 28 };
    const placed = widget.popoverRect(anchor, .{ .w = 300, .h = 200 }, window);
    try expectRect(.{ .x = 100, .y = 500 - theme.space_2xs - 200, .w = 300, .h = 200 }, placed);
}

test "popoverRect: with room on neither side, the roomier side, cut to fit inside the margin" {
    const theme = tokens.current;
    const small: dvui.Rect.Natural = .{ .x = 0, .y = 0, .w = 800, .h = 300 };
    // 92 px over the anchor, 172 under it: below wins and is cut to its room.
    const low_room = widget.popoverRect(.{ .x = 40, .y = 100, .w = 80, .h = 28 }, .{ .w = 300, .h = 280 }, small);
    const top = 128 + theme.space_2xs;
    try expectRect(.{ .x = 40, .y = top, .w = 300, .h = 300 - theme.space_sm - top }, low_room);
    // The other way round: above wins, from the top margin down to the gap.
    const high_room = widget.popoverRect(.{ .x = 40, .y = 180, .w = 80, .h = 28 }, .{ .w = 300, .h = 280 }, small);
    try expectRect(.{ .x = 40, .y = theme.space_sm, .w = 300, .h = 180 - theme.space_2xs - theme.space_sm }, high_room);
}

test "cardOpts: surface_2, a subtle border, radius_lg and the dialog step of the shadow scale" {
    const theme = tokens.current;
    const opts = widget.cardOpts(1.0, 1.0, theme.space_sm);
    try std.testing.expectEqual(theme.surface_2, opts.color_fill.?.toColor());
    try std.testing.expectEqual(theme.border_subtle, opts.color_border.?.toColor());
    try std.testing.expectApproxEqAbs(theme.radius_lg, opts.corners.?.tl.rx, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 1), opts.border.?.x, 0.001);
    try std.testing.expectApproxEqAbs(theme.space_sm - 1, opts.padding.?.x, 0.001);
    const shadow = opts.box_shadow.?;
    try std.testing.expectApproxEqAbs(theme.elevation_3_offset, shadow.offset.y, 0.001);
    try std.testing.expectApproxEqAbs(theme.elevation_3_fade, shadow.fade, 0.001);
    try std.testing.expect(opts.background.?);
}

test "snapRect: every edge of a placed card lands on a whole physical pixel" {
    for ([_]f32{ 1.0, 1.25, 1.75, 2.0 }) |scale| {
        const snapped = widget.snapRect(.{ .x = 100.3, .y = 51.7, .w = 299.9, .h = 200.2 }, scale);
        for ([_]f32{ snapped.x, snapped.y, snapped.x + snapped.w, snapped.y + snapped.h }) |edge| {
            const physical = edge * scale;
            try std.testing.expectApproxEqAbs(@round(physical), physical, 0.01);
        }
    }
}
