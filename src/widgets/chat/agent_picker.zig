/// Agent picker — the composer's model menu: which coding agent, which model,
/// how hard it thinks, and how much it may do without asking. A `ds.popover`
/// hung from the composer's model pill.
///
///   - Left rail: one glyph button per provider (`providers`), the selected one
///     raised with an accent bar on its left, one not installed dimmed; the
///     tooltip is its name. The selected one has none under a `title`, which
///     says its name beside it: the pointer rests there after the click, and
///     the bubble would lie over the notice. Clicking one reports `.provider`.
///   - Right of the rail, top: the `title` (the CLI's name) and a dim
///     `subtitle` ("0.160.0 · bundled list"), then an optional dim `notice`
///     paragraph that wraps.
///   - Search field ("Search models…") over the caller's buffer. It holds the
///     keyboard while the picker is open, so typing anywhere in it searches.
///     The list can hold something else than models (`listOf`): the field says
///     what, and the caller may do the searching.
///   - Models: filtered by the search (a case-insensitive substring of label or
///     detail); the checked one has a check mark; a detail is dim on its second
///     line, and whole in a tooltip. Hidden models wait behind a "Show more" row
///     (which sets the caller's `show_more`) unless the search finds them; "No
///     model matches" when nothing does. Clicking one reports `.model` with its
///     index in the slice passed, not in the filtered view. A list taller than
///     the card allows scrolls, its bar beside the rows at the list's edge.
///   - Reasoning column on the right (absent with no efforts): its title, the
///     dim caption (the model it is for), one row per effort, the checked one
///     with a check mark. Clicking one reports `.effort`.
///   - Footer: the permission modes as a segmented control (a checked danger
///     mode in the danger tint) and the dim footer note on the right. Clicking
///     one reports `.mode`. Under them an optional `alert` in the danger ink
///     (what a dangerous mode means, and the way out) and an optional `option`:
///     one switch and what it does, reporting `.option`.
///   - Keyboard: Up and Down move the highlight through the visible model rows
///     (wrapping), Enter picks the highlighted one, Esc closes. Left and Right
///     stay with the search field. The highlight is kept in dvui data under the
///     popover's id; it starts on the checked model and goes back to the first
///     match when the search changes.
///   - A click outside the card and off the anchor, or Esc, reports `.close`.
///     The caller owns the open flag.
///
/// Tags for tests and UI automation: `agent-picker` (the card),
/// `agent-picker.provider.N`, `agent-picker.search`, `agent-picker.model.N` (N
/// the index in the slice passed), `agent-picker.more`,
/// `agent-picker.effort.N`, `agent-picker.mode.N`, `agent-picker.alert`,
/// `agent-picker.option`. Rows past each table's end
/// (`max_providers`, `max_models`, `max_efforts`, `max_modes`) are untagged.
///
/// Usage:
///   if (picker_open) {
///       const action = ds.chat.agentPicker(@src())
///           .anchor(result.model_anchor.?)
///           .providers(&providers, selected_provider)
///           .title("Codex CLI").subtitle("0.160.0 · bundled list")
///           .search(&search_buffer)
///           .models(models, &show_more)
///           .efforts(efforts, "gpt-5.5")
///           .modes(&modes, "Changes stay in this project")
///           .draw();
///       switch (action) {
///           .none => {},
///           .close => picker_open = false,
///           .provider => |index| selected_provider = index,
///           .model => |index| pickModel(index),
///           .effort => |index| pickEffort(index),
///           .mode => |index| pickMode(index),
///       }
///   }
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("../../ds.zig");
const tokens = @import("../../tokens.zig");
const popover_widget = @import("../popover.zig");
const pixels = @import("../../helpers/pixels.zig");

/// How many rows of each kind get a tag.
pub const max_providers = 12;
pub const max_models = 48;
pub const max_efforts = 8;
pub const max_modes = 4;

/// The card's width and tallest height by default, logical px.
pub const default_width: f32 = 560;
pub const default_max_height: f32 = 440;
/// The Reasoning column's width, logical px: room for "Extra high" and its
/// check mark.
pub const reasoning_width: f32 = 140;

pub const root_tag = "agent-picker";
pub const search_tag = "agent-picker.search";
pub const more_tag = "agent-picker.more";
pub const note_tag = "agent-picker.note";
pub const alert_tag = "agent-picker.alert";
pub const option_tag = "agent-picker.option";
pub const option_detail_tag = "agent-picker.option.detail";
pub const provider_tags = tagTable("agent-picker.provider.", max_providers);
pub const model_tags = tagTable("agent-picker.model.", max_models);
pub const effort_tags = tagTable("agent-picker.effort.", max_efforts);
pub const mode_tags = tagTable("agent-picker.mode.", max_modes);

pub const search_placeholder = "Search models…";
pub const show_more_text = "Show more";
pub const no_match_text = "No model matches";
pub const reasoning_title = "Reasoning";

fn tagTable(comptime prefix: []const u8, comptime count: usize) [count][:0]const u8 {
    @setEvalBranchQuota(20_000);
    var out: [count][:0]const u8 = undefined;
    for (0..count) |index| out[index] = std.fmt.comptimePrint(prefix ++ "{d}", .{index});
    return out;
}

/// Start a picker. `@src()` is its identity; draw it only while it is open.
///
///   const action = ds.chat.agentPicker(@src()).anchor(anchor).models(models, &show_more).draw();
pub fn agentPicker(src: std.builtin.SourceLocation) AgentPicker {
    return .{ .src = src };
}

