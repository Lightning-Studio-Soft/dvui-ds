/// ToolCard — one tool call, collapsed to a single row. CONTRACT:
///   - Row: status dot (running = warn colour with a slow pulse, ok = success green,
///     failed = destructive, denied = muted), mono tool name, secondary summary
///     (single line, ellipsized), chevron on the right when `details` is non-empty.
///     The card fits any width: the chevron keeps its whole size, and the name and
///     the summary share what the row has left and never ask for more, so a long
///     summary ellipsizes first and a long name after it.
///   - Click toggles `expanded_state.*` (when provided); expanded shows `details`
///     in a mono block on `surface_0` below the row.
///   - `link(text, &opened)`: the summary's place holds `text` as a link (accent,
///     underlined, a tab stop); a click on it, or Enter / Space while it has the
///     keyboard, sets `opened` instead of toggling.
///   - Container: `surface_1` fill, `border_subtle` border, corners round(radius_sm),
///     hover lifts to `surface_2`.
///   - Height stays constant while running (no layout jumps as text arrives): every
///     status draws the same row (dot + name + one ellipsized summary line), so a
///     summary that grows or a status that flips never changes the row height.
///
/// Usage:
///   ds.chat.toolCard(@src(), "set_component", "Ball / MeshRenderer.color", .ok).draw();
///   ds.chat.toolCard(@src(), "screenshot", "waiting for the frame", .running).idExtra(index).draw();
///   ds.chat.toolCard(@src(), "Read", "src/main.zig", .ok).details(file_text).expanded(&open).draw();
///   ds.chat.toolCard(@src(), "Write", path, .ok).link("DESIGN.md", &opened).draw(); // then open it
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("../../ds.zig");
const tokens = @import("../../tokens.zig");
const anim = @import("../../anim/anim.zig");
const motion = @import("../../motion.zig");

const Color = dvui.Color;

/// Lifecycle of a tool call as the agent stream reports it.
pub const ToolStatus = enum { running, ok, failed, denied };

// The status palette lives in the theme now (`warning` / `success`), so a tool
// card's dots, an error card's tint and a status pill all come from one place.

/// The running dot breathes between full opacity and this floor.
const pulse_floor: f32 = 0.35;
/// One half-cycle (bright → dim or dim → bright) of the running pulse.
const pulse_half_period: i32 = motion.slower * 2;
/// Status dot diameter — matches the `badge` dot so the two line up in a list.
const dot_diameter: f32 = 8;
/// The least width a link in the summary's place keeps, so it stays a target a
/// pointer can hit: WCAG 2.2's minimum target size (2.5.8), 24 CSS px.
const link_min_width: f32 = 24;

pub fn toolCard(src: std.builtin.SourceLocation, name: []const u8, summary: []const u8, status: ToolStatus) ToolCard {
    return .{ .src = src, .name = name, .summary = summary, .status = status };
}

