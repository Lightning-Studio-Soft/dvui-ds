/// Tests for the agent picker's builder and its pure helpers: the filter, the
/// "Show more" gate, the highlight's moves, the row heights and the tag tables.
const std = @import("std");
const dvui = @import("dvui");
const widget = @import("agent_picker.zig");
const tokens = @import("../../tokens.zig");

const Model = widget.AgentPicker.Model;

const sample = [_]Model{
    .{ .label = "gpt-5.5", .detail = "Frontier model for complex work", .checked = true },
    .{ .label = "gpt-5.5-mini", .detail = "Fast and cheap" },
    .{ .label = "o4", .detail = "Deep reasoning" },
    .{ .label = "gpt-4.1", .detail = "Older, wide context", .hidden = true },
    .{ .label = "codex-mini", .hidden = true },
};

fn visible(models: []const Model, search: []const u8, show_more: bool) []const usize {
    const State = struct {
        var out: [widget.max_models]usize = undefined;
    };
    const count = widget.visibleModels(models, search, show_more, &State.out);
    return State.out[0..count];
}

test "agentPicker builder defaults: nothing listed, no search, no footer" {
    const picker = widget.agentPicker(@src());
    try std.testing.expectEqual(@as(usize, 0), picker.providers_val.len);
    try std.testing.expectEqual(@as(usize, 0), picker.models_val.len);
    try std.testing.expectEqual(@as(usize, 0), picker.efforts_val.len);
    try std.testing.expectEqual(@as(usize, 0), picker.modes_val.len);
    try std.testing.expectEqual(@as(?*[64]u8, null), picker.search_buffer);
    try std.testing.expectEqual(@as(?*bool, null), picker.show_more);
    try std.testing.expectEqualStrings("", picker.notice_val);
    try std.testing.expectApproxEqAbs(widget.default_width, picker.width_val, 0.001);
    try std.testing.expectApproxEqAbs(widget.default_max_height, picker.max_height_val, 0.001);
}

test "agentPicker setters copy on set" {
    var search: [64]u8 = @splat(0);
    var show_more = false;
    const providers = [_]widget.AgentPicker.Provider{ .{ .name = "Claude Code" }, .{ .name = "Codex CLI", .installed = false } };
    const efforts = [_]widget.AgentPicker.Effort{.{ .label = "Low" }};
    const modes = [_]widget.AgentPicker.Mode{ .{ .label = "Ask first", .checked = true }, .{ .label = "Skip prompts", .danger = true } };
    const base = widget.agentPicker(@src());
    const set = base
        .anchor(.{ .x = 10, .y = 20, .w = 30, .h = 28 })
        .width(600)
        .maxHeight(400)
        .providers(&providers, 1)
        .title("Codex CLI")
        .subtitle("0.160.0 · bundled list")
        .notice("Applies after this turn.")
        .search(&search)
        .models(&sample, &show_more)
        .listOf(.{ .search = "Search accounts…", .nothing = "No account matches", .searched = true })
        .efforts(&efforts, "gpt-5.5")
        .modes(&modes, "Edits stay local")
        .idExtra(4);
    try std.testing.expectEqual(@as(usize, 0), base.providers_val.len);
    try std.testing.expectEqualStrings("", base.title_val);
    try std.testing.expectApproxEqAbs(@as(f32, 30), set.anchor_rect.w, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 600), set.width_val, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 400), set.max_height_val, 0.001);
    try std.testing.expectEqual(@as(usize, 2), set.providers_val.len);
    try std.testing.expectEqual(@as(usize, 1), set.selected_provider);
    try std.testing.expectEqualStrings("Codex CLI", set.title_val);
    try std.testing.expectEqualStrings("0.160.0 · bundled list", set.subtitle_val);
    try std.testing.expectEqualStrings("Applies after this turn.", set.notice_val);
    try std.testing.expect(set.search_buffer.? == &search);
    try std.testing.expectEqual(sample.len, set.models_val.len);
    try std.testing.expect(set.show_more.? == &show_more);
    try std.testing.expectEqualStrings(widget.search_placeholder, base.list_val.search);
    try std.testing.expectEqualStrings(widget.no_match_text, base.list_val.nothing);
    try std.testing.expect(!base.list_val.searched);
    try std.testing.expectEqualStrings("Search accounts…", set.list_val.search);
    try std.testing.expectEqualStrings("No account matches", set.list_val.nothing);
    try std.testing.expect(set.list_val.searched);
    try std.testing.expectEqualStrings("gpt-5.5", set.effort_caption);
    try std.testing.expectEqual(@as(usize, 2), set.modes_val.len);
    try std.testing.expectEqualStrings("Edits stay local", set.footer_note);
    try std.testing.expectEqual(@as(usize, 4), set.id_extra);
}