pub const AgentPicker = struct {
    /// A coding agent in the rail. Without an icon its initial stands in.
    pub const Provider = struct { name: []const u8, icon: ?ds.Source = null, installed: bool = true };
    /// A model row. `hidden` ones wait behind "Show more"; `tooltip` (its slug,
    /// say) stands in for the detail on hover.
    pub const Model = struct { label: []const u8, detail: []const u8 = "", checked: bool = false, hidden: bool = false, tooltip: []const u8 = "" };
    /// A reasoning-effort row.
    pub const Effort = struct { label: []const u8, checked: bool = false };
    /// A permission mode in the footer's segmented control.
    pub const Mode = struct { label: []const u8, checked: bool = false, danger: bool = false };
    /// A switch under the modes, and what it does in one dim line.
    pub const Option = struct { label: []const u8, detail: []const u8 = "", on: bool = false };
    /// What the list holds, when it is not models (`listOf`).
    pub const List = struct {
        /// The search field's own words while it is empty.
        search: []const u8 = search_placeholder,
        /// What an empty list says.
        nothing: []const u8 = no_match_text,
        /// The caller searched: every row passed is listed, whatever is typed.
        searched: bool = false,
    };
    /// What the picker reported this frame; each index is into the slice
    /// passed. `option` is the switch: the caller flips it.
    pub const Action = union(enum) { none, close, provider: usize, model: usize, effort: usize, mode: usize, option };

    src: std.builtin.SourceLocation,
    anchor_rect: dvui.Rect.Natural = .{},
    width_val: f32 = default_width,
    max_height_val: f32 = default_max_height,
    providers_val: []const Provider = &.{},
    selected_provider: usize = 0,
    title_val: []const u8 = "",
    subtitle_val: []const u8 = "",
    notice_val: []const u8 = "",
    search_buffer: ?*[64]u8 = null,
    models_val: []const Model = &.{},
    show_more: ?*bool = null,
    list_val: List = .{},
    efforts_val: []const Effort = &.{},
    effort_caption: []const u8 = "",
    modes_val: []const Mode = &.{},
    footer_note: []const u8 = "",
    alert_val: []const u8 = "",
    option_val: ?Option = null,
    id_extra: usize = 0,

    /// The rect the card hangs from, in window logical coordinates (the
    /// composer's `model_anchor`).
    ///
    ///   ds.chat.agentPicker(@src()).anchor(result.model_anchor.?)
    pub fn anchor(self: AgentPicker, rect: dvui.Rect.Natural) AgentPicker {
        var copy = self;
        copy.anchor_rect = rect;
        return copy;
    }

    /// The card's width, logical px (default `default_width`).
    ///
    ///   ds.chat.agentPicker(@src()).width(600)
    pub fn width(self: AgentPicker, logical: f32) AgentPicker {
        var copy = self;
        copy.width_val = logical;
        return copy;
    }

    /// The tallest the card may be, logical px (default `default_max_height`);
    /// past it the model list scrolls.
    ///
    ///   ds.chat.agentPicker(@src()).maxHeight(380)
    pub fn maxHeight(self: AgentPicker, logical: f32) AgentPicker {
        var copy = self;
        copy.max_height_val = logical;
        return copy;
    }

    /// The rail's providers and which one is selected.
    ///
    ///   ds.chat.agentPicker(@src()).providers(&providers, 1)
    pub fn providers(self: AgentPicker, list: []const Provider, selected: usize) AgentPicker {
        var copy = self;
        copy.providers_val = list;
        copy.selected_provider = selected;
        return copy;
    }

    /// The header's first words: the selected CLI's name.
    ///
    ///   ds.chat.agentPicker(@src()).title("Codex CLI")
    pub fn title(self: AgentPicker, text: []const u8) AgentPicker {
        var copy = self;
        copy.title_val = text;
        return copy;
    }

    /// The dim words after the title: its version and where the list is from.
    ///
    ///   ds.chat.agentPicker(@src()).subtitle("0.160.0 · bundled list")
    pub fn subtitle(self: AgentPicker, text: []const u8) AgentPicker {
        var copy = self;
        copy.subtitle_val = text;
        return copy;
    }

    /// A dim paragraph under the header ("" for none).
    ///
    ///   ds.chat.agentPicker(@src()).notice("Applies after this turn.")
    pub fn notice(self: AgentPicker, text: []const u8) AgentPicker {
        var copy = self;
        copy.notice_val = text;
        return copy;
    }

    /// The caller's zero-terminated search buffer; typing goes here.
    ///
    ///   ds.chat.agentPicker(@src()).search(&search_buffer)
    pub fn search(self: AgentPicker, buffer: *[64]u8) AgentPicker {
        var copy = self;
        copy.search_buffer = buffer;
        return copy;
    }

    /// The models, and the caller's "Show more" flag (set when it is clicked).
    ///
    ///   ds.chat.agentPicker(@src()).models(models, &show_more)
    pub fn models(self: AgentPicker, list: []const Model, show_more: *bool) AgentPicker {
        var copy = self;
        copy.models_val = list;
        copy.show_more = show_more;
        return copy;
    }

    /// The list holds something else than models: what the field and an empty
    /// list say of it, and whether the caller does the searching.
    ///
    ///   ds.chat.agentPicker(@src()).listOf(.{ .search = "Search accounts…", .nothing = "No account matches", .searched = true })
    pub fn listOf(self: AgentPicker, list: List) AgentPicker {
        var copy = self;
        copy.list_val = list;
        return copy;
    }

    /// The Reasoning column's efforts and its dim caption (the model they are
    /// for). No efforts, no column.
    ///
    ///   ds.chat.agentPicker(@src()).efforts(&efforts, "gpt-5.5")
    pub fn efforts(self: AgentPicker, list: []const Effort, caption: []const u8) AgentPicker {
        var copy = self;
        copy.efforts_val = list;
        copy.effort_caption = caption;
        return copy;
    }

    /// The footer's permission modes and the dim note at its right.
    ///
    ///   ds.chat.agentPicker(@src()).modes(&modes, "Changes stay in this project")
    pub fn modes(self: AgentPicker, list: []const Mode, footer: []const u8) AgentPicker {
        var copy = self;
        copy.modes_val = list;
        copy.footer_note = footer;
        return copy;
    }

    /// A line in the danger ink under the modes, for a checked mode the person
    /// should not forget is on: what it means and how to leave it. It wraps.
    ///
    ///   ds.chat.agentPicker(@src()).modes(&modes, "").alert("Nothing asks before it runs. Pick Ask first to turn it off.")
    pub fn alert(self: AgentPicker, text: []const u8) AgentPicker {
        var copy = self;
        copy.alert_val = text;
        return copy;
    }

    /// One switch under the modes, with what it does beside it. Clicking it
    /// reports `.option`; the caller owns the value.
    ///
    ///   ds.chat.agentPicker(@src()).option(.{ .label = "Plan first", .detail = "Nothing changes until you approve the plan", .on = plan_first })
    pub fn option(self: AgentPicker, val: ?Option) AgentPicker {
        var copy = self;
        copy.option_val = val;
        return copy;
    }

    /// Disambiguate instances built from the same `@src()`.
    ///
    ///   ds.chat.agentPicker(@src()).idExtra(index)
    pub fn idExtra(self: AgentPicker, val: usize) AgentPicker {
        var copy = self;
        copy.id_extra = val;
        return copy;
    }

    /// Draw the picker and report what was chosen this frame.
    pub fn draw(self: AgentPicker) Action {
        const theme = tokens.current;
        var action: Action = .none;

        var pop = popover_widget.popover(self.src)
            .anchor(self.anchor_rect)
            .width(self.width_val)
            .maxHeight(self.max_height_val)
            .tag(root_tag)
            .idExtra(self.id_extra)
            .open();
        defer pop.deinit();
        if (pop.dismissed()) action = .close;
        const popover_id = pop.data().id;

        var columns = dvui.box(@src(), .{ .dir = .horizontal }, bareOpts(.both));
        defer columns.deinit();

        if (self.providers_val.len > 0) {
            if (self.drawRail()) |index| action = .{ .provider = index };
            hairline(.vertical);
        }

        var main = dvui.box(@src(), .{ .dir = .vertical, .gap = theme.space_sm }, bareOpts(.both).override(.{
            .padding = .{ .x = if (self.providers_val.len > 0) theme.space_sm else 0 },
        }));
        defer main.deinit();

        self.drawHeader();
        if (self.notice_val.len > 0) drawNotice(self.notice_val);
        if (self.modes_val.len > 0 or self.footer_note.len > 0 or self.alert_val.len > 0 or self.option_val != null) {
            const footer = self.drawFooter();
            if (footer.mode) |index| action = .{ .mode = index };
            if (footer.option) action = .option;
        }

        var middle = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_md }, bareOpts(.both));
        defer middle.deinit();

        // The Reasoning column first, packed at the row's end, so it keeps its
        // width in a narrow picker and the models column, whose details have
        // tooltips, gives way.
        var effort_picked: ?usize = null;
        if (self.efforts_val.len > 0) effort_picked = self.drawEfforts();
        if (self.drawModels(popover_id)) |index| action = .{ .model = index };
        if (effort_picked) |index| action = .{ .effort = index };
        return action;
    }

    fn drawRail(self: AgentPicker) ?usize {
        const theme = tokens.current;
        var rail = dvui.box(@src(), .{ .dir = .vertical, .gap = theme.space_2xs }, bareOpts(.vertical).override(.{
            .padding = .{ .x = theme.space_xs, .w = theme.space_sm },
        }));
        defer rail.deinit();

        var picked: ?usize = null;
        for (self.providers_val, 0..) |provider, index| {
            const selected = index == self.selected_provider;
            if (drawProvider(provider, index, selected, selected and self.title_val.len > 0)) picked = index;
        }
        return picked;
    }

    fn drawHeader(self: AgentPicker) void {
        if (self.title_val.len == 0 and self.subtitle_val.len == 0) return;
        const theme = tokens.current;
        var row = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_sm }, bareOpts(.horizontal).override(.{
            .min_size_content = .{ .h = theme.line_height_md },
            .max_size_content = .height(theme.line_height_md),
        }));
        defer row.deinit();
        if (self.title_val.len > 0) {
            dvui.labelNoFmt(@src(), self.title_val, .{}, labelOpts(ds.fontSemibold(theme.font_size_md), theme.text_primary));
        }
        if (self.subtitle_val.len > 0) {
            dvui.labelNoFmt(@src(), self.subtitle_val, .{}, labelOpts(ds.font(theme.font_size_xs), theme.text_muted));
        }
    }

    const FooterResult = struct { mode: ?usize = null, option: bool = false };

    fn drawFooter(self: AgentPicker) FooterResult {
        const theme = tokens.current;
        var footer = dvui.box(@src(), .{ .dir = .vertical, .gap = theme.space_sm }, bareOpts(.horizontal).override(.{ .gravity_y = 1 }));
        defer footer.deinit();
        hairline(.horizontal);

        // The note sits right of the modes; on a line of its own under them
        // when the row has no room for both, so it is never cut short.
        const note_font = ds.font(theme.font_size_xs);
        const note_width = if (self.footer_note.len > 0) note_font.textSize(self.footer_note).w else 0;
        const beside = self.modes_val.len == 0 or self.footer_note.len == 0 or
            modesWidth(self.modes_val) + theme.space_sm + note_width <= footer.data().contentRect().w;
        const note_opts = labelOpts(note_font, theme.text_muted).override(.{ .tag = note_tag });

        var result: FooterResult = .{};
        if (self.modes_val.len > 0 or self.footer_note.len > 0) {
            var row = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_sm }, bareOpts(.horizontal));
            defer row.deinit();
            if (self.modes_val.len > 0) result.mode = drawModes(self.modes_val);
            if (beside and self.footer_note.len > 0) {
                _ = dvui.spacer(@src(), .{ .expand = .horizontal });
                dvui.labelNoFmt(@src(), self.footer_note, .{}, note_opts);
            }
        }
        if (!beside) dvui.labelNoFmt(@src(), self.footer_note, .{}, note_opts.override(.{ .gravity_y = 0 }));
        if (self.alert_val.len > 0) drawParagraph(@src(), self.alert_val, theme.onDangerSoft(), alert_tag);
        if (self.option_val) |choice| result.option = drawOption(choice);
        return result;
    }

    /// The search field and the model list. Returns the model picked by a
    /// click or by Enter.
    fn drawModels(self: AgentPicker, popover_id: dvui.Id) ?usize {
        const theme = tokens.current;
        var column = dvui.box(@src(), .{ .dir = .vertical, .gap = theme.space_sm }, bareOpts(.both));
        defer column.deinit();

        var keys: SearchKeys = .{};
        if (self.search_buffer) |buffer| keys = drawSearch(buffer, self.list_val.search, popover_id);
        const typed = if (self.search_buffer) |buffer| std.mem.sliceTo(buffer, 0) else "";
        const query = if (self.list_val.searched) "" else typed;
        const show_more_on = if (self.show_more) |flag| flag.* else false;

        const room: []usize = dvui.currentWindow().arena().alloc(usize, self.models_val.len) catch &.{};
        const visible = room[0..visibleModels(self.models_val, query, show_more_on, room)];
        const more = moreAvailable(self.models_val, query, show_more_on);

        // The highlight, as a position in the visible rows.
        var highlight: ?usize = dvui.dataGet(null, popover_id, "_ds_highlight", usize);
        if (highlight == null or keys.query_changed) highlight = initialHighlight(self.models_val, visible);
        if (highlight) |position| {
            if (visible.len == 0) highlight = null else if (position >= visible.len) highlight = visible.len - 1;
        }
        var moved = false;
        for (0..keys.down) |_| highlight = moveHighlight(highlight, visible.len, 1);
        for (0..keys.up) |_| highlight = moveHighlight(highlight, visible.len, -1);
        if (keys.down + keys.up > 0) moved = true;

        var picked: ?usize = null;
        if (keys.enter) {
            if (highlight) |position| picked = visible[position];
        }

        // The bar sits beside the rows, not over them: dvui places an overlay
        // bar a fraction of a pixel left of the edge (gravity 0.999), so it
        // snaps a pixel off the edge, or onto half a pixel and one narrower,
        // and it covers the check marks. Beside them it ends at the list's
        // edge on whole physical pixels, and `modelScrollArea` makes it whole
        // from the frame it first shows.
        var scroll = modelScrollArea(@src(), .{
            .expand = .both,
            .background = false,
            .margin = dvui.Rect.all(0),
            .padding = dvui.Rect.all(0),
            .min_size_content = .{ .h = listHeight(self.models_val, visible, more) },
            .color_text = .{ .color = theme.text_muted },
        });
        defer scroll.deinit();
        var rows = dvui.box(@src(), .{ .dir = .vertical }, bareOpts(.horizontal));
        defer rows.deinit();

        for (visible, 0..) |model_index, position| {
            const row = drawModelRow(self.models_val[model_index], model_index, highlight == position, moved and highlight == position);
            if (row.clicked) picked = model_index;
            if (row.pointed) highlight = position;
        }
        if (visible.len == 0) drawNoMatch(self.list_val.nothing);
        if (more and drawMoreRow()) {
            if (self.show_more) |flag| flag.* = true;
        }

        if (highlight) |position| {
            dvui.dataSet(null, popover_id, "_ds_highlight", position);
        } else {
            dvui.dataRemove(null, popover_id, "_ds_highlight");
        }
        return picked;
    }

    fn drawEfforts(self: AgentPicker) ?usize {
        const theme = tokens.current;
        var column = dvui.box(@src(), .{ .dir = .vertical }, bareOpts(.vertical).override(.{
            .min_size_content = .{ .w = reasoning_width },
            .max_size_content = .width(reasoning_width),
            .gravity_x = 1,
        }));
        defer column.deinit();
        {
            var header = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_xs }, bareOpts(.horizontal).override(.{
                .min_size_content = .{ .h = theme.chrome_control_height },
                .max_size_content = .height(theme.chrome_control_height),
                .padding = .{ .x = theme.space_sm, .w = theme.space_sm },
            }));
            defer header.deinit();
            dvui.labelNoFmt(@src(), reasoning_title, .{}, labelOpts(ds.fontSemibold(theme.font_size_sm), theme.text_secondary));
            _ = dvui.spacer(@src(), .{ .expand = .horizontal });
            if (self.effort_caption.len > 0) {
                dvui.labelNoFmt(@src(), self.effort_caption, .{}, labelOpts(ds.font(theme.font_size_xs), theme.text_muted));
            }
        }
        // In a short window the levels scroll, so the last one is never cut off
        // under the footer.
        const levels: f32 = @floatFromInt(self.efforts_val.len);
        var scroll = modelScrollArea(@src(), .{
            .expand = .both,
            .background = false,
            .margin = dvui.Rect.all(0),
            .padding = dvui.Rect.all(0),
            .min_size_content = .{ .h = levels * theme.chrome_control_height },
            .color_text = .{ .color = theme.text_muted },
        });
        defer scroll.deinit();
        var rows = dvui.box(@src(), .{ .dir = .vertical }, bareOpts(.horizontal));
        defer rows.deinit();
        var picked: ?usize = null;
        for (self.efforts_val, 0..) |effort, index| {
            if (drawEffortRow(effort, index)) picked = index;
        }
        return picked;
    }
};