pub const ToolCard = struct {
    src: std.builtin.SourceLocation,
    name: []const u8,
    summary: []const u8,
    status: ToolStatus,
    details_text: []const u8 = "",
    expanded_state: ?*bool = null,
    link_text: []const u8 = "",
    link_opened: ?*bool = null,
    id_extra: usize = 0,

    /// Arguments / result text shown when expanded (mono).
    pub fn details(self: ToolCard, val: []const u8) ToolCard {
        var copy = self;
        copy.details_text = val;
        return copy;
    }

    /// Caller-owned expansion state (immediate mode).
    pub fn expanded(self: ToolCard, val: *bool) ToolCard {
        var copy = self;
        copy.expanded_state = val;
        return copy;
    }

    /// **A path you can open** in the summary's place: `text` drawn as a link (accent,
    /// underlined) that sets `opened.*` when it is clicked — or when Enter or Space
    /// is pressed while it holds the keyboard (it is a tab stop) — instead of
    /// expanding the card. A click anywhere else on the card still expands it.
    /// The caller opens the file and clears `opened`.
    pub fn link(self: ToolCard, text: []const u8, opened: *bool) ToolCard {
        var copy = self;
        copy.link_text = text;
        copy.link_opened = opened;
        return copy;
    }

    /// Disambiguate identity when used in a loop / list.
    pub fn idExtra(self: ToolCard, val: usize) ToolCard {
        var copy = self;
        copy.id_extra = val;
        return copy;
    }

    /// Whether a click can expand / collapse this card: it needs both details to
    /// show and caller-owned state to flip.
    pub fn isToggleable(self: ToolCard) bool {
        return self.details_text.len > 0 and self.expanded_state != null;
    }

    /// Whether the details block is showing this frame.
    pub fn isExpanded(self: ToolCard) bool {
        const state = self.expanded_state orelse return false;
        return state.* and self.details_text.len > 0;
    }

    /// Draw the widget.
    pub fn draw(self: ToolCard) void {
        const theme = tokens.current;
        const toggleable = self.isToggleable();
        const is_expanded = self.isExpanded();

        var card = dvui.box(self.src, .{ .dir = .vertical }, containerOpts(theme, self.id_extra));
        defer card.deinit();

        // The whole card is the hover / click target. Its fill + border are drawn
        // by hand after the hover test so the lift lands on the same frame.
        // A click that lands on the link (where it was drawn last frame — the
        // card sees the press before its children exist) opens instead.
        var hovered = false;
        const linked = self.link_opened != null and self.link_text.len > 0;
        const cursor: dvui.enums.Cursor = if (toggleable or linked) .hand else .arrow;
        if (dvui.clickedEx(card.data(), .{ .hovered = &hovered, .hover_cursor = cursor })) |event| {
            if (linked and onLink(card.data().id, event)) {
                self.link_opened.?.* = true;
            } else if (self.expanded_state) |state| {
                if (toggleable) state.* = !state.*;
            }
        }
        drawContainer(card.data(), hovered, theme);

        {
            var header = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_sm }, headerOpts(theme));
            defer header.deinit();

            const chevron = self.details_text.len > 0;
            if (chevron) drawChevron(is_expanded);

            drawStatusDot(header.data().id, self.status, theme);

            // The name and the summary share what the row has left after the
            // dot, the chevron and the gaps, and neither asks for more, so a
            // long one ellipsizes instead of pushing the row past the card.
            // The name leaves the summary its gap and its padding, or a link
            // its whole target.
            const gap = theme.space_sm;
            const chevron_width: f32 = if (chevron) theme.icon_sm + gap else 0;
            const room = @max(0, header.data().contentRect().w - chevron_width - dot_diameter - gap);
            const summary_floor = if (linked) link_min_width else labelInset();
            const name_width = drawName(self.name, @max(0, room - gap - summary_floor), theme);
            const summary_room = @max(0, room - name_width - gap);

            // The summary takes that leftover width and ellipsizes (single
            // line); a link takes its place.
            if (linked) {
                if (drawLink(card.data().id, self.link_text, summary_room, theme)) self.link_opened.?.* = true;
            } else {
                dvui.labelNoFmt(@src(), self.summary, .{}, .{
                    .color_text = .{ .color = theme.text_secondary },
                    .font = ds.font(theme.font_size_md),
                    .expand = .horizontal,
                    .gravity_y = 0.5,
                    .max_size_content = .width(@max(0, summary_room - labelInset())),
                });
            }
        }

        if (is_expanded) {
            var block = dvui.box(@src(), .{ .dir = .vertical }, detailsOpts(theme));
            defer block.deinit();
            dvui.labelNoFmt(@src(), self.details_text, .{}, .{
                .color_text = .{ .color = theme.text_secondary },
                .font = monoFont(theme.font_size_sm),
                .expand = .horizontal,
            });
        }
    }
};

/// Where the card remembers its link's rectangle between frames.
const link_rect_key = "_link_rect";

/// Whether the card's click `event` landed on the link, as the link was drawn
/// last frame. A key press never does: the link takes its own keys.
fn onLink(card_id: dvui.Id, event: dvui.Event.EventTypes) bool {
    const rect = dvui.dataGet(null, card_id, link_rect_key, dvui.Rect.Physical) orelse return false;
    return switch (event) {
        .mouse => |mouse| rect.contains(mouse.p),
        else => false,
    };
}

/// The chevron, drawn first and packed at the row's end, so it keeps its whole
/// size however long the name and the summary are.
fn drawChevron(expanded: bool) void {
    var holder = dvui.box(@src(), .{}, .{
        .gravity_x = 1,
        .gravity_y = 0.5,
        .margin = dvui.Rect.all(0),
        .padding = dvui.Rect.all(0),
    });
    defer holder.deinit();
    if (expanded) {
        ds.icon(@src(), ds.Source.namedIcon("chevron-down", ds.icons.chevron_down)).style(.muted).size(.sm).draw();
    } else {
        ds.icon(@src(), ds.Source.namedIcon("chevron-right", ds.icons.chevron_right)).style(.muted).size(.sm).draw();
    }
}

/// The mono tool name, asking for no more than `room` logical px (past it, it
/// ellipsizes). Returns the width it took.
fn drawName(name: []const u8, room: f32, theme: tokens.Theme) f32 {
    var label: dvui.LabelWidget = undefined;
    label.initNoFmt(@src(), name, .{}, .{
        .color_text = .{ .color = theme.text_primary },
        .font = monoFont(theme.font_size_md).withWeight(.medium),
        .gravity_y = 0.5,
        .max_size_content = .width(@max(0, room - labelInset())),
    });
    label.draw();
    const width = label.data().rect.w;
    label.deinit();
    return width;
}

/// What a label takes across besides its text (dvui's label padding, which
/// `ds.init` sets): the least it asks for, even ellipsized to nothing.
fn labelInset() f32 {
    return dvui.LabelWidget.defaults.padSize(.{}).w;
}

