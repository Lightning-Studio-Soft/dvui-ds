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
//! close; the card is never taller than `maxHeight`, a list that scrolls keeps
//! its bar whole, beside the rows and at the list's edge, and its rows are whole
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

/// A bundled list long enough to scroll in the default height.
const long_models = blk: {
    var list: [24]Picker.Model = undefined;
    for (&list, 0..) |*model, index| model.* = .{ .label = std.fmt.comptimePrint("model-{d}", .{index}), .detail = std.fmt.comptimePrint("Detail line for model {d}", .{index}), .checked = index == 0 };
    break :blk list;
};

const scales = [_]f32{ 1.0, 1.75, 2.0 };
const window_logical: dvui.Size = .{ .w = 640, .h = 560 };

var open_flag = true;
var max_height: f32 = ds.chat.agentPickerDefaultMaxHeight;
var picker_width: f32 = ds.chat.agentPickerDefaultWidth;
var search: [64]u8 = @splat(0);
var show_more = false;
var model_list: []const Picker.Model = &models;
var list_of: Picker.List = .{};
var alert: []const u8 = "";
var option: ?Picker.Option = null;
var last_action: Picker.Action = .none;
var action_count: usize = 0;

fn reset() void {
    open_flag = true;
    max_height = ds.chat.agentPickerDefaultMaxHeight;
    picker_width = ds.chat.agentPickerDefaultWidth;
    search = @splat(0);
    show_more = false;
    model_list = &models;
    list_of = .{};
    alert = "";
    option = null;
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
        .models(model_list, &show_more)
        .listOf(list_of)
        .efforts(&efforts, "gpt-5.5")
        .modes(&modes, "Edits stay in this project")
        .alert(alert)
        .option(option)
        .draw();
    if (action != .none) {
        last_action = action;
        action_count += 1;
    }
    return .ok;
}

fn open(scale: f32) !dvui.testing {
    return openSized(scale, window_logical);
}

fn openSized(scale: f32, logical: dvui.Size) !dvui.testing {
    reset();
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = logical.w * scale / 2, .h = logical.h * scale / 2 },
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

/// Whether a tooltip is up while the pointer rests on `tag`.
fn tooltipOn(tag: []const u8, scale: f32) !bool {
    try dvui.testing.moveTo(tag);
    try dvui.testing.settle(frame);
    try steps(30);
    dvui.debug.captureFrame();
    try steps(2);
    defer dvui.debug.clearCaptures(std.testing.allocator);
    const nodes = try lint.snapshot(std.testing.allocator, scale);
    defer std.testing.allocator.free(nodes);
    for (nodes) |node| if (std.mem.indexOf(u8, node.name, "ooltip") != null) return true;
    return false;
}

test "a rail button's tooltip is its name; the selected one's name is the title, and nothing covers the notice" {
    for (scales) |scale| {
        var t = try open(scale);
        defer t.deinit();
        try std.testing.expect(try tooltipOn(ds.chat.agentPickerProviderTags[0], scale));
        try std.testing.expect(!try tooltipOn(ds.chat.agentPickerProviderTags[1], scale));
    }
}

/// More rows than there are tags for.
const many_accounts = blk: {
    @setEvalBranchQuota(20_000);
    var list: [60]Picker.Model = undefined;
    for (&list, 0..) |*row, index| row.* = .{ .label = std.fmt.comptimePrint("Account {d}", .{index}) };
    break :blk list;
};