// ─── Pure helpers ─────────────────────────────────────────────────────────────

/// Whether `model` answers `query`: a case-insensitive substring of its label
/// or its detail. A blank query matches every model.
pub fn matches(model: AgentPicker.Model, query: []const u8) bool {
    const needle = std.mem.trim(u8, query, " \t");
    if (needle.len == 0) return true;
    return std.ascii.findIgnoreCase(model.label, needle) != null or
        std.ascii.findIgnoreCase(model.detail, needle) != null;
}

/// The models to list, as indices into `list`, written to `out`; returns how
/// many. A hidden model is listed after "Show more", when the search finds it,
/// or when it is the checked one.
pub fn visibleModels(list: []const AgentPicker.Model, query: []const u8, show_more: bool, out: []usize) usize {
    const searching = std.mem.trim(u8, query, " \t").len > 0;
    var count: usize = 0;
    for (list, 0..) |model, index| {
        if (count == out.len) break;
        if (!matches(model, query)) continue;
        if (model.hidden and !(show_more or searching or model.checked)) continue;
        out[count] = index;
        count += 1;
    }
    return count;
}

/// Whether the list ends in a "Show more" row: some model is still hidden.
pub fn moreAvailable(list: []const AgentPicker.Model, query: []const u8, show_more: bool) bool {
    if (show_more or std.mem.trim(u8, query, " \t").len > 0) return false;
    for (list) |model| {
        if (model.hidden and !model.checked) return true;
    }
    return false;
}