test "matches: a case-insensitive substring of the label or the detail; blank matches all" {
    try std.testing.expect(widget.matches(sample[0], ""));
    try std.testing.expect(widget.matches(sample[0], "   "));
    try std.testing.expect(widget.matches(sample[0], "GPT"));
    try std.testing.expect(widget.matches(sample[1], "cheap"));
    try std.testing.expect(widget.matches(sample[2], " deep "));
    try std.testing.expect(!widget.matches(sample[2], "mini"));
    try std.testing.expect(!widget.matches(sample[4], "frontier"));
}

test "visibleModels: hidden ones wait for Show more, unless the search finds them" {
    try std.testing.expectEqualSlices(usize, &.{ 0, 1, 2 }, visible(&sample, "", false));
    try std.testing.expectEqualSlices(usize, &.{ 0, 1, 2, 3, 4 }, visible(&sample, "", true));
    try std.testing.expectEqualSlices(usize, &.{ 1, 4 }, visible(&sample, "mini", false));
    try std.testing.expectEqualSlices(usize, &.{3}, visible(&sample, "WIDE", false));
    try std.testing.expectEqualSlices(usize, &.{}, visible(&sample, "zzz", true));
}

test "visibleModels: a checked model is listed even when hidden" {
    const models = [_]Model{ .{ .label = "a" }, .{ .label = "b", .hidden = true, .checked = true }, .{ .label = "c", .hidden = true } };
    try std.testing.expectEqualSlices(usize, &.{ 0, 1 }, visible(&models, "", false));
    try std.testing.expect(widget.moreAvailable(&models, "", false));
}

test "visibleModels: stops at the room it is given" {
    var out: [2]usize = undefined;
    try std.testing.expectEqual(@as(usize, 2), widget.visibleModels(&sample, "", true, &out));
    try std.testing.expectEqualSlices(usize, &.{ 0, 1 }, &out);
}

test "moreAvailable: only with hidden, unchecked models, before Show more, and not while searching" {
    try std.testing.expect(widget.moreAvailable(&sample, "", false));
    try std.testing.expect(!widget.moreAvailable(&sample, "", true));
    try std.testing.expect(!widget.moreAvailable(&sample, "gpt", false));
    try std.testing.expect(!widget.moreAvailable(sample[0..3], "", false));
    const only_checked = [_]Model{ .{ .label = "a" }, .{ .label = "b", .hidden = true, .checked = true } };
    try std.testing.expect(!widget.moreAvailable(&only_checked, "", false));
}

test "moveHighlight: wraps at both ends and skips nothing" {
    try std.testing.expectEqual(@as(?usize, 1), widget.moveHighlight(0, 3, 1));
    try std.testing.expectEqual(@as(?usize, 2), widget.moveHighlight(1, 3, 1));
    try std.testing.expectEqual(@as(?usize, 0), widget.moveHighlight(2, 3, 1));
    try std.testing.expectEqual(@as(?usize, 2), widget.moveHighlight(0, 3, -1));
    try std.testing.expectEqual(@as(?usize, 0), widget.moveHighlight(1, 3, -1));
}

test "moveHighlight: no rows is no highlight; none yet starts at an end; past the end is clamped first" {
    try std.testing.expectEqual(@as(?usize, null), widget.moveHighlight(0, 0, 1));
    try std.testing.expectEqual(@as(?usize, null), widget.moveHighlight(null, 0, -1));
    try std.testing.expectEqual(@as(?usize, 0), widget.moveHighlight(null, 4, 1));
    try std.testing.expectEqual(@as(?usize, 3), widget.moveHighlight(null, 4, -1));
    try std.testing.expectEqual(@as(?usize, 0), widget.moveHighlight(9, 4, 1));
    try std.testing.expectEqual(@as(?usize, 2), widget.moveHighlight(9, 4, -1));
}