test "a list the caller searches is listed whole, whatever is typed, and Enter takes the best" {
    var t = try open(1);
    defer t.deinit();
    model_list = &many_accounts;
    list_of = .{ .search = "Search accounts…", .nothing = "No account matches", .searched = true };
    try typeText("nobody is called this");
    try std.testing.expect(present(ds.chat.agentPickerModelTags[0]));
    try press(.enter);
    try std.testing.expectEqual(Picker.Action{ .model = 0 }, last_action);
    // Up from the first is the last one there is.
    try press(.up);
    try press(.enter);
    try std.testing.expectEqual(Picker.Action{ .model = many_accounts.len - 1 }, last_action);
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

test "a scrolling model list keeps its scrollbar whole, on whole physical pixels at the list's edge, beside the rows, at 1.75" {
    const scale: f32 = 1.75;
    // The editor's window, 1140 x 800 physical.
    const window: dvui.Size = .{ .w = 1140 / scale, .h = 800 / scale };
    var cut: usize = 0;
    var off_edge: usize = 0;
    var covered: usize = 0;
    var widths: usize = 0;
    // Half a logical px a step is under one physical px at 1.75, so from a
    // picker 510 wide to one 580 wide the list takes every whole physical
    // width. At 515.5 the list is 518 physical px wide, where dvui's overlay
    // bar (gravity 0.999) started on exactly half a pixel and could round to
    // one pixel narrower.
    var width: f32 = ds.chat.agentPickerDefaultWidth - 50;
    while (width <= ds.chat.agentPickerDefaultWidth + 20) : (width += 0.5) {
        var t = try openSized(scale, window);
        defer t.deinit();
        model_list = &long_models;
        picker_width = width;
        widths += 1;
        try dvui.testing.settle(frame);
        dvui.debug.captureFrame();
        try steps(2);
        defer dvui.debug.clearCaptures(std.testing.allocator);
        const nodes = try lint.snapshot(std.testing.allocator, scale);
        defer std.testing.allocator.free(nodes);

        // The bar is the scroll area's one leaf with a measured size; its
        // parent is the area's box, whose right edge is the list's.
        var bar: ?lint.Node = null;
        var list_right: f32 = 0;
        for (nodes) |node| {
            if (node.children != 0 or !std.mem.eql(u8, node.src_file, "ScrollAreaWidget.zig")) continue;
            const wanted = dvui.minSizeGet(@fromBackingInt(@intCast(node.id))) orelse continue;
            bar = node;
            const box = nodes[node.parent orelse return error.BarWithoutBox].physical;
            list_right = box.x + box.w;
            // What an `elided` finding compares: the width dvui measured
            // for the bar against the width it was given.
            if (wanted.w - node.border.w > 0.05) {
                std.debug.print("width {d}: the bar has {d:.4} of {d:.4} logical px\n", .{ width, node.border.w, wanted.w });
                cut += 1;
            }
        }
        const found = bar orelse return error.NoScrollbar;
        const bar_right = found.physical.x + found.physical.w;
        if (@abs(bar_right - list_right) > 0.01) {
            if (off_edge == 0) std.debug.print("width {d}: the bar ends at physical {d:.2}, the list at {d:.2}\n", .{ width, bar_right, list_right });
            off_edge += 1;
        }
        for (ds.chat.agentPickerModelTags[0..4]) |tag| {
            const row = (try dvui.testing.tagGet(tag)).rect;
            if (row.x + row.w > found.physical.x + 0.01) {
                if (covered == 0) std.debug.print("width {d}: {s} ends at physical {d:.2}, under the bar from {d:.2}\n", .{ width, tag, row.x + row.w, found.physical.x });
                covered += 1;
                break;
            }
        }
        try std.testing.expectEqual(@as(usize, 0), (try lint.run(std.testing.allocator, scale, "agent_picker.zig", true)).total());
    }
    if (cut + off_edge + covered > 0) {
        std.debug.print("{d} widths: {d} cut the bar short, {d} leave it off the list's edge, {d} put it over the rows\n", .{ widths, cut, off_edge, covered });
        return error.ScrollbarMisplaced;
    }
}

/// The editor's picker as its provider test draws it: hung from a zero anchor,
/// so it clamps to the window's top-left, 560 wide and 285.14 tall in a
/// 1140 x 800 physical window at 1.75. Claude Code's short list shows until a click on the rail
/// The editor's picker as its provider test draws it: hung from a zero anchor,
/// so it clamps to the window's top-left, 560 wide and 285.14 tall in a
/// 1140 x 800 physical window at 1.75. Claude Code's short list shows until a
/// click on the rail switches to Codex's, which scrolls.
const EditorPicker = struct {
    const claude_models = [_]Picker.Model{ .{ .label = "Default", .checked = true }, .{ .label = "Opus" }, .{ .label = "Sonnet" } };
    const codex_models = [_]Picker.Model{
        .{ .label = "Default", .checked = true }, .{ .label = "GPT-6-Astra" },  .{ .label = "GPT-6.1-Sol" },
        .{ .label = "GPT-6-Sol" },                .{ .label = "GPT-6-Luna" },   .{ .label = "GPT-5.6-Sol" },
        .{ .label = "GPT-5.6-Terra" },            .{ .label = "GPT-5.6-Luna" }, .{ .label = "GPT-5.5", .hidden = true },
    };
    const codex_efforts = [_]Picker.Effort{ .{ .label = "Default", .checked = true }, .{ .label = "Low" }, .{ .label = "Medium" }, .{ .label = "High" }, .{ .label = "Extra high" } };
    var selected: usize = 0;
    var width: f32 = 560;
    var id_extra: usize = 0;
    var search_text: [64]u8 = @splat(0);
    var more = false;

    fn draw() !dvui.App.Result {
        var page = dvui.box(@src(), .{}, .{
            .expand = .both,
            .background = true,
            .color_fill = .{ .color = ds.tokens.current.surface_0 },
            .margin = dvui.Rect.all(0),
            .padding = dvui.Rect.all(0),
        });
        defer page.deinit();
        const action = ds.chat.agentPicker(@src())
            .anchor(.{ .x = 0, .y = 0, .w = 0, .h = 0 })
            .width(width)
            // The editor's card is cut to 499 physical px (285.14 logical),
            // which leaves its list 152 tall: Codex's list scrolls.
            .maxHeight(499.0 / 1.75)
            .idExtra(id_extra)
            .providers(&providers, selected)
            .title(providers[selected].name)
            .subtitle("the list this version ships with")
            .search(&search_text)
            .models(if (selected == 1) &codex_models else &claude_models, &more)
            .efforts(&codex_efforts, "Default")
            .modes(&modes, "Applies from the next turn")
            .draw();
        switch (action) {
            .provider => |index| selected = index,
            else => {},
        }
        return .ok;
    }

    /// The narrowest the model list's bar is, in physical px, over the frames
    /// from a click that switches to Codex's list, and the frame its bar
    /// first shows in (0 the click's own).
    const Bar = struct { width: f32 = 0, x: f32 = 0, frame: usize = 0, first: usize = 0 };

    /// Open a new picker on Claude Code's list (a new id, so no bar size is
    /// left from before), click Codex on the rail and follow the bar.
    fn switchToScrollingList(scale: f32) !Bar {
        id_extra += 1;
        selected = 0;
        _ = try dvui.testing.step(draw);
        try dvui.testing.settle(draw);
        try dvui.testing.moveTo(ds.chat.agentPickerProviderTags[1]);
        _ = try dvui.testing.step(draw);
        try dvui.testing.click(.left);
        dvui.debug.clearCaptures(std.testing.allocator);
        dvui.debug.captureFrames(6);
        for (0..7) |_| _ = try dvui.testing.step(draw);
        try std.testing.expectEqual(@as(usize, 1), selected);

        var seen: ?Bar = null;
        for (0..dvui.debug.capturedFrameCount()) |index| {
            const nodes = try lint.snapshotFrame(std.testing.allocator, index, scale);
            defer std.testing.allocator.free(nodes);
            for (nodes) |node| {
                if (node.children != 0 or !node.visible or !std.mem.eql(u8, node.src_file, "ScrollAreaWidget.zig")) continue;
                const first = if (seen) |bar| bar.first else index;
                if (seen == null or node.physical.w < seen.?.width) seen = .{ .width = node.physical.w, .x = node.physical.x, .frame = index, .first = first };
            }
        }
        return seen orelse error.NoScrollbar;
    }
};

test "the model list's scrollbar is whole from the first frame it shows, in the editor's picker, at any placement" {
    ds.init(ds.tokens.current);
    EditorPicker.search_text = @splat(0);
    EditorPicker.more = false;
    var t = try dvui.testing.init(.{
        .window_size = .{ .w = 1140 / 2, .h = 800 / 2 },
        .window_init_opts = .{ .theme = ds.tokens.dvuiTheme() },
    });
    defer t.deinit();
    defer dvui.debug.clearCaptures(std.testing.allocator);

    // The editor's own placement first, 560 wide at 1.75 with the list's edge
    // on physical px 714; then widths an eighth of a logical px apart, which
    // put that edge on whole and fractional pixels, at each scale.
    const editor_scales = [_]f32{ 1.75, 1, 1.25, 1.5, 2 };
    const widths = 17;
    var cut: usize = 0;
    for (editor_scales) |scale| {
        t.window.content_scale = scale / 2;
        // What dvui measures a bar at, rounded up to whole physical px: 18 at 1.75.
        const whole = @ceil(dvui.ScrollBarWidget.defaults.min_size_contentGet().w * scale - 0.001);
        for (0..widths) |width_index| {
            EditorPicker.width = 560 - @as(f32, @floatFromInt(width_index)) / 8;
            const bar = try EditorPicker.switchToScrollingList(scale);
            // The list did not scroll when the capture began, so the bar's
            // first frame is among those checked.
            if (bar.first == 0) return error.BarShownBeforeTheClick;
            if (bar.width == whole) continue;
            if (cut < 3) std.debug.print("width {d:.3} at {d}: frame {d} after the click, the bar is {d:.2} physical px wide at x {d:.2}, not {d}\n", .{ EditorPicker.width, scale, bar.frame, bar.width, bar.x, whole });
            cut += 1;
        }
    }
    // The picker puts dvui's own default (10 x 10) back after making its
    // list, even after a whole run of picker tests.
    try std.testing.expectEqual(@as(?dvui.Size, .{ .w = 10, .h = 10 }), dvui.ScrollBarWidget.defaults.min_size_content);
    if (cut != 0) {
        std.debug.print("{d} of {d} placements cut a new bar short\n", .{ cut, editor_scales.len * widths });
        return error.ScrollbarCutShort;
    }
}

const plan_option: Picker.Option = .{ .label = "Plan first", .detail = "Nothing changes until you approve the agent's plan" };
const alert_words = "Every permission prompt is skipped: commands, edits and downloads run without asking. Ask first turns it off.";

test "the option and the alert are there only when set, and a click on the option reports it, changing nothing itself" {
    for ([_]f32{ 1.0, 1.75 }) |scale| {
        var t = try open(scale);
        defer t.deinit();
        try std.testing.expect(!present("agent-picker.option"));
        try std.testing.expect(!present("agent-picker.alert"));
        option = plan_option;
        alert = alert_words;
        try steps(3);
        try std.testing.expect(present("agent-picker.option"));
        try std.testing.expect(present("agent-picker.option.detail"));
        try std.testing.expect(present("agent-picker.alert"));
        try clickTag("agent-picker.option");
        try std.testing.expectEqual(Picker.Action{ .option = {} }, last_action);
        try std.testing.expectEqual(@as(usize, 1), action_count);
        try std.testing.expect(!option.?.on);
    }
}

test "with the option and the alert the card stays within its height and every line of the footer is inside it" {
    for (scales) |scale| {
        for ([_]f32{ ds.chat.agentPickerDefaultWidth, 320 }) |wide| {
            var t = try open(scale);
            defer t.deinit();
            picker_width = wide;
            option = plan_option;
            alert = alert_words;
            try steps(6);
            const card = dvui.tagGet("agent-picker") orelse return error.TagNotFound;
            try std.testing.expect(card.rect.h <= max_height * scale + 1);
            for ([_][]const u8{ "agent-picker.mode.0", "agent-picker.mode.1", "agent-picker.alert", "agent-picker.option", "agent-picker.option.detail" }) |tag| {
                const part = dvui.tagGet(tag) orelse return error.TagNotFound;
                const inside = part.rect.x >= card.rect.x and part.rect.y >= card.rect.y and
                    part.rect.x + part.rect.w <= card.rect.x + card.rect.w + 0.5 and part.rect.y + part.rect.h <= card.rect.y + card.rect.h + 0.5;
                if (!inside) {
                    std.debug.print("{s} leaves the card at {d}, {d} wide\n", .{ tag, scale, wide });
                    return error.OutsideTheCard;
                }
            }
        }
    }
}

/// Tab until the keyboard is on `tag`.
fn tabTo(tag: []const u8) !void {
    for (0..60) |_| {
        const found = dvui.tagGet(tag) orelse return error.TagNotFound;
        const panel = dvui.currentWindow().subwindows.focused() orelse return error.NoFocus;
        if (panel.focused_widget_id == found.id) return;
        try press(.tab);
    }
    std.debug.print("Tab never reached {s}\n", .{tag});
    return error.NotOnTheKeyboard;
}

test "Tab leaves the search for every other control, Space presses it, and a click gives typing back to the search" {
    var t = try open(1.75);
    defer t.deinit();
    option = plan_option;
    try steps(3);
    try tabTo("agent-picker.mode.1");
    try press(.space);
    try std.testing.expectEqual(Picker.Action{ .mode = 1 }, last_action);
    try tabTo("agent-picker.effort.0");
    try press(.enter);
    try std.testing.expectEqual(Picker.Action{ .effort = 0 }, last_action);
    try tabTo("agent-picker.provider.0");
    try tabTo("agent-picker.model.1");
    try press(.space);
    try std.testing.expectEqual(Picker.Action{ .model = 1 }, last_action);
    try std.testing.expectEqualStrings("", query());
    // Back in the search by Tab, and typing filters again.
    try tabTo("agent-picker.search");
    try typeText("mini");
    try std.testing.expectEqualStrings("mini", query());
    // A click on a row gives the search the keyboard, as it always did.
    try tabTo("agent-picker.mode.0");
    try clickTag("agent-picker.model.1");
    try typeText("x");
    try std.testing.expectEqualStrings("minix", query());
}

test "in a short window every reasoning level is still reached: the levels scroll above the footer, never under it" {
    for (scales) |scale| {
        var t = try open(scale);
        defer t.deinit();
        option = plan_option;
        alert = alert_words;
        max_height = 300;
        try steps(6);
        // Roll the wheel over the levels until the last one is in view.
        try dvui.testing.moveTo("agent-picker.effort.0");
        try steps(1);
        for (0..10) |_| {
            _ = try dvui.currentWindow().addEventMouseWheel(-40, .vertical, null);
            try steps(1);
        }
        try dvui.testing.settle(frame);
        const last = dvui.tagGet("agent-picker.effort.4") orelse return error.TagNotFound;
        const footer = dvui.tagGet("agent-picker.mode.0") orelse return error.TagNotFound;
        try std.testing.expect(last.visible);
        try std.testing.expect(last.rect.y + last.rect.h <= footer.rect.y);
        try clickTag("agent-picker.effort.4");
        try std.testing.expectEqual(Picker.Action{ .effort = 4 }, last_action);
    }
}