/// The highlight after one step of `delta` (+1 down, -1 up) through `count`
/// rows, wrapping at both ends. No highlight yet starts at the first row going
/// down and the last going up; one past the end is clamped first.
pub fn moveHighlight(current: ?usize, count: usize, delta: i32) ?usize {
    if (count == 0) return null;
    const position = current orelse return if (delta > 0) 0 else count - 1;
    const clamped = @min(position, count - 1);
    if (delta > 0) return if (clamped + 1 >= count) 0 else clamped + 1;
    return if (clamped == 0) count - 1 else clamped - 1;
}

/// Where the highlight starts: on the checked model's row, else the first.
pub fn initialHighlight(list: []const AgentPicker.Model, visible: []const usize) ?usize {
    if (visible.len == 0) return null;
    for (visible, 0..) |model_index, position| {
        if (list[model_index].checked) return position;
    }
    return 0;
}

/// A model row's height, logical px: one control for a label alone; a label
/// line, a detail line and `space_2xs` above and below for two.
pub fn modelRowHeight(model: AgentPicker.Model) f32 {
    const theme = tokens.current;
    if (model.detail.len == 0) return theme.chrome_control_height;
    return theme.line_height_md + theme.line_height_xs + 2 * theme.space_2xs;
}

/// The model list's whole height: its rows, the "Show more" row, or the one
/// "No model matches" row.
pub fn listHeight(list: []const AgentPicker.Model, visible: []const usize, more: bool) f32 {
    const theme = tokens.current;
    var total: f32 = 0;
    for (visible) |model_index| total += modelRowHeight(list[model_index]);
    if (visible.len == 0) total += theme.chrome_control_height;
    if (more) total += theme.chrome_control_height;
    return total;
}