/// The link in the summary's place: an accent, underlined label inside a button
/// that is only a tab stop (Enter or Space opens it; the card takes the mouse,
/// see `onLink`) and draws the focus ring when the keyboard reached it. It asks
/// for no more than `room` logical px (never under `link_min_width`) and
/// ellipsizes past it. Returns true when a key opened it. Its rectangle is
/// remembered for the next frame's click.
fn drawLink(card_id: dvui.Id, text: []const u8, room: f32, theme: tokens.Theme) bool {
    var button: dvui.ButtonWidget = undefined;
    button.init(@src(), .{ .draw_focus = ds.focusVisible() }, .{
        .expand = .horizontal,
        .gravity_y = 0.5,
        .margin = dvui.Rect.all(0),
        .padding = dvui.Rect.all(0),
        .background = false,
        .corners = dvui.CornerRect.round(theme.radius_sm),
        .max_size_content = .width(@max(room, link_min_width)),
    });
    defer button.deinit();
    defer button.drawFocus();
    button.processEvents();
    dvui.dataSet(null, card_id, link_rect_key, button.data().borderRectScale().r);

    dvui.labelNoFmt(@src(), text, .{}, .{
        .color_text = .{ .color = theme.accent },
        .font = ds.font(theme.font_size_md).withUnderline(.{}),
        .expand = .horizontal,
        .gravity_y = 0.5,
    });
    return button.clicked();
}

/// The dot colour for a status (before the running pulse is applied).
pub fn statusColor(status: ToolStatus, theme: tokens.Theme) Color {
    return switch (status) {
        .running => theme.warning,
        .ok => theme.success,
        .failed => theme.destructive,
        .denied => theme.text_muted,
    };
}

/// Root card options: rounded corners and horizontal expansion. Fill and border
/// are drawn by `drawContainer` so they can follow the current frame's hover.
fn containerOpts(theme: tokens.Theme, id_extra: usize) dvui.Options {
    return .{
        .id_extra = id_extra,
        .expand = .horizontal,
        .corners = dvui.CornerRect.round(theme.radius_sm),
    };
}

/// The header row: padded, expands to the card width.
fn headerOpts(theme: tokens.Theme) dvui.Options {
    return .{
        .expand = .horizontal,
        .padding = ds.paddingXY(theme.space_sm, theme.space_xs),
    };
}

/// The expanded details block: an inset mono block on `surface_0`.
fn detailsOpts(theme: tokens.Theme) dvui.Options {
    return .{
        .expand = .horizontal,
        .background = true,
        .color_fill = .{ .color = theme.surface_0 },
        .corners = dvui.CornerRect.round(theme.radius_sm),
        .margin = ds.paddingEach(0, theme.space_sm, theme.space_sm, theme.space_sm),
        .padding = ds.padding(theme.space_sm),
    };
}

/// Fill (animated between `surface_1` and `surface_2` on hover) plus the
/// `border_subtle` outline, drawn the way dvui draws a uniform border: a stroke
/// centred half a border-width inside the rect.
fn drawContainer(data: *const dvui.WidgetData, hovered: bool, theme: tokens.Theme) void {
    if (!data.visible()) return;
    const rect_scale = data.borderRectScale();
    const scale = rect_scale.s;
    const corners = dvui.CornerRect.Physical.round(theme.radius_sm * scale);

    const fill_target = if (hovered) theme.surface_2 else theme.surface_1;
    const fill = anim.color(data.id, "fill", fill_target, .{});
    rect_scale.r.fill(corners, .{ .color = .{ .color = fill }, .fade = 1.0 });

    const thickness = theme.border_width * scale;
    rect_scale.r.insetAll(thickness * 0.5).stroke(corners, .{
        .thickness = thickness,
        .color = .{ .color = theme.border_subtle },
    });
}

/// The status dot: a small filled circle, vertically centred in the row. The
/// running dot breathes (see `pulseOpacity`).
fn drawStatusDot(row_id: dvui.Id, status: ToolStatus, theme: tokens.Theme) void {
    var color = statusColor(status, theme);
    if (status == .running) color = color.opacity(pulseOpacity(row_id));
    var dot = dvui.box(@src(), .{}, .{
        .background = true,
        .corners = dvui.CornerRect.round(1000),
        .color_fill = .{ .color = color },
        .min_size_content = dvui.Size.all(dot_diameter),
        .gravity_y = 0.5,
    });
    dot.deinit();
}

/// Slow opacity pulse for the running dot: eases between 1.0 and `pulse_floor`,
/// reversing direction each time a half-cycle settles. Built on `anim.float`, so it
/// requests frames only while a transition is in flight. Under
/// `dvui.reduce_motion` the dot holds full opacity instead (decorative motion
/// off — which also lets headless captures settle).
fn pulseOpacity(id: dvui.Id) f32 {
    if (dvui.reduce_motion) return 1.0;
    const rising = dvui.dataGetPtrDefault(null, id, "_pulse_up", bool, true);
    const target: f32 = if (rising.*) 1.0 else pulse_floor;
    const value = anim.float(id, "pulse", target, .{ .duration = pulse_half_period, .easing = motion.inOut });
    if (@abs(value - target) < 0.001) rising.* = !rising.*;
    return value;
}

/// The theme's mono font at a pixel size (the DS maps `.mono` onto its font family
/// until a mono face is embedded).
fn monoFont(size_px: u16) dvui.Font {
    return dvui.Font.theme(.mono).withSize(@floatFromInt(size_px));
}

test {
    _ = @import("tool_card_tests.zig");
}
