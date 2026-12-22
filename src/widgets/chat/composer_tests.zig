/// Tests for the composer builder, its key handling and its styling resolvers.
const std = @import("std");
const dvui = @import("dvui");
const widget = @import("composer.zig");
const tokens = @import("../../tokens.zig");
const ds = @import("../../ds.zig");

test "composer builder defaults: placeholder, not busy, no model pill, no tags, id_extra 0" {
    var buffer: [32]u8 = @splat(0);
    const box = widget.composer(@src(), &buffer);
    try std.testing.expectEqualStrings("Ask anything…", box.placeholder_text);
    try std.testing.expect(!box.is_busy);
    try std.testing.expectEqual(@as(?[]const u8, null), box.model_label);
    try std.testing.expectEqual(@as(?[]const u8, null), box.attach_tag);
    try std.testing.expectEqual(@as(?[]const u8, null), box.send_tag);
    try std.testing.expectEqual(@as(?[]const u8, null), box.model_tag);
    try std.testing.expectEqual(@as(usize, 0), box.id_extra);
    try std.testing.expectEqual(@as(usize, 32), box.buffer.len);
}

test "composer setters copy on set" {
    var buffer: [32]u8 = @splat(0);
    const base = widget.composer(@src(), &buffer);
    const styled = base.placeholder("Say…").busy(true).idExtra(2)
        .modelLabel("Opus 4.1").attachTag("c.attach").sendTag("c.send").modelTag("c.model");
    try std.testing.expectEqualStrings("Ask anything…", base.placeholder_text);
    try std.testing.expect(!base.is_busy);
    try std.testing.expectEqual(@as(?[]const u8, null), base.model_label);
    try std.testing.expectEqualStrings("Say…", styled.placeholder_text);
    try std.testing.expect(styled.is_busy);
    try std.testing.expectEqual(@as(usize, 2), styled.id_extra);
    try std.testing.expectEqualStrings("Opus 4.1", styled.model_label.?);
    try std.testing.expectEqualStrings("c.attach", styled.attach_tag.?);
    try std.testing.expectEqualStrings("c.send", styled.send_tag.?);
    try std.testing.expectEqualStrings("c.model", styled.model_tag.?);
}

test "keyIntent: Enter submits, Shift+Enter is a newline" {
    try std.testing.expectEqual(widget.KeyIntent.submit, widget.keyIntent(.enter, .none, false));
    try std.testing.expectEqual(widget.KeyIntent.submit, widget.keyIntent(.kp_enter, .none, true));
    try std.testing.expectEqual(widget.KeyIntent.newline, widget.keyIntent(.enter, .lshift, false));
    try std.testing.expectEqual(widget.KeyIntent.newline, widget.keyIntent(.enter, .rshift, true));
}

test "keyIntent: Esc interrupts only while busy, other keys are ignored" {
    try std.testing.expectEqual(widget.KeyIntent.interrupt, widget.keyIntent(.escape, .none, true));
    try std.testing.expectEqual(widget.KeyIntent.none, widget.keyIntent(.escape, .none, false));
    try std.testing.expectEqual(widget.KeyIntent.none, widget.keyIntent(.a, .none, true));
    try std.testing.expectEqual(widget.KeyIntent.none, widget.keyIntent(.tab, .lshift, true));
}

test "isBlank: whitespace and zero-terminated empty buffers are blank" {
    try std.testing.expect(widget.isBlank(""));
    try std.testing.expect(widget.isBlank("  \n\t "));
    var zeroed: [8]u8 = @splat(0);
    try std.testing.expect(widget.isBlank(&zeroed));
    zeroed[0] = ' ';
    try std.testing.expect(widget.isBlank(&zeroed));
    zeroed[1] = 'x';
    try std.testing.expect(!widget.isBlank(&zeroed));
    try std.testing.expect(!widget.isBlank("hello"));
}