/// A mode segment's paint.
pub const ModeColors = struct { fill: dvui.Color, fill_hover: dvui.Color, text: dvui.Color };

/// The checked segment is raised (`surface_4`); a checked danger one takes the
/// danger tint; the others are bare, muted text.
pub fn modeColors(mode: AgentPicker.Mode) ModeColors {
    const theme = tokens.current;
    if (mode.checked and mode.danger) return .{ .fill = theme.dangerSoft(), .fill_hover = theme.dangerSoftHover(), .text = theme.onDangerSoft() };
    if (mode.checked) return .{ .fill = theme.surface_4, .fill_hover = theme.surface_4, .text = theme.text_primary };
    return .{ .fill = .transparent, .fill_hover = ds.alpha(.white, theme.opacity_ghost_hover), .text = theme.text_muted };
}

// ─── Drawing ──────────────────────────────────────────────────────────────────

/// No inset, no paint: a box whose rect is its children's.
fn bareOpts(expand: dvui.Options.Expand) dvui.Options {
    return .{ .expand = expand, .margin = dvui.Rect.all(0), .padding = dvui.Rect.all(0), .background = false };
}

/// A label with no inset of its own, centred on its row.
fn labelOpts(font: dvui.Font, color: dvui.Color) dvui.Options {
    return .{
        .font = font,
        .color_text = .{ .color = color },
        .padding = dvui.Rect.all(0),
        .margin = dvui.Rect.all(0),
        .gravity_y = 0.5,
    };
}

/// A list's scroll area (the models, the reasoning levels), its bar beside the
/// rows. On the frame a bar
/// first shows, dvui places it at `ScrollBarWidget.defaults`' size (10 logical
/// px) and only rounds that up to whole physical pixels once it has measured
/// the bar, so at 1.75 a new bar's 17.5 px start on half a pixel and snap to
/// 17, one short of the 18 it asks for. The area is made with that default
/// already whole, and the default put back.
fn modelScrollArea(src: std.builtin.SourceLocation, opts: dvui.Options) *dvui.ScrollAreaWidget {
    const bar_default = dvui.ScrollBarWidget.defaults.min_size_content;
    defer dvui.ScrollBarWidget.defaults.min_size_content = bar_default;
    if (bar_default) |size| {
        const scale = ds.pixelScale();
        dvui.ScrollBarWidget.defaults.min_size_content = .{ .w = wholeUpPx(size.w, scale), .h = wholeUpPx(size.h, scale) };
    }
    return dvui.scrollArea(src, .{ .vertical_bar = .auto, .horizontal_bar = .hide }, opts);
}

/// A logical length rounded UP to whole physical pixels, as dvui rounds a
/// measured size (less a thousandth for what f32 adds).
fn wholeUpPx(logical: f32, scale: f32) f32 {
    if (scale <= 0 or logical <= 0) return logical;
    return @ceil(logical * scale - 0.001) / scale;
}

/// One line of text in a box exactly `height` tall.
fn textLine(src: std.builtin.SourceLocation, text: []const u8, font: dvui.Font, color: dvui.Color, height: f32) void {
    var line = dvui.box(src, .{}, bareOpts(.horizontal).override(.{
        .min_size_content = .{ .h = height },
        .max_size_content = .height(height),
    }));
    defer line.deinit();
    dvui.labelNoFmt(@src(), text, .{}, labelOpts(font, color));
}

/// A 1 px `border_subtle` rule across (`.horizontal`) or down (`.vertical`).
fn hairline(direction: dvui.enums.Direction) void {
    const theme = tokens.current;
    const thickness = ds.borderPx(theme.border_width, ds.pixelScale());
    const along: dvui.Options.Expand = if (direction == .horizontal) .horizontal else .vertical;
    _ = dvui.box(@src(), .{}, .{
        .expand = along,
        .background = true,
        .color_fill = .{ .color = theme.border_subtle },
        .margin = dvui.Rect.all(0),
        .padding = dvui.Rect.all(0),
        .min_size_content = if (direction == .horizontal) .{ .h = thickness } else .{ .w = thickness },
        .max_size_content = if (direction == .horizontal) .height(thickness) else .width(thickness),
    }).deinit();
}

/// An icon `size` square, centred on the line. `gravity_x` is where it packs in
/// a horizontal box: 0 after what came before it, 1 at the box's end; 0.5
/// centres it in the whole box, whatever else is in it.
fn drawIcon(src: std.builtin.SourceLocation, source: ds.Source, color: dvui.Color, size: f32, gravity_x: f32) void {
    if (source.resolveToTvg()) |resolved| {
        dvui.icon(src, resolved.name, resolved.bytes, .{
            .fill_color = .{ .color = color },
            .stroke_color = .{ .color = color },
        }, .{
            .gravity_x = gravity_x,
            .gravity_y = 0.5,
            .min_size_content = .{ .w = size, .h = size },
            .max_size_content = .size(.{ .w = size, .h = size }),
        });
    }
}