test "initialHighlight: the checked model's row, else the first" {
    try std.testing.expectEqual(@as(?usize, 0), widget.initialHighlight(&sample, visible(&sample, "", false)));
    const models = [_]Model{ .{ .label = "a" }, .{ .label = "b" }, .{ .label = "c", .checked = true } };
    try std.testing.expectEqual(@as(?usize, 2), widget.initialHighlight(&models, visible(&models, "", false)));
    try std.testing.expectEqual(@as(?usize, 0), widget.initialHighlight(&models, visible(&models, "a", false)));
    try std.testing.expectEqual(@as(?usize, null), widget.initialHighlight(&models, visible(&models, "zzz", false)));
}

test "row heights: one control for a label, a label line and a detail line plus the inset for two" {
    const theme = tokens.current;
    try std.testing.expectApproxEqAbs(theme.chrome_control_height, widget.modelRowHeight(.{ .label = "o4" }), 0.001);
    try std.testing.expectApproxEqAbs(
        theme.line_height_md + theme.line_height_xs + 2 * theme.space_2xs,
        widget.modelRowHeight(.{ .label = "o4", .detail = "Deep reasoning" }),
        0.001,
    );
    // The list's height: every visible row, plus the Show more row.
    const rows = visible(&sample, "", false);
    const expected = 3 * widget.modelRowHeight(sample[0]) + theme.chrome_control_height;
    try std.testing.expectApproxEqAbs(expected, widget.listHeight(&sample, rows, true), 0.001);
    // Nothing matches: one row that says so.
    try std.testing.expectApproxEqAbs(theme.chrome_control_height, widget.listHeight(&sample, &.{}, false), 0.001);
}

test "modeColors: the checked segment is raised, a checked danger one is the danger tint" {
    const theme = tokens.current;
    const idle = widget.modeColors(.{ .label = "Ask first" });
    try std.testing.expectEqual(dvui.Color.transparent, idle.fill);
    try std.testing.expectEqual(theme.text_muted, idle.text);
    const checked = widget.modeColors(.{ .label = "Ask first", .checked = true });
    try std.testing.expectEqual(theme.surface_4, checked.fill);
    try std.testing.expectEqual(theme.text_primary, checked.text);
    const danger = widget.modeColors(.{ .label = "Skip prompts", .checked = true, .danger = true });
    try std.testing.expectEqual(theme.dangerSoft(), danger.fill);
    try std.testing.expectEqual(theme.onDangerSoft(), danger.text);
    const danger_idle = widget.modeColors(.{ .label = "Skip prompts", .danger = true });
    try std.testing.expectEqual(dvui.Color.transparent, danger_idle.fill);
    try std.testing.expectEqual(theme.text_muted, danger_idle.text);
}

test "tag tables: one name per row, up to each list's limit" {
    try std.testing.expectEqualStrings("agent-picker", widget.root_tag);
    try std.testing.expectEqualStrings("agent-picker.search", widget.search_tag);
    try std.testing.expectEqualStrings("agent-picker.more", widget.more_tag);
    try std.testing.expectEqual(@as(usize, 12), widget.provider_tags.len);
    try std.testing.expectEqual(@as(usize, 48), widget.model_tags.len);
    try std.testing.expectEqual(@as(usize, 8), widget.effort_tags.len);
    try std.testing.expectEqual(@as(usize, 4), widget.mode_tags.len);
    try std.testing.expectEqualStrings("agent-picker.provider.11", widget.provider_tags[11]);
    try std.testing.expectEqualStrings("agent-picker.model.47", widget.model_tags[47]);
    try std.testing.expectEqualStrings("agent-picker.effort.3", widget.effort_tags[3]);
    try std.testing.expectEqualStrings("agent-picker.mode.1", widget.mode_tags[1]);
}