test "frameOpts: surface_2 card, round(radius_lg), border_subtle idle and accent when focused" {
    const theme = tokens.current;
    const idle = widget.frameOpts(false);
    try std.testing.expectEqual(theme.surface_2, idle.color_fill.?.toColor());
    try std.testing.expectEqual(theme.border_subtle, idle.color_border.?.toColor());
    try std.testing.expectEqual(dvui.Corner.Style.round, idle.corners.?.tl.kind);
    try std.testing.expectApproxEqAbs(theme.radius_lg, idle.corners.?.tl.rx, 0.001);
    try std.testing.expectApproxEqAbs(widget.composerMetrics(1.0).border, idle.border.?.x, 0.001);
    try std.testing.expectEqual(dvui.Options.Expand.horizontal, idle.expand.?);

    const focused = widget.frameOpts(true);
    const ring = focused.color_border.?.toColor();
    try std.testing.expectEqual(theme.accent.r, ring.r);
    try std.testing.expectEqual(theme.accent.g, ring.g);
    try std.testing.expectEqual(theme.accent.b, ring.b);
    try std.testing.expect(ring.a < theme.accent.a);
}

test "entryOpts: one row on open, and room to grow to eight" {
    const font = dvui.Font{};
    const metrics = widget.composerMetrics(1.0);
    const opts = widget.entryOpts(font, metrics);
    try std.testing.expectApproxEqAbs(metrics.entry_row * widget.min_rows, opts.min_size_content.?.h, 0.001);
    try std.testing.expect(opts.max_size_content.?.h > metrics.entry_row * (widget.max_rows - 1));
    try std.testing.expectApproxEqAbs(@as(f32, 0), opts.min_size_content.?.w, 0.001);
    try std.testing.expectApproxEqAbs(dvui.max_float_safe, opts.max_size_content.?.w, 0.001);
    try std.testing.expect(!opts.background.?);
    try std.testing.expectEqual(tokens.current.text_primary, opts.color_text.?.toColor());
    // The entry's outer height on one row is exactly one control height: the
    // same as the row of buttons under it.
    try std.testing.expectApproxEqAbs(
        metrics.control_height,
        metrics.entry_row + opts.padding.?.y + opts.padding.?.h,
        0.001,
    );
}

test "composerMetrics: the entry and the control row are one control height each, 76 in total" {
    const theme = tokens.current;
    for ([_]f32{ 1.0, 1.75, 2.0 }) |scale| {
        const metrics = widget.composerMetrics(scale);
        try std.testing.expectApproxEqAbs(theme.chrome_control_height, metrics.control_height, 0.51);
        // Border + padding is one space_sm, so the border's thickness at this
        // scale never changes the composer's height.
        try std.testing.expectApproxEqAbs(theme.space_sm, metrics.frame_padding + metrics.border, 0.51);
        try std.testing.expectApproxEqAbs(theme.space_2xs, metrics.row_gap, 0.51);
        // 8 + 28 (the entry's one line) + 4 + 28 (attach … send) + 8.
        try std.testing.expectApproxEqAbs(@as(f32, 76), metrics.single_line_height, 0.51);
    }
}

test "the send button is a circle one control tall, its glyph the icon-button ratio" {
    const theme = tokens.current;
    for ([_]f32{ 1.0, 1.75, 2.0 }) |scale| {
        const round = widget.sendMetrics(scale);
        try std.testing.expectApproxEqAbs(widget.composerMetrics(scale).control_height, round.outer, 0.0001);
        try std.testing.expectApproxEqAbs(round.outer, round.content + 2 * round.inset, 0.0001);
        try std.testing.expectApproxEqAbs(theme.chrome_control_height * theme.icon_button_ratio, round.content, 0.6);
    }
}

test "sendColors: solid accent with dark ink when it can send, the disabled filled pair when blank" {
    const theme = tokens.current;
    const ready = widget.sendColors(true);
    try std.testing.expectEqual(theme.accent, ready.fill);
    try std.testing.expectEqual(theme.accentHover(), ready.fill_hover);
    try std.testing.expectEqual(theme.accentPressed(), ready.fill_press);
    try std.testing.expectEqual(theme.surface_0, ready.glyph);
    const blank = widget.sendColors(false);
    const off = ds.buttonDisabledColors(.filled);
    try std.testing.expectEqual(off.fill, blank.fill);
    try std.testing.expectEqual(off.fill, blank.fill_hover);
    try std.testing.expectEqual(off.label, blank.glyph);
}