/// A row button's common options: full width, `radius_md`, no inset beyond
/// `padding`, a content box exactly `content_height` tall.
fn rowOpts(id_extra: usize, tag: ?[]const u8, content_height: f32, padding: dvui.Rect) dvui.Options {
    const theme = tokens.current;
    return .{
        .id_extra = id_extra,
        .tag = tag,
        .expand = .horizontal,
        .corners = dvui.CornerRect.round(theme.radius_md),
        .margin = dvui.Rect.all(0),
        .padding = padding,
        .min_size_content = .{ .h = content_height },
        .max_size_content = .height(content_height),
    };
}

fn ghostFill(button: *dvui.ButtonWidget, raised: bool) dvui.Color {
    const theme = tokens.current;
    if (dvui.captured(button.data().id)) return theme.surface_4;
    if (raised or button.hover) return theme.surface_3;
    return .transparent;
}

/// `named`: its name stands beside it already, so no tooltip says it.
fn drawProvider(provider: AgentPicker.Provider, index: usize, selected: bool, named: bool) bool {
    const theme = tokens.current;
    const scale = ds.pixelScale();
    // A glyph is an icon's size; a letter needs a whole line of its text.
    const inner = if (provider.icon != null) theme.chrome_control_height * theme.icon_button_ratio else theme.line_height_sm;
    const square = pixels.squareMetrics(theme.chrome_control_height, inner, scale);

    // A box the button's size holds the tooltip, as the composer's attach
    // button does: the bubble is the whole button's sibling, flush under it,
    // not the inset glyph's.
    var holder = dvui.box(@src(), .{}, .{ .id_extra = index, .margin = dvui.Rect.all(0), .padding = dvui.Rect.all(0) });
    defer holder.deinit();
    const clicked = drawProviderButton(provider, index, selected, square);
    if (!named) ds.tooltip(@src(), holder.data().rectScale().r).text(provider.name).draw();
    return clicked;
}

fn drawProviderButton(provider: AgentPicker.Provider, index: usize, selected: bool, square: ds.Square) bool {
    const theme = tokens.current;
    var button: dvui.ButtonWidget = undefined;
    button.init(@src(), .{ .draw_focus = ds.focusVisible() }, .{
        .id_extra = index,
        .tag = if (index < max_providers) provider_tags[index] else null,
        .corners = dvui.CornerRect.round(theme.radius_md),
        .margin = dvui.Rect.all(0),
        .padding = dvui.Rect.all(square.inset),
        .min_size_content = .{ .w = square.content, .h = square.content },
        .max_size_content = .size(.{ .w = square.content, .h = square.content }),
    });
    defer button.deinit();
    defer button.drawFocus();
    button.processEvents();
    button.data().borderAndBackground(.{ .fill_color = .{ .color = ghostFill(&button, selected) } });

    const ink = if (!provider.installed) theme.text_ghost else if (selected) theme.text_primary else theme.text_secondary;
    if (provider.icon) |source| {
        drawIcon(@src(), source, ink, square.content, 0.5);
    } else if (provider.name.len > 0) {
        const initial_len = std.unicode.utf8ByteSequenceLength(provider.name[0]) catch 1;
        dvui.labelNoFmt(@src(), provider.name[0..@min(initial_len, provider.name.len)], .{}, labelOpts(ds.fontSemibold(theme.font_size_sm), ink).override(.{ .gravity_x = 0.5 }));
    }

    if (selected) {
        // The accent bar, in the rail's left gutter: as tall as the glyph,
        // `space_3xs` wide, every edge on a whole physical pixel.
        const rect = button.data().borderRectScale();
        const bar: dvui.Rect.Physical = .{
            .x = @round(rect.r.x - theme.space_xs * rect.s),
            .y = @round(rect.r.y + square.inset * rect.s),
            .w = @max(1, @round(theme.space_3xs * rect.s)),
            .h = @round(square.content * rect.s),
        };
        bar.fill(dvui.CornerRect.Physical.round(bar.w / 2), .{ .color = .{ .color = theme.accent }, .fade = 1.0 });
    }
    return button.clicked();
}

const RowResult = struct { clicked: bool, pointed: bool };

fn drawModelRow(model: AgentPicker.Model, model_index: usize, highlighted: bool, scroll_into_view: bool) RowResult {
    const theme = tokens.current;
    const content_height = modelRowHeight(model) - 2 * theme.space_2xs;
    var button: dvui.ButtonWidget = undefined;
    button.init(@src(), .{ .draw_focus = ds.focusVisible() }, rowOpts(
        model_index,
        if (model_index < max_models) model_tags[model_index] else null,
        content_height,
        ds.paddingXY(theme.space_sm, theme.space_2xs),
    ));
    defer button.deinit();
    defer button.drawFocus();
    button.processEvents();

    // The pointer moves the highlight only when it moves, so a pointer resting
    // on a row does not take it back from the arrow keys.
    const rect = button.data().borderRectScale().r;
    var pointed = false;
    for (dvui.events()) |*event| {
        if (event.evt == .mouse and event.evt.mouse.action == .motion and rect.contains(event.evt.mouse.p)) pointed = true;
    }
    const fill = if (dvui.captured(button.data().id)) theme.surface_4 else if (highlighted) theme.surface_3 else dvui.Color.transparent;
    button.data().borderAndBackground(.{ .fill_color = .{ .color = fill } });
    if (scroll_into_view) dvui.scrollTo(.{ .screen_rect = rect });

    {
        var line = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_sm }, bareOpts(.both));
        defer line.deinit();
        // The check mark first, packed at the end, so a narrow row elides its
        // text rather than lose the mark.
        if (model.checked) drawIcon(@src(), ds.Source.namedIcon("check", ds.icons.check), theme.accent, theme.chrome_control_height * theme.icon_button_ratio, 1);
        {
            var text = dvui.box(@src(), .{ .dir = .vertical }, bareOpts(.horizontal));
            defer text.deinit();
            textLine(@src(), model.label, ds.font(theme.font_size_md), theme.text_primary, theme.line_height_md);
            if (model.detail.len > 0) {
                textLine(@src(), model.detail, ds.font(theme.font_size_xs), theme.text_muted, theme.line_height_xs);
            }
        }
    }
    const tip = if (model.tooltip.len > 0) model.tooltip else model.detail;
    if (tip.len > 0) ds.tooltip(@src(), rect).text(tip).draw();
    return .{ .clicked = button.clicked(), .pointed = pointed };
}

