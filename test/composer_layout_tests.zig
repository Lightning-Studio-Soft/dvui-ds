//! The chat composer's geometry and its controls, asserted in numbers.
//!
//! Run: `zig build test`.
//!
//! The composer is a card: the entry on top, full width, and under it one row
//! of controls — attach on the left, then an optional model pill and the round
//! send button on the right. These tests pin that shape at 1.0, 1.75 and 2.0:
//! one control height for the entry's first line and one for the row, a card
//! that is exactly those plus its inset, controls that share a top and a bottom
//! edge, a row that stays on the card's bottom edge as the entry grows, and
//! nothing of the composer drawn outside its card (the key-hint row under it is
//! gone; the hint is the send button's tooltip). The driven tests click each
//! control by the tag a host gives it, the way the editor's pane tests do.
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("dvui_ds");
const lint = @import("ds_lint.zig");

const scales = [_]f32{ 1.0, 1.75, 2.0 };

var buffer: [512]u8 = @splat(0);

/// What the frame draws, set by each test.
const Config = struct {
    model_label: ?[]const u8 = null,
    busy: bool = false,
    danger: bool = false,
    icon: ?ds.Source = null,
    toggle_label: ?[]const u8 = null,
    toggle_on: bool = false,
};
var config: Config = .{};

/// Every result the composer reported since the last `resetSeen`, OR-ed.
var seen: ds.chat.ComposerResult = .{};
var last_anchor: ?dvui.Rect.Natural = null;

fn resetSeen() void {
    seen = .{};
    last_anchor = null;
}

fn setText(text: []const u8) void {
    buffer = @splat(0);
    @memcpy(buffer[0..text.len], text);
}

fn frame() !dvui.App.Result {
    var page = dvui.box(@src(), .{}, .{
        .expand = .both,
        .background = true,
        .color_fill = .{ .color = ds.tokens.current.surface_0 },
        .padding = dvui.Rect.all(8),
    });
    defer page.deinit();
    var composer = ds.chat.composer(@src(), &buffer)
        .tag("composer.entry")
        .attachTag("composer.attach")
        .sendTag("composer.send")
        .modelTag("composer.model")
        .toggleTag("composer.toggle")
        .busy(config.busy);
    if (config.model_label) |text| composer = composer.modelLabel(text).modelIcon(config.icon).modelDanger(config.danger);
    if (config.toggle_label) |text| composer = composer.toggle(text, config.toggle_on);
    const result = composer.draw();
    seen.submitted = seen.submitted or result.submitted;
    seen.interrupted = seen.interrupted or result.interrupted;
    seen.attach_clicked = seen.attach_clicked or result.attach_clicked;
    seen.model_clicked = seen.model_clicked or result.model_clicked;
    seen.toggle_clicked = seen.toggle_clicked or result.toggle_clicked;
    last_anchor = result.model_anchor;
    return .ok;
}

/// Settle a frame at `scale` and hand back the captured widget tree.
fn snapshotAt(scale: f32, logical: dvui.Size) ![]lint.Node {
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = logical.w * scale / 2, .h = logical.h * scale / 2 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    defer t.deinit();
    t.window.content_scale = scale / 2;
    _ = try dvui.testing.step(frame);
    try dvui.testing.settle(frame);

    dvui.debug.captureFrame();
    _ = try dvui.testing.step(frame);
    _ = try dvui.testing.step(frame);
    defer dvui.debug.clearCaptures(std.testing.allocator);

    return lint.snapshot(std.testing.allocator, scale);
}

/// The composer's own widgets, found by structure rather than by line number so
/// the tests survive an edit to the file they are about.
const Parts = struct {
    frame: lint.Node,
    /// The box the entry is drawn in: the frame's first child.
    entry: lint.Node,
    /// The control row: the frame's second child.
    row: lint.Node,
    /// The row's children in order: attach, the spacer, [the model pill], send.
    kids: [5]lint.Node,
    kid_count: usize,

    fn attach(self: Parts) lint.Node {
        return self.kids[0];
    }
    fn send(self: Parts) lint.Node {
        return self.kids[self.kid_count - 1];
    }
};

