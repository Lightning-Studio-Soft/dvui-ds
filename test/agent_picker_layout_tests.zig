//! `ds.chat.agentPicker` driven through dvui's testing backend, by the tags a
//! host's tests press.
//!
//! Run: `zig build test`.
//!
//! Every part is there and tagged; a click on a row reports its index in the
//! slice passed; "Show more" reveals the hidden models; typing goes to the
//! search with no click first, filters on label or detail, and keeps going there
//! after a row was clicked; Up, Down and Enter pick through the visible rows
//! (wrapping), Left and Right stay with the search; Esc and a click outside
//! close; the card is never taller than `maxHeight`, and its rows are whole
//! physical pixels tall at 1.0, 1.75 and 2.0.
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("dvui_ds");

const lint = @import("ds_lint.zig");
const Picker = ds.chat.AgentPicker;

const providers = [_]Picker.Provider{
    .{ .name = "Claude Code", .icon = ds.Source.namedIcon("sparkles", ds.icons.sparkles) },
    .{ .name = "Codex CLI", .icon = ds.Source.namedIcon("terminal", ds.icons.terminal) },
    .{ .name = "Gemini CLI", .installed = false },
};
const models = [_]Picker.Model{
    .{ .label = "gpt-5.5", .detail = "Frontier model for complex coding work", .checked = true },
    .{ .label = "gpt-5.5-mini", .detail = "Faster and cheaper for everyday edits" },
    .{ .label = "gpt-5.5-codex", .detail = "Tuned for long agentic runs" },
    .{ .label = "o4-mini", .detail = "Small reasoning model" },
    .{ .label = "gpt-4.1", .detail = "Older, very wide context", .hidden = true },
    .{ .label = "codex-mini-latest", .hidden = true },
};
const efforts = [_]Picker.Effort{
    .{ .label = "Minimal" }, .{ .label = "Low" }, .{ .label = "Medium", .checked = true }, .{ .label = "High" }, .{ .label = "Extra high" },
};
const modes = [_]Picker.Mode{ .{ .label = "Ask first", .checked = true }, .{ .label = "Skip prompts", .danger = true } };

const scales = [_]f32{ 1.0, 1.75, 2.0 };
const window_logical: dvui.Size = .{ .w = 640, .h = 560 };

var open_flag = true;
var max_height: f32 = ds.chat.agentPickerDefaultMaxHeight;
var picker_width: f32 = ds.chat.agentPickerDefaultWidth;
var search: [64]u8 = @splat(0);
var show_more = false;
var last_action: Picker.Action = .none;
var action_count: usize = 0;

fn reset() void {
    open_flag = true;
    max_height = ds.chat.agentPickerDefaultMaxHeight;
    picker_width = ds.chat.agentPickerDefaultWidth;
    search = @splat(0);
    show_more = false;
    last_action = .none;
    action_count = 0;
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
    var anchor_box = dvui.box(@src(), .{}, .{ .rect = .{ .x = 20, .y = 20, .w = 80, .h = 28 }, .tag = "anchor" });
    const anchor: dvui.Rect.Natural = .cast(dvui.windowRectScale().rectFromPhysical(anchor_box.data().borderRectScale().r));
    anchor_box.deinit();
    if (!open_flag) return .ok;

    const action = ds.chat.agentPicker(@src())
        .anchor(anchor)
        .maxHeight(max_height)
        .width(picker_width)
        .providers(&providers, 1)
        .title("Codex CLI")
        .subtitle("0.160.0 · bundled list")
        .notice("Models come from the list bundled with this version. A change applies from the next turn.")
        .search(&search)
        .models(&models, &show_more)
        .efforts(&efforts, "gpt-5.5")
        .modes(&modes, "Edits stay in this project")
        .draw();
    if (action != .none) {
        last_action = action;
        action_count += 1;
    }
    return .ok;
}

fn open(scale: f32) !dvui.testing {
    reset();
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = window_logical.w * scale / 2, .h = window_logical.h * scale / 2 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    t.window.content_scale = scale / 2;
    _ = try dvui.testing.step(frame);
    try dvui.testing.settle(frame);
    last_action = .none;
    action_count = 0;
    return t;
}