fn drawNoMatch(words: []const u8) void {
    const theme = tokens.current;
    var row = dvui.box(@src(), .{}, bareOpts(.horizontal).override(.{
        .padding = ds.paddingXY(theme.space_sm, 0),
        .min_size_content = .{ .h = theme.chrome_control_height },
        .max_size_content = .height(theme.chrome_control_height),
    }));
    defer row.deinit();
    dvui.labelNoFmt(@src(), words, .{}, labelOpts(ds.font(theme.font_size_md), theme.text_muted));
}

fn drawMoreRow() bool {
    const theme = tokens.current;
    const content_height = theme.chrome_control_height - 2 * theme.space_2xs;
    var button: dvui.ButtonWidget = undefined;
    button.init(@src(), .{ .draw_focus = ds.focusVisible() }, rowOpts(0, more_tag, content_height, ds.paddingXY(theme.space_sm, theme.space_2xs)));
    defer button.deinit();
    defer button.drawFocus();
    button.processEvents();
    button.data().borderAndBackground(.{ .fill_color = .{ .color = ghostFill(&button, false) } });
    var line = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_2xs }, bareOpts(.both));
    defer line.deinit();
    dvui.labelNoFmt(@src(), show_more_text, .{}, labelOpts(ds.font(theme.font_size_md), theme.text_muted));
    drawIcon(@src(), ds.Source.namedIcon("chevron-down", ds.icons.chevron_down), theme.text_muted, theme.chrome_control_height * theme.icon_button_ratio, 0);
    return button.clicked();
}

fn drawEffortRow(effort: AgentPicker.Effort, index: usize) bool {
    const theme = tokens.current;
    const content_height = theme.chrome_control_height - 2 * theme.space_2xs;
    var button: dvui.ButtonWidget = undefined;
    button.init(@src(), .{ .draw_focus = ds.focusVisible() }, rowOpts(
        index,
        if (index < max_efforts) effort_tags[index] else null,
        content_height,
        ds.paddingXY(theme.space_sm, theme.space_2xs),
    ));
    defer button.deinit();
    defer button.drawFocus();
    button.processEvents();
    button.data().borderAndBackground(.{ .fill_color = .{ .color = ghostFill(&button, false) } });
    var line = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_sm }, bareOpts(.both));
    defer line.deinit();
    dvui.labelNoFmt(@src(), effort.label, .{}, labelOpts(ds.font(theme.font_size_md), if (effort.checked) theme.text_primary else theme.text_secondary));
    _ = dvui.spacer(@src(), .{ .expand = .horizontal });
    if (effort.checked) drawIcon(@src(), ds.Source.namedIcon("check", ds.icons.check), theme.accent, theme.chrome_control_height * theme.icon_button_ratio, 1);
    return button.clicked();
}

/// A mode segment's padding each side, logical px: `space_sm` inside its pill,
/// which sits `space_3xs` inside the segment.
fn segmentSide(scale: f32) f32 {
    const theme = tokens.current;
    return ds.snapPx(theme.space_sm + ds.snapPx(theme.space_3xs, scale), scale);
}

/// The segmented control's width, logical px: each label with its padding,
/// and the track's border.
fn modesWidth(list: []const AgentPicker.Mode) f32 {
    const theme = tokens.current;
    const scale = ds.pixelScale();
    const font = ds.fontMedium(theme.font_size_sm);
    var total: f32 = 2 * ds.borderPx(theme.border_width, scale);
    for (list) |mode| total += font.textSize(mode.label).w + 2 * segmentSide(scale);
    return total;
}

/// The segmented control: a `surface_1` track one control tall, a segment per
/// mode filling it edge to edge (so each is a full hit target), its pill drawn
/// `space_3xs` inside, which leaves `2 * space_3xs` between two pills.
fn drawModes(list: []const AgentPicker.Mode) ?usize {
    const theme = tokens.current;
    const scale = ds.pixelScale();
    const edge = ds.borderPx(theme.border_width, scale);
    const inner = ds.snapPx(theme.space_3xs, scale);
    const segment_height = theme.chrome_control_height - 2 * edge;

    var track = dvui.box(@src(), .{ .dir = .horizontal }, .{
        .background = true,
        .color_fill = .{ .color = theme.surface_1 },
        .color_border = .{ .color = theme.border_subtle },
        .border = dvui.Rect.all(edge),
        .corners = dvui.CornerRect.round(theme.radius_md),
        .margin = dvui.Rect.all(0),
        .padding = dvui.Rect.all(0),
        .gravity_y = 0.5,
    });
    defer track.deinit();

    var picked: ?usize = null;
    for (list, 0..) |mode, index| {
        const colors = modeColors(mode);
        var button: dvui.ButtonWidget = undefined;
        button.init(@src(), .{ .draw_focus = ds.focusVisible() }, .{
            .id_extra = index,
            .tag = if (index < max_modes) mode_tags[index] else null,
            .corners = dvui.CornerRect.round(theme.radius_sm),
            .margin = dvui.Rect.all(0),
            .padding = ds.paddingXY(segmentSide(scale), 0),
            .min_size_content = .{ .h = segment_height },
            .max_size_content = .height(segment_height),
        });
        defer button.deinit();
        defer button.drawFocus();
        button.processEvents();
        const fill = if (button.hover and !mode.checked) colors.fill_hover else colors.fill;
        if (fill.a > 0) {
            const box = button.data().borderRectScale();
            box.r.insetAll(inner * box.s).fill(dvui.CornerRect.Physical.round(theme.radius_sm * box.s), .{ .color = .{ .color = fill }, .fade = 1.0 });
        }
        dvui.labelNoFmt(@src(), mode.label, .{}, labelOpts(ds.fontMedium(theme.font_size_sm), colors.text));
        if (button.clicked()) picked = index;
    }
    return picked;
}