fn childrenOf(nodes: []const lint.Node, slot: usize, out: []lint.Node) !usize {
    var found: usize = 0;
    for (nodes) |node| {
        const parent = node.parent orelse continue;
        if (parent != slot) continue;
        if (found == out.len) return error.TooManyChildren;
        out[found] = node;
        found += 1;
    }
    return found;
}

fn slotOf(nodes: []const lint.Node, id: u64) ?usize {
    for (nodes, 0..) |node, index| {
        if (node.id == id) return index;
    }
    return null;
}

fn partsOf(nodes: []const lint.Node) !Parts {
    // The frame is the largest widget the composer fills a background with
    // (its buttons, built from `@src()` lines in composer.zig, fill theirs too).
    var frame_index: ?usize = null;
    for (nodes, 0..) |node, index| {
        if (!std.mem.eql(u8, node.src_file, "composer.zig")) continue;
        if (!node.background) continue;
        if (frame_index) |best| {
            if (node.border.w * node.border.h <= nodes[best].border.w * nodes[best].border.h) continue;
        }
        frame_index = index;
    }
    const frame_slot = frame_index orelse return error.FrameNotFound;

    var frame_kids: [2]lint.Node = undefined;
    if (try childrenOf(nodes, frame_slot, &frame_kids) != 2) return error.WrongFrameChildCount;
    const row_slot = slotOf(nodes, frame_kids[1].id) orelse return error.RowNotFound;

    var parts: Parts = .{
        .frame = nodes[frame_slot],
        .entry = frame_kids[0],
        .row = frame_kids[1],
        .kids = undefined,
        .kid_count = 0,
    };
    parts.kid_count = try childrenOf(nodes, row_slot, &parts.kids);
    if (parts.kid_count < 3) return error.WrongRowChildCount;
    return parts;
}

fn isWhole(value: f32) bool {
    return @abs(value - @round(value)) < 0.02;
}

// ─── the shape ───────────────────────────────────────────────────────────────

test "a single-line composer is the entry's line and the control row, plus the card's inset" {
    setText("");
    config = .{};
    for (scales) |scale| {
        const nodes = try snapshotAt(scale, .{ .w = 420, .h = 160 });
        defer std.testing.allocator.free(nodes);
        const parts = try partsOf(nodes);

        const metrics = ds.chat.composerMetrics(scale);
        try std.testing.expectApproxEqAbs(metrics.single_line_height, parts.frame.border.h, 0.05);
        // …and that height is a whole number of physical pixels.
        try std.testing.expect(isWhole(parts.frame.physical.h));
        try std.testing.expect(isWhole(parts.frame.physical.x));
        try std.testing.expect(isWhole(parts.frame.physical.y));
    }
}

test "the entry spans the card's whole width, one control tall, above the control row" {
    setText("");
    config = .{};
    for (scales) |scale| {
        const nodes = try snapshotAt(scale, .{ .w = 420, .h = 160 });
        defer std.testing.allocator.free(nodes);
        const parts = try partsOf(nodes);
        const metrics = ds.chat.composerMetrics(scale);

        try std.testing.expectApproxEqAbs(parts.frame.content.w, parts.entry.border.w, 0.05);
        try std.testing.expectApproxEqAbs(parts.frame.content.x, parts.entry.border.x, 0.05);
        try std.testing.expectApproxEqAbs(metrics.control_height, parts.entry.border.h, 0.05);
        try std.testing.expectApproxEqAbs(parts.entry.border.y + parts.entry.border.h + metrics.row_gap, parts.row.border.y, 0.05);
        try std.testing.expectApproxEqAbs(parts.frame.content.w, parts.row.border.w, 0.05);
    }
}