test "wrapOpts: pins min and max width to the natural width, height unbounded" {
    const opts = widget.wrapOpts(120);
    try std.testing.expectApproxEqAbs(@as(f32, 120), opts.min_size_content.?.w, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 120), opts.max_size_content.?.w, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 0), opts.min_size_content.?.h, 0.001);
    try std.testing.expectApproxEqAbs(dvui.max_float_safe, opts.max_size_content.?.h, 0.001);
    try std.testing.expectEqual(dvui.Options.Expand.horizontal, opts.expand.?);
}

test "the key hints: Send names its two keys, Stop says what it does, its key and that Enter still sends" {
    try std.testing.expect(std.mem.find(u8, widget.hint_text, "Enter to send") != null);
    try std.testing.expect(std.mem.find(u8, widget.hint_text, "Shift+Enter") != null);
    // Esc does nothing while there is nothing to stop.
    try std.testing.expect(std.mem.find(u8, widget.hint_text, "Esc") == null);
    try std.testing.expect(std.mem.find(u8, widget.stop_hint, "Stop") != null);
    try std.testing.expect(std.mem.find(u8, widget.stop_hint, "Esc") != null);
    try std.testing.expect(std.mem.find(u8, widget.stop_hint, "Enter still sends") != null);
    try std.testing.expectEqualStrings("Attach files", widget.attach_tooltip);
}

test "the pill's glyph, danger tint and tooltip are absent until set, and their setters copy on set" {
    var buffer: [32]u8 = @splat(0);
    const base = widget.composer(@src(), &buffer).modelLabel("Opus 5");
    try std.testing.expect(base.model_icon == null);
    try std.testing.expect(!base.model_danger);
    try std.testing.expectEqualStrings("", base.model_tooltip);
    const set = base.modelIcon(ds.Source.namedIcon("shield-off", ds.icons.shield_off)).modelDanger(true).modelTooltip("Nothing asks first");
    try std.testing.expect(base.model_icon == null and !base.model_danger);
    try std.testing.expect(set.model_icon != null and set.model_danger);
    try std.testing.expectEqualStrings("Nothing asks first", set.model_tooltip);
}

test "pillColors: a ghost at rest, the danger tint in danger, whose words read at 4.5:1 at rest and under the pointer" {
    const theme = tokens.current;
    const calm = widget.pillColors(false);
    try std.testing.expectEqual(dvui.Color.transparent, calm.fill);
    try std.testing.expectEqual(theme.text_secondary, calm.text);
    const danger = widget.pillColors(true);
    try std.testing.expect(!std.meta.eql(dvui.Color.transparent, danger.fill));
    try std.testing.expect(danger.fill.r > danger.fill.g and danger.fill.r > danger.fill.b);
    try std.testing.expect(ds.contrastRatio(danger.text, danger.fill) >= 4.5);
    try std.testing.expect(ds.contrastRatio(danger.text, danger.fill_hover) >= 4.5);
}

test "the toggle chip is absent until set, and its setters copy on set" {
    var buffer: [32]u8 = @splat(0);
    const base = widget.composer(@src(), &buffer);
    try std.testing.expectEqual(@as(?[]const u8, null), base.toggle_label);
    try std.testing.expect(!base.toggle_on);
    try std.testing.expectEqual(@as(?[]const u8, null), base.toggle_tag);
    const set = base.toggle("Plan first", true).toggleTag("c.toggle");
    try std.testing.expectEqual(@as(?[]const u8, null), base.toggle_label);
    try std.testing.expectEqualStrings("Plan first", set.toggle_label.?);
    try std.testing.expect(set.toggle_on);
    try std.testing.expectEqualStrings("c.toggle", set.toggle_tag.?);
    const off = set.toggle("Plan first", false);
    try std.testing.expect(set.toggle_on);
    try std.testing.expect(!off.toggle_on);
}

test "toggleColors: ghost and muted when off, the tonal accent when on" {
    const theme = tokens.current;
    const off = widget.toggleColors(false);
    try std.testing.expectEqual(dvui.Color.transparent, off.fill);
    try std.testing.expectEqual(theme.text_muted, off.text);
    const on = widget.toggleColors(true);
    try std.testing.expectEqual(theme.accentSoft(), on.fill);
    try std.testing.expectEqual(theme.accentSoftHover(), on.fill_hover);
    try std.testing.expectEqual(theme.accentOnSoft(), on.text);
}