fn steps(count: usize) !void {
    for (0..count) |_| _ = try dvui.testing.step(frame);
}

fn clickTag(tag: []const u8) !void {
    try dvui.testing.moveTo(tag);
    try steps(1);
    try dvui.testing.click(.left);
    try steps(2);
}

fn press(code: dvui.enums.Key) !void {
    try dvui.testing.pressKey(code, .none);
    try steps(2);
}

fn typeText(text: []const u8) !void {
    try dvui.testing.writeText(text);
    try steps(2);
}

fn present(tag: []const u8) bool {
    return dvui.tagGet(tag) != null;
}

fn query() []const u8 {
    return std.mem.sliceTo(&search, 0);
}

test "every part of the picker is there, by its tag" {
    var t = try open(1.75);
    defer t.deinit();
    for ([_][]const u8{
        "agent-picker",         "agent-picker.provider.0", "agent-picker.provider.1", "agent-picker.provider.2",
        "agent-picker.search",  "agent-picker.model.0",    "agent-picker.model.1",    "agent-picker.model.2",
        "agent-picker.model.3", "agent-picker.more",       "agent-picker.effort.0",   "agent-picker.effort.4",
        "agent-picker.mode.0",  "agent-picker.mode.1",
    }) |tag| {
        if (!present(tag)) {
            std.debug.print("missing {s}\n", .{tag});
            return error.TagNotFound;
        }
    }
    // Hidden models wait behind Show more.
    try std.testing.expect(!present("agent-picker.model.4"));
    try std.testing.expect(!present("agent-picker.model.5"));
}

test "a click on a row reports its index in the slice passed" {
    for ([_]f32{ 1.0, 1.75 }) |scale| {
        var t = try open(scale);
        defer t.deinit();
        try clickTag("agent-picker.model.2");
        try std.testing.expectEqual(Picker.Action{ .model = 2 }, last_action);
        try clickTag("agent-picker.effort.3");
        try std.testing.expectEqual(Picker.Action{ .effort = 3 }, last_action);
        try clickTag("agent-picker.mode.1");
        try std.testing.expectEqual(Picker.Action{ .mode = 1 }, last_action);
        try clickTag("agent-picker.provider.2");
        try std.testing.expectEqual(Picker.Action{ .provider = 2 }, last_action);
        try std.testing.expectEqual(@as(usize, 4), action_count);
    }
}

test "Show more sets the caller's flag and lists the hidden models" {
    var t = try open(1.75);
    defer t.deinit();
    try clickTag("agent-picker.more");
    try std.testing.expect(show_more);
    try steps(2);
    try std.testing.expect(present("agent-picker.model.4"));
    try std.testing.expect(present("agent-picker.model.5"));
    try std.testing.expect(!present("agent-picker.more"));
    try std.testing.expectEqual(@as(usize, 0), action_count);
}

test "typing searches with no click first, on label or detail, any case" {
    var t = try open(1.75);
    defer t.deinit();
    try typeText("MINI");
    try std.testing.expectEqualStrings("MINI", query());
    try std.testing.expect(present("agent-picker.model.1"));
    try std.testing.expect(present("agent-picker.model.3"));
    // A hidden model the search finds is listed.
    try std.testing.expect(present("agent-picker.model.5"));
    try std.testing.expect(!present("agent-picker.model.0"));
    try std.testing.expect(!present("agent-picker.more"));

    search = @splat(0);
    try steps(2);
    try typeText("agentic");
    try std.testing.expect(present("agent-picker.model.2"));
    try std.testing.expect(!present("agent-picker.model.1"));

    search = @splat(0);
    try steps(2);
    try typeText("zzz");
    for (0..models.len) |index| try std.testing.expect(!present(ds.chat.agentPickerModelTags[index]));
}