test "the control row's buttons share a top and a bottom edge, and send is a circle" {
    setText("make the ball red");
    defer setText("");
    config = .{ .model_label = "Opus 4.1" };
    defer config = .{};
    for (scales) |scale| {
        const nodes = try snapshotAt(scale, .{ .w = 420, .h = 160 });
        defer std.testing.allocator.free(nodes);
        const parts = try partsOf(nodes);
        try std.testing.expectEqual(@as(usize, 4), parts.kid_count);

        const height = ds.tokens.current.chrome_control_height;
        for ([_]lint.Node{ parts.attach(), parts.kids[2], parts.send() }) |kid| {
            try std.testing.expectApproxEqAbs(parts.row.border.y, kid.border.y, 0.05);
            try std.testing.expectApproxEqAbs(height, kid.border.h, 0.05);
        }
        try std.testing.expectApproxEqAbs(parts.send().border.h, parts.send().border.w, 0.05);
        // Attach on the left edge, send on the right one.
        try std.testing.expectApproxEqAbs(parts.row.border.x, parts.attach().border.x, 0.05);
        try std.testing.expectApproxEqAbs(parts.row.border.x + parts.row.border.w, parts.send().border.x + parts.send().border.w, 0.05);
        // The pill sits just left of send.
        try std.testing.expect(parts.kids[2].border.x + parts.kids[2].border.w <= parts.send().border.x + 0.05);
    }
}

test "the model pill is drawn only when the host names a model" {
    setText("");
    config = .{};
    const nodes = try snapshotAt(1.0, .{ .w = 420, .h = 160 });
    defer std.testing.allocator.free(nodes);
    const parts = try partsOf(nodes);
    // attach, the spacer, send.
    try std.testing.expectEqual(@as(usize, 3), parts.kid_count);
}

test "the toggle chip sits right after attach, one control tall, and only when set" {
    setText("make the ball red");
    defer setText("");
    for ([_]bool{ false, true }) |on| {
        config = .{ .model_label = "Opus 4.1", .toggle_label = "Plan first", .toggle_on = on };
        defer config = .{};
        for (scales) |scale| {
            const nodes = try snapshotAt(scale, .{ .w = 420, .h = 160 });
            defer std.testing.allocator.free(nodes);
            const parts = try partsOf(nodes);
            // attach, the toggle, the spacer, the model pill, send.
            try std.testing.expectEqual(@as(usize, 5), parts.kid_count);
            const toggle = parts.kids[1];
            const attach = parts.attach();
            try std.testing.expectApproxEqAbs(attach.border.x + attach.border.w + ds.tokens.current.space_2xs, toggle.border.x, 0.05);
            try std.testing.expectApproxEqAbs(parts.row.border.y, toggle.border.y, 0.05);
            try std.testing.expectApproxEqAbs(ds.tokens.current.chrome_control_height, toggle.border.h, 0.05);
            try std.testing.expect(toggle.border.w > toggle.border.h);
        }
    }
}

test "the toggle chip answers a click by its tag, and nothing else does" {
    config = .{ .toggle_label = "Plan first" };
    defer config = .{};
    for ([_]f32{ 1.0, 1.75 }) |scale| {
        setText("");
        var t = try open(scale);
        defer t.deinit();
        try clickTag("composer.toggle");
        try std.testing.expect(seen.toggle_clicked);
        try std.testing.expect(!seen.attach_clicked and !seen.model_clicked and !seen.submitted);
        resetSeen();
        try clickTag("composer.attach");
        try std.testing.expect(!seen.toggle_clicked);
    }
}

test "the control row stays on the card's bottom edge once the entry grows" {
    setText("one\ntwo\nthree");
    defer setText("");
    config = .{};
    for (scales) |scale| {
        const nodes = try snapshotAt(scale, .{ .w = 420, .h = 220 });
        defer std.testing.allocator.free(nodes);
        const parts = try partsOf(nodes);

        const content_bottom = parts.frame.content.y + parts.frame.content.h;
        try std.testing.expectApproxEqAbs(content_bottom, parts.row.border.y + parts.row.border.h, 0.05);
        try std.testing.expectApproxEqAbs(ds.tokens.current.chrome_control_height, parts.send().border.h, 0.05);
        // Three rows of text, so the card is taller than the single-line one.
        const metrics = ds.chat.composerMetrics(scale);
        try std.testing.expect(parts.frame.border.h > metrics.single_line_height + metrics.entry_row);
    }
}