/// The switch under the modes, one control tall, its line beside it or under
/// it when the row has no room for both (as the footer's note).
fn drawOption(choice: AgentPicker.Option) bool {
    const theme = tokens.current;
    const detail_font = ds.font(theme.font_size_xs);
    const detail_opts = labelOpts(detail_font, theme.text_muted).override(.{ .tag = option_detail_tag });
    var on = choice.on;
    var changed = false;
    var beside = false;
    {
        var row = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_sm }, bareOpts(.horizontal).override(.{
            .min_size_content = .{ .h = theme.chrome_control_height },
        }));
        defer row.deinit();
        var holder = dvui.box(@src(), .{ .dir = .horizontal }, bareOpts(.none).override(.{ .gravity_y = 0.5, .tag = option_tag }));
        changed = ds.toggle(@src(), &on).size(.sm).label(choice.label).draw();
        const held = holder.data().rect.w;
        holder.deinit();
        beside = held + theme.space_sm + detail_font.textSize(choice.detail).w <= row.data().contentRect().w;
        if (beside and choice.detail.len > 0) dvui.labelNoFmt(@src(), choice.detail, .{}, detail_opts.override(.{ .expand = .horizontal }));
    }
    if (!beside and choice.detail.len > 0) drawParagraph(@src(), choice.detail, theme.text_muted, option_detail_tag);
    return changed;
}

/// The dim paragraph under the header, wrapped to the column.
fn drawNotice(text: []const u8) void {
    drawParagraph(@src(), text, tokens.current.text_muted, null);
}

/// Words in the small size, wrapped to the column: never cut.
fn drawParagraph(src: std.builtin.SourceLocation, text: []const u8, color: dvui.Color, tag_name: ?[]const u8) void {
    const theme = tokens.current;
    var layout = dvui.textLayout(src, .{ .break_lines = true }, .{
        .tag = tag_name,
        .expand = .horizontal,
        .background = false,
        .padding = dvui.Rect.all(0),
        .margin = dvui.Rect.all(0),
        .font = ds.font(theme.font_size_xs),
        .color_text = .{ .color = color },
    });
    defer layout.deinit();
    layout.addText(text, .{});
}

const SearchKeys = struct { up: usize = 0, down: usize = 0, enter: bool = false, query_changed: bool = false };

/// The search field: a search glyph and a one-line entry in a `surface_1` box
/// one control tall. Up, Down and Enter are taken before the entry sees them;
/// everything else (Left and Right too) is the entry's. It keeps the keyboard
/// while the popover has it, so typing anywhere in the picker lands here, until
/// Tab moves on to the picker's other controls.
fn drawSearch(buffer: *[64]u8, placeholder: []const u8, popover_id: dvui.Id) SearchKeys {
    const theme = tokens.current;
    const scale = ds.pixelScale();
    const edge = ds.borderPx(theme.border_width, scale);
    const glyph = theme.chrome_control_height * theme.icon_button_ratio;
    // The entry fills the field's height, a full hit target, its one line
    // centred on whole pixels.
    const inside = theme.chrome_control_height - 2 * edge;
    const above = ds.snapPx((inside - theme.line_height_md) / 2, scale);

    var field = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_sm }, .{
        .expand = .horizontal,
        .background = true,
        .color_fill = .{ .color = theme.surface_1 },
        .color_border = .{ .color = theme.border_input },
        .border = dvui.Rect.all(edge),
        .corners = dvui.CornerRect.round(theme.radius_md),
        .margin = dvui.Rect.all(0),
        .padding = ds.paddingXY(theme.space_sm - edge, 0),
        .min_size_content = .{ .h = inside },
        .max_size_content = .height(inside),
    });
    defer field.deinit();
    drawIcon(@src(), ds.Source.namedIcon("search", ds.icons.search), theme.text_muted, glyph, 0);

    var entry: dvui.TextEntryWidget = undefined;
    entry.init(@src(), .{
        .text = .{ .buffer = buffer },
        .placeholder = placeholder,
        .placeholder_color = theme.text_ghost,
        .focus_border = false,
    }, .{
        .tag = search_tag,
        .expand = .horizontal,
        .background = false,
        .border = dvui.Rect.all(0),
        .margin = dvui.Rect.all(0),
        .padding = .{ .y = above, .h = inside - theme.line_height_md - above },
        .font = ds.font(theme.font_size_md),
        .color_text = .{ .color = theme.text_primary },
        .min_size_content = .{ .h = theme.line_height_md },
        .max_size_content = .height(theme.line_height_md),
    });
    defer entry.deinit();

    var keys: SearchKeys = .{};
    for (dvui.events()) |*event| {
        if (!entry.matchEvent(event)) continue;
        if (event.evt == .key) {
            const key = event.evt.key;
            if (key.action == .down or key.action == .repeat) {
                switch (key.code) {
                    .up => {
                        event.handle(@src(), entry.data());
                        keys.up += 1;
                        continue;
                    },
                    .down => {
                        event.handle(@src(), entry.data());
                        keys.down += 1;
                        continue;
                    },
                    .enter, .kp_enter => {
                        event.handle(@src(), entry.data());
                        if (key.action == .down) keys.enter = true;
                        continue;
                    },
                    else => {},
                }
            }
        }
        entry.processEvent(event);
    }
    entry.draw();
    keys.query_changed = entry.text_changed;

    // Type-to-search: while this popover has the keyboard, the entry has it,
    // whichever row was clicked last. Tab is the way out of it, to the rail,
    // the rows and the footer's controls; a press of the mouse gives it back.
    const entry_id = entry.data().id;
    const left_by_tab = dvui.dataGetPtrDefault(null, popover_id, "left_by_tab", bool, false);
    if (dvui.focusedSubwindowId() == popover_id) {
        for (dvui.events()) |*event| switch (event.evt) {
            .key => |key| if (key.code == .tab and key.action == .down) {
                left_by_tab.* = true;
            },
            .mouse => |mouse| if (mouse.action == .press) {
                left_by_tab.* = false;
            },
            else => {},
        };
        // Past the last control dvui focuses nothing for one Tab, then starts
        // over at the first: left alone too.
        if (dvui.focusedWidgetId() != entry_id and !left_by_tab.*) dvui.focusWidget(entry_id, popover_id, null);
    }
    return keys;
}