test "typing still goes to the search after a row took the click" {
    var t = try open(1.0);
    defer t.deinit();
    try clickTag("agent-picker.effort.1");
    try clickTag("agent-picker.provider.0");
    try typeText("o4");
    try std.testing.expectEqualStrings("o4", query());
}

test "Up and Down move through the visible rows and wrap; Enter picks" {
    for ([_]f32{ 1.0, 1.75 }) |scale| {
        var t = try open(scale);
        defer t.deinit();
        // The highlight starts on the checked model (row 0).
        try press(.down);
        try press(.enter);
        try std.testing.expectEqual(Picker.Action{ .model = 1 }, last_action);
        try press(.up);
        try press(.up);
        try press(.enter);
        // From row 1: up to row 0, then round to the last visible row.
        try std.testing.expectEqual(Picker.Action{ .model = 3 }, last_action);
        try std.testing.expectEqual(@as(usize, 2), action_count);
    }
}

test "Enter after a search picks the first match, by its index in the slice" {
    var t = try open(1.75);
    defer t.deinit();
    try typeText("codex");
    try press(.enter);
    try std.testing.expectEqual(Picker.Action{ .model = 2 }, last_action);
}

test "Left and Right stay with the search field" {
    var t = try open(1.0);
    defer t.deinit();
    try typeText("ab");
    try press(.left);
    try typeText("X");
    try std.testing.expectEqualStrings("aXb", query());
    try press(.right);
    try typeText("Y");
    try std.testing.expectEqualStrings("aXbY", query());
    try std.testing.expectEqual(@as(usize, 0), action_count);
}

test "Esc closes, and so does a click outside the card" {
    var t = try open(1.75);
    defer t.deinit();
    try press(.escape);
    try std.testing.expectEqual(Picker.Action.close, last_action);

    last_action = .none;
    const window = dvui.windowRectScale().r;
    _ = try dvui.currentWindow().addEventMouseMotion(.{ .pt = .{ .x = window.x + window.w - 4, .y = window.y + window.h - 4 } });
    try steps(1);
    try dvui.testing.click(.left);
    try steps(2);
    try std.testing.expectEqual(Picker.Action.close, last_action);
}

test "the card is never taller than maxHeight; the footer stays in it" {
    for (scales) |scale| {
        var t = try open(scale);
        defer t.deinit();
        max_height = 300;
        try dvui.testing.settle(frame);
        const card: dvui.Rect.Natural = .cast(dvui.windowRectScale().rectFromPhysical((try dvui.testing.tagGet("agent-picker")).rect));
        try std.testing.expect(card.h <= 300 + 0.01);
        const mode = (try dvui.testing.tagGet("agent-picker.mode.0")).rect;
        const card_physical = (try dvui.testing.tagGet("agent-picker")).rect;
        try std.testing.expect(mode.y + mode.h <= card_physical.y + card_physical.h + 0.01);
    }
}

test "model rows are one control, or two lines and their inset, in whole physical pixels" {
    const theme = ds.tokens.current;
    for (scales) |scale| {
        var t = try open(scale);
        defer t.deinit();
        const row = (try dvui.testing.tagGet("agent-picker.model.1")).rect;
        const logical = row.h / (scale);
        try std.testing.expectApproxEqAbs(theme.line_height_md + theme.line_height_xs + 2 * theme.space_2xs, logical, 0.05);
        try std.testing.expect(@abs(row.h - @round(row.h)) < 0.01);
        try std.testing.expect(@abs(row.y - @round(row.y)) < 0.01);
        const effort = (try dvui.testing.tagGet("agent-picker.effort.0")).rect;
        try std.testing.expectApproxEqAbs(theme.chrome_control_height, effort.h / scale, 0.05);
        const segment = (try dvui.testing.tagGet("agent-picker.mode.0")).rect;
        try std.testing.expect(@abs(segment.h - @round(segment.h)) < 0.01);
    }
}