test "nothing of the composer is drawn outside its card: no key-hint row under it" {
    setText("");
    config = .{ .model_label = "Opus 4.1" };
    defer config = .{};
    for (scales) |scale| {
        const nodes = try snapshotAt(scale, .{ .w = 420, .h = 160 });
        defer std.testing.allocator.free(nodes);
        const parts = try partsOf(nodes);
        const card = parts.frame.border;
        for (nodes) |node| {
            if (!std.mem.eql(u8, node.src_file, "composer.zig")) continue;
            try std.testing.expect(node.border.y >= card.y - 0.05);
            try std.testing.expect(node.border.y + node.border.h <= card.y + card.h + 0.05);
        }
    }
}

test "the attach button's glyph is centred in it" {
    setText("");
    config = .{};
    for (scales) |scale| {
        const nodes = try snapshotAt(scale, .{ .w = 420, .h = 160 });
        defer std.testing.allocator.free(nodes);
        const parts = try partsOf(nodes);
        const attach = parts.attach();

        // The glyph is the deepest leaf under the attach control.
        var glyph: ?lint.Node = null;
        for (nodes) |node| {
            if (node.children != 0) continue;
            var cursor = node.parent;
            while (cursor) |slot| : (cursor = nodes[slot].parent) {
                if (nodes[slot].id == attach.id) {
                    glyph = node;
                    break;
                }
            }
        }
        const icon = glyph orelse return error.GlyphNotFound;
        const left = icon.border.x - attach.border.x;
        const right = (attach.border.x + attach.border.w) - (icon.border.x + icon.border.w);
        const top = icon.border.y - attach.border.y;
        const bottom = (attach.border.y + attach.border.h) - (icon.border.y + icon.border.h);
        try std.testing.expectApproxEqAbs(left, right, 0.5);
        try std.testing.expectApproxEqAbs(top, bottom, 0.5);
    }
}

// ─── the controls, clicked by tag ────────────────────────────────────────────

/// A testing window at `scale`, the composer settled and the results reset.
fn open(scale: f32) !dvui.testing {
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = 420 * scale / 2, .h = 160 * scale / 2 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    t.window.content_scale = scale / 2;
    _ = try dvui.testing.step(frame);
    try dvui.testing.settle(frame);
    resetSeen();
    return t;
}

fn clickTag(tag: []const u8) !void {
    try dvui.testing.moveTo(tag);
    _ = try dvui.testing.step(frame);
    try dvui.testing.click(.left);
    _ = try dvui.testing.step(frame);
    _ = try dvui.testing.step(frame);
}

test "send, attach and the model pill answer a click by their tags" {
    config = .{ .model_label = "Opus 4.1" };
    defer config = .{};
    for ([_]f32{ 1.0, 1.75 }) |scale| {
        setText("make the ball red");
        defer setText("");
        var t = try open(scale);
        defer t.deinit();

        try clickTag("composer.attach");
        try std.testing.expect(seen.attach_clicked);
        try std.testing.expect(!seen.submitted and !seen.model_clicked);

        resetSeen();
        try clickTag("composer.model");
        try std.testing.expect(seen.model_clicked);
        try std.testing.expect(!seen.submitted and !seen.attach_clicked);
        // The pill's rect is the anchor a picker opens from, in window
        // logical coordinates.
        const anchor = last_anchor orelse return error.NoAnchor;
        const pill = try dvui.testing.tagGet("composer.model");
        const natural = dvui.windowRectScale().rectFromPhysical(pill.rect);
        try std.testing.expectApproxEqAbs(natural.x, anchor.x, 0.05);
        try std.testing.expectApproxEqAbs(natural.y, anchor.y, 0.05);
        try std.testing.expectApproxEqAbs(natural.w, anchor.w, 0.05);
        try std.testing.expectApproxEqAbs(natural.h, anchor.h, 0.05);

        resetSeen();
        try clickTag("composer.send");
        try std.testing.expect(seen.submitted);
        try std.testing.expect(!seen.attach_clicked and !seen.model_clicked);
    }
}

test "a blank composer's send button does nothing; a busy one is stop and interrupts" {
    setText("   ");
    defer setText("");
    var t = try open(1.75);
    defer t.deinit();
    try clickTag("composer.send");
    try std.testing.expect(!seen.submitted);
    try std.testing.expect(last_anchor == null);

    config = .{ .busy = true };
    defer config = .{};
    _ = try dvui.testing.step(frame);
    resetSeen();
    try clickTag("composer.send");
    try std.testing.expect(seen.interrupted);
    try std.testing.expect(!seen.submitted);
}

