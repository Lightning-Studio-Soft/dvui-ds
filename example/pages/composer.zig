//! Composer — the chat input at the bottom of the chat pane.
//!
//! Shared, not copied: `test/chat_screenshots.zig` imports this same file as the
//! `composer_demo` module and renders `states()` at 1.0 and 1.75, so the page the
//! storybook runs and the screenshots the review looks at cannot drift apart.
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("dvui_ds");

var empty_buffer: [256]u8 = @splat(0);
var one_line_buffer: [256]u8 = @splat(0);
var three_line_buffer: [256]u8 = @splat(0);
var busy_buffer: [256]u8 = @splat(0);
var danger_buffer: [256]u8 = @splat(0);
var focused_buffer: [256]u8 = @splat(0);

const one_line = "make the ball red";
const three_lines = "make the ball red\nand have it bounce\ntwice before it stops";

var filled: bool = false;

/// Put the sample text in once, so typing into the storybook is not undone every
/// frame.
fn fill() void {
    if (filled) return;
    filled = true;
    @memcpy(one_line_buffer[0..one_line.len], one_line);
    @memcpy(three_line_buffer[0..three_lines.len], three_lines);
}

/// What a state draws besides its text.
const Extras = struct {
    model: ?[]const u8 = null,
    icon: ?ds.Source = null,
    danger: bool = false,
    tooltip: []const u8 = "",
    /// A toggle chip beside attach, on or off; absent when null.
    toggle: ?bool = null,
    tag: ?[]const u8 = null,
};

/// One labelled composer.
fn state(
    src: std.builtin.SourceLocation,
    caption: []const u8,
    buffer: []u8,
    is_busy: bool,
    extras: Extras,
) void {
    const theme = ds.tokens.current;
    var column = ds.column(src).gap(theme.space_2xs).expand(.horizontal).draw();
    defer column.deinit();
    ds.label(@src(), caption).style(.muted).draw();
    var entry = ds.chat.composer(@src(), buffer).busy(is_busy).placeholder("Ask anything… (@ files, / commands)");
    if (extras.model) |text| entry = entry.modelLabel(text).modelIcon(extras.icon).modelDanger(extras.danger).modelTooltip(extras.tooltip);
    if (extras.toggle) |on| entry = entry.toggle("Web search", on);
    if (extras.tag) |name| entry = entry.tag(name);
    _ = entry.draw();
}

/// The states, one under the other. Used by the page and by the fixtures.
pub fn states() void {
    fill();
    const theme = ds.tokens.current;
    var column = ds.column(@src()).gap(theme.space_lg).expand(.horizontal).draw();
    defer column.deinit();

    state(@src(), "empty", &empty_buffer, false, .{});
    state(@src(), "one line, a model, a toggle chip off", &one_line_buffer, false, .{ .model = "Opus 4.1", .toggle = false });
    state(@src(), "three lines, a glyph for what is on", &three_line_buffer, false, .{ .model = "Plan first · GPT-5.5 · High", .icon = ds.Source.namedIcon("list-checks", ds.icons.list_checks) });
    state(@src(), "danger: nothing asks first", &danger_buffer, false, .{ .model = "Opus 4.1", .danger = true, .icon = ds.Source.namedIcon("shield-off", ds.icons.shield_off), .tooltip = "Every permission prompt is skipped" });
    state(@src(), "busy", &busy_buffer, true, .{ .model = "Opus 4.1" });
    state(@src(), "focused", &focused_buffer, false, .{ .tag = "composer.focused" });
}

pub fn draw() void {
    const theme = ds.tokens.current;
    ds.label(@src(), "Composer").style(.title).draw();
    ds.gap(@src(), theme.space_2xs);
    ds.label(@src(), "A card: the entry on top, full width; under it attach on the left, an optional toggle chip; then the model pill and one round send button (stop while busy) on the right. The send button's tooltip has the keys.").style(.muted).draw();
    ds.gap(@src(), theme.space_md);
    states();
}

/// The same states as a whole-window frame, for the screenshot fixtures.
pub fn frame() !dvui.App.Result {
    var page = dvui.box(@src(), .{}, .{
        .expand = .both,
        .background = true,
        .color_fill = .{ .color = ds.tokens.current.surface_0 },
        .padding = dvui.Rect.all(ds.tokens.current.space_md),
    });
    defer page.deinit();
    states();
    return .ok;
}