test "a check mark ends its row, in a narrow picker too; the search glyph starts the field, before the entry" {
    const theme = ds.tokens.current;
    for (scales) |scale| {
        for ([_]f32{ ds.chat.agentPickerDefaultWidth, 300 }) |width| {
            var t = try open(scale);
            defer t.deinit();
            picker_width = width;
            try dvui.testing.settle(frame);
            dvui.debug.captureFrame();
            try steps(2);
            defer dvui.debug.clearCaptures(std.testing.allocator);
            const nodes = try lint.snapshot(std.testing.allocator, scale);
            defer std.testing.allocator.free(nodes);

            const row = (try dvui.testing.tagGet(ds.chat.agentPickerModelTags[0])).rect;
            const entry = (try dvui.testing.tagGet("agent-picker.search")).rect;
            var check: ?dvui.Rect.Physical = null;
            var glyph: ?dvui.Rect.Physical = null;
            // An icon is a childless glyph-sized square (icons have no name).
            const glyph_size = theme.chrome_control_height * theme.icon_button_ratio;
            for (nodes) |node| {
                if (node.children != 0 or !std.mem.endsWith(u8, node.src_file, "agent_picker.zig")) continue;
                if (@abs(node.border.w - glyph_size) > 0.5 or @abs(node.border.h - glyph_size) > 0.5) continue;
                const box = node.physical;
                const middle = box.y + box.h / 2;
                if (box.x < row.x or box.x + box.w > row.x + row.w) continue;
                if (middle > row.y and middle < row.y + row.h) check = box;
                if (middle > entry.y and middle < entry.y + entry.h) glyph = box;
            }
            const mark = check orelse return error.NoCheckMark;
            const search_glyph = glyph orelse return error.NoSearchGlyph;
            try std.testing.expectApproxEqAbs(row.x + row.w - theme.space_sm * scale, mark.x + mark.w, 0.5 + scale);
            try std.testing.expect(search_glyph.x + search_glyph.w <= entry.x + 0.5);
            try std.testing.expect(search_glyph.x - row.x <= theme.space_sm * scale + 0.5);
        }
    }
}

test "the footer note sits right of the modes, and under them, whole, when the row has no room" {
    const theme = ds.tokens.current;
    const note_text = "Edits stay in this project";
    for (scales) |scale| {
        for ([_]f32{ ds.chat.agentPickerDefaultWidth, 300 }) |width| {
            var t = try open(scale);
            defer t.deinit();
            picker_width = width;
            try dvui.testing.settle(frame);

            const note = (try dvui.testing.tagGet("agent-picker.note")).rect;
            const mode = (try dvui.testing.tagGet(ds.chat.agentPickerModeTags[0])).rect;
            const card = (try dvui.testing.tagGet("agent-picker")).rect;
            const wanted = ds.font(theme.font_size_xs).textSize(note_text).w;
            try std.testing.expect(note.w / scale + 0.5 >= wanted);
            try std.testing.expect(note.x + note.w <= card.x + card.w + 0.5);
            const note_middle = note.y + note.h / 2;
            if (width == ds.chat.agentPickerDefaultWidth) {
                try std.testing.expect(note_middle > mode.y and note_middle < mode.y + mode.h);
            } else {
                try std.testing.expect(note.y >= mode.y + mode.h);
            }
        }
    }
}

test "a narrow picker keeps the Reasoning column whole; the models column gives way" {
    for (scales) |scale| {
        for ([_]f32{ ds.chat.agentPickerDefaultWidth, 300 }) |width| {
            var t = try open(scale);
            defer t.deinit();
            picker_width = width;
            try dvui.testing.settle(frame);

            const effort = (try dvui.testing.tagGet(ds.chat.agentPickerEffortTags[0])).rect;
            const model = (try dvui.testing.tagGet(ds.chat.agentPickerModelTags[0])).rect;
            const card = (try dvui.testing.tagGet("agent-picker")).rect;
            try std.testing.expectApproxEqAbs(ds.chat.agentPickerReasoningWidth, effort.w / scale, 0.5);
            try std.testing.expect(effort.x + effort.w <= card.x + card.w + 0.5);
            try std.testing.expect(model.x + model.w <= effort.x + 0.5);
        }
    }
}