// ─── the numbers, without a window ───────────────────────────────────────────

test "composer metrics are whole physical pixels at 1.0, 1.75 and 2.0" {
    for (scales) |scale| {
        const metrics = ds.chat.composerMetrics(scale);
        try std.testing.expect(ds.isSnapped(metrics.single_line_height, scale));
        try std.testing.expect(ds.isSnapped(metrics.control_height, scale));
        try std.testing.expect(ds.isSnapped(metrics.frame_padding, scale));
        try std.testing.expect(ds.isSnapped(metrics.entry_padding_y, scale));
        try std.testing.expect(ds.isSnapped(metrics.entry_row, scale));
        try std.testing.expect(ds.isSnapped(metrics.row_gap, scale));
        // The card is exactly two controls, the gap between them and its own
        // padding and border.
        try std.testing.expectApproxEqAbs(
            metrics.single_line_height,
            2 * metrics.control_height + metrics.row_gap + 2 * (metrics.frame_padding + metrics.border),
            0.0001,
        );
        try std.testing.expectApproxEqAbs(@as(f32, 76), metrics.single_line_height, 0.51);
    }
}

test "the composer's text is the same font as a chat message body" {
    // The composer is where a message is written; it must not read at a
    // different size from the messages above it.
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = 200, .h = 100 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    defer t.deinit();
    const Local = struct {
        fn once() !dvui.App.Result {
            const body = ds.font(ds.tokens.current.font_size_md);
            const entry = ds.chat.composerFont();
            try std.testing.expectApproxEqAbs(body.lineHeight(), entry.lineHeight(), 0.0001);
            try std.testing.expectEqual(body.size, entry.size);
            return .ok;
        }
    };
    _ = try dvui.testing.step(Local.once);
}

test "a pill longer than the row ends in an ellipsis inside the card, beside a whole send button, with its glyph or without" {
    defer config = .{};
    for (scales) |scale| {
        for ([_]?ds.Source{ null, ds.Source.namedIcon("shield-off", ds.icons.shield_off) }) |icon| {
            config = .{ .model_label = "Plan first · Opus 5.6 (1M) with a very long name · Extra high", .icon = icon, .danger = icon != null };
            setText("");
            var t = try dvui.testing.init(.{
                .window_size = .{ .w = 260 * scale / 2, .h = 200 * scale / 2 },
                .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
            });
            defer t.deinit();
            t.window.content_scale = scale / 2;
            _ = try dvui.testing.step(frame);
            try dvui.testing.settle(frame);
            const pill = dvui.tagGet("composer.model") orelse return error.TagNotFound;
            const send = dvui.tagGet("composer.send") orelse return error.TagNotFound;
            const attach = dvui.tagGet("composer.attach") orelse return error.TagNotFound;
            try std.testing.expect(pill.rect.x >= attach.rect.x + attach.rect.w - 0.5);
            try std.testing.expect(pill.rect.x + pill.rect.w <= send.rect.x + 0.5);
            try std.testing.expect(send.rect.x + send.rect.w <= 260 * scale);
            // The button is a whole square: nothing squeezed it.
            try std.testing.expectApproxEqAbs(send.rect.h, send.rect.w, 1);
        }
    }
}

test "the pill in danger opens the menu as it does at rest" {
    defer config = .{};
    config = .{ .model_label = "Opus 5", .danger = true, .icon = ds.Source.namedIcon("shield-off", ds.icons.shield_off) };
    setText("");
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = 420, .h = 200 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    defer t.deinit();
    _ = try dvui.testing.step(frame);
    try dvui.testing.settle(frame);
    resetSeen();
    try dvui.testing.moveTo("composer.model");
    _ = try dvui.testing.step(frame);
    try dvui.testing.click(.left);
    _ = try dvui.testing.step(frame);
    _ = try dvui.testing.step(frame);
    try std.testing.expect(seen.model_clicked);
}
