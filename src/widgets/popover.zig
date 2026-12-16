/// Popover — a floating card anchored under a rect and drawn over everything,
/// for a menu that is more than a list (a picker with a search field, columns,
/// a footer).
///
///   - Placed below the anchor with its left edge on the anchor's, one
///     `space_2xs` under it; kept inside the window with a `space_sm` margin;
///     flipped above the anchor when there is no room below; with room on
///     neither side, put on the roomier one and cut to fit (`popoverRect`).
///   - As tall as its content (measured the frame before), never taller than
///     `maxHeight`. Content taller than that is cut at the card's edge: put a
///     long list in a `ds.scrollArea`.
///   - Card: `surface_2`, a `border_subtle` hairline, `radius_lg` corners, the
///     dialog step of the elevation scale. Every edge lands on a whole physical
///     pixel.
///   - It takes the keyboard on the frame it opens and whenever it is clicked
///     (a dvui floating widget does not on its own), so a field inside it can be
///     typed in and Esc reaches it.
///   - `dismissed()` is true the frame a click lands outside the card and off
///     the anchor, or Esc is pressed while it is open. The caller owns the open
///     flag; a click on the anchor is the anchor's own (it usually toggles).
///
/// Usage:
///   if (picker_open) {
///       var pop = ds.popover(@src()).anchor(pill_rect).width(320).maxHeight(400).tag("model-menu").open();
///       defer pop.deinit();
///       ds.label(@src(), "Models").style(.muted).draw();
///       if (pop.dismissed()) picker_open = false;
///   }
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("../ds.zig");
const tokens = @import("../tokens.zig");
const motion = @import("../motion.zig");
const presence = @import("../anim/presence.zig").presence;
const appear = @import("../anim/appear.zig");

/// Start a popover. `@src()` is its identity; draw it only while it is open.
///
///   var pop = ds.popover(@src()).anchor(rect).open();
///   defer pop.deinit();
pub fn popover(src: std.builtin.SourceLocation) Popover {
    return .{ .src = src, .padding_val = tokens.current.space_sm };
}

pub const Popover = struct {
    src: std.builtin.SourceLocation,
    anchor_rect: dvui.Rect.Natural = .{},
    width_val: f32 = 320,
    max_height_val: f32 = 480,
    padding_val: f32,
    tag_val: ?[]const u8 = null,
    id_extra: usize = 0,

    /// The rect the card hangs from, in window logical coordinates — a
    /// widget's physical rect through
    /// `dvui.windowRectScale().rectFromPhysical(rect)`, or
    /// `ds.chat.ComposerResult.model_anchor`.
    ///
    ///   ds.popover(@src()).anchor(result.model_anchor.?)
    pub fn anchor(self: Popover, rect: dvui.Rect.Natural) Popover {
        var copy = self;
        copy.anchor_rect = rect;
        return copy;
    }

    /// The card's width, logical px (border included; default 320).
    ///
    ///   ds.popover(@src()).anchor(rect).width(520)
    pub fn width(self: Popover, logical: f32) Popover {
        var copy = self;
        copy.width_val = logical;
        return copy;
    }

    /// The tallest the card may be, logical px (default 480). Below it the
    /// card is as tall as its content.
    ///
    ///   ds.popover(@src()).anchor(rect).maxHeight(360)
    pub fn maxHeight(self: Popover, logical: f32) Popover {
        var copy = self;
        copy.max_height_val = logical;
        return copy;
    }

    /// The inset between the card's edge and its content, border included
    /// (default `space_sm`; 0 for content that paints to the edge).
    ///
    ///   ds.popover(@src()).anchor(rect).padding(0)
    pub fn padding(self: Popover, logical: f32) Popover {
        var copy = self;
        copy.padding_val = logical;
        return copy;
    }

    /// Name the card for tests and UI automation (`dvui.tagGet`).
    ///
    ///   ds.popover(@src()).anchor(rect).tag("agent-picker")
    pub fn tag(self: Popover, name: []const u8) Popover {
        var copy = self;
        copy.tag_val = name;
        return copy;
    }

    /// Disambiguate instances built from the same `@src()`.
    ///
    ///   ds.popover(@src()).anchor(rects[index]).idExtra(index)
    pub fn idExtra(self: Popover, val: usize) Popover {
        var copy = self;
        copy.id_extra = val;
        return copy;
    }

    /// Open the card for this frame. Draw its content, then `deinit()` the
    /// handle.
    pub fn open(self: Popover) Handle {
        const natural_scale = dvui.windowNaturalScale();
        // Logical px of the caller → the window's natural px (they differ
        // under an enclosing `dvui.ScaleWidget`).
        const content_scale = ds.pixelScale() / natural_scale;
        const id = dvui.parentGet().extendId(self.src, self.id_extra);

        const first_frame = dvui.firstFrame(id);
        const measured: f32 = if (dvui.minSizeGet(id)) |size| size.h else blk: {
            // No height until it has been laid out once; the next frame has it.
            dvui.refresh(null, @src(), id);
            break :blk 0;
        };
        const size: dvui.Size = .{
            .w = self.width_val * content_scale,
            .h = @min(measured, self.max_height_val * content_scale),
        };
        // **It eases in** (`motion.fast`): a fade, and a short glide away from
        // its anchor. Interactive from its first frame: the card is where it
        // lands within half the rise, and a click goes to what it is drawn over.
        const final = popoverRect(self.anchor_rect, size, dvui.windowRect());
        const phase = if (presence(id, "appear", true, .{ .duration = motion.fast })) |p| p.phase else 1;
        var moving = final;
        const travel = appear.Appear.offset(phase) / 2;
        moving.y += if (final.y < self.anchor_rect.y) travel else -travel;
        const placed = snapRect(moving, natural_scale);
        const previous_alpha = dvui.alpha(phase);

        const floating = dvui.widgetAlloc(dvui.FloatingWidget);
        floating.init(self.src, .{ .mouse_events = !appear.inert() }, cardOpts(natural_scale, content_scale, self.padding_val).override(.{
            .rect = .cast(placed),
            .id_extra = self.id_extra,
            .tag = self.tag_val,
        }));

        const card = floating.data().borderRectScale().r;
        const anchor_physical = dvui.windowRectScale().rectToPhysical(.cast(self.anchor_rect));
        if (first_frame and !appear.inert()) dvui.focusSubwindow(floating.data().id, null);
        appear.releaseFocus(floating.data().id, floating.prev_windowInfo.id);
        var dismissed_now = false;
        for (dvui.events()) |*event| {
            switch (event.evt) {
                .mouse => |mouse| {
                    const inside = card.contains(mouse.p);
                    if (mouse.action == .press and mouse.button.pointer() and !inside and !anchor_physical.contains(mouse.p)) {
                        dismissed_now = true;
                    }
                    // Take the keyboard when clicked, and let the click go on
                    // to whatever inside was clicked.
                    if (mouse.action == .focus and inside) dvui.focusSubwindow(floating.data().id, event.num);
                },
                .key => |key| {
                    if (key.code == .escape and key.action == .down and !event.handled) {
                        event.handle(@src(), floating.data());
                        dismissed_now = true;
                    }
                },
                else => {},
            }
        }

        // The card's content stops at the card: a body taller than
        // `maxHeight` is cut there instead of painting past its edge.
        const previous_clip = dvui.clip(floating.data().contentRectScale().r);
        const body = dvui.box(@src(), .{ .dir = .vertical }, .{
            .expand = .both,
            .margin = dvui.Rect.all(0),
            .padding = dvui.Rect.all(0),
        });
        return .{ .floating = floating, .body = body, .previous_clip = previous_clip, .previous_alpha = previous_alpha, .is_dismissed = dismissed_now };
    }
};

/// An open popover. Draw its content, then `deinit()` it.
pub const Handle = struct {
    floating: *dvui.FloatingWidget,
    body: *dvui.BoxWidget,
    previous_clip: dvui.Rect.Physical,
    /// The opacity before the card faded itself in; put back by `deinit`.
    previous_alpha: f32 = 1,
    is_dismissed: bool,

    /// True the frame a click landed outside the card and off its anchor, or
    /// Esc was pressed while it was open. The caller closes it.
    pub fn dismissed(self: *const Handle) bool {
        return self.is_dismissed;
    }

    /// The card's widget data: its rect and its id (a key for state kept
    /// with the popover, `dvui.dataGet(null, pop.data().id, …)`).
    pub fn data(self: *const Handle) *dvui.WidgetData {
        return self.floating.data();
    }

    /// Close this frame's card.
    pub fn deinit(self: *Handle) void {
        self.body.deinit();
        dvui.clipSet(self.previous_clip);
        self.floating.deinit();
        dvui.alphaSet(self.previous_alpha);
    }
};

/// Where a card of `size` goes for `anchor` inside `window`, all in window
/// logical coordinates: below the anchor and `space_2xs` from it, its left
/// edge on the anchor's, inside a `space_sm` margin; above when it does not fit
/// below; with room on neither side, on the roomier side and cut to that room.
///
///   const rect = ds.popoverRect(anchor, .{ .w = 320, .h = 240 }, dvui.windowRect());
pub fn popoverRect(anchor: dvui.Rect.Natural, size: dvui.Size, window: dvui.Rect.Natural) dvui.Rect.Natural {
    const theme = tokens.current;
    const gap = theme.space_2xs;
    const margin = theme.space_sm;
    const left_limit = window.x + margin;
    const right_limit = @max(left_limit, window.x + window.w - margin);
    const top_limit = window.y + margin;
    const bottom_limit = @max(top_limit, window.y + window.h - margin);

    const card_width = @min(size.w, right_limit - left_limit);
    const left = std.math.clamp(anchor.x, left_limit, right_limit - card_width);

    const below_top = anchor.y + anchor.h + gap;
    const room_below = @max(0, bottom_limit - below_top);
    const above_bottom = anchor.y - gap;
    const room_above = @max(0, above_bottom - top_limit);

    if (size.h <= room_below) return .{ .x = left, .y = below_top, .w = card_width, .h = size.h };
    if (size.h <= room_above) return .{ .x = left, .y = above_bottom - size.h, .w = card_width, .h = size.h };
    if (room_below >= room_above) return .{ .x = left, .y = below_top, .w = card_width, .h = room_below };
    return .{ .x = left, .y = top_limit, .w = card_width, .h = room_above };
}

/// `rect` with each of its four edges moved to the nearest whole physical
/// pixel at `scale` (physical px per natural px). A floating card is placed by
/// its own code, so dvui's layout rounding never reaches it.
pub fn snapRect(rect: dvui.Rect.Natural, scale: f32) dvui.Rect.Natural {
    const left = ds.snapPx(rect.x, scale);
    const top = ds.snapPx(rect.y, scale);
    const right = ds.snapPx(rect.x + rect.w, scale);
    const bottom = ds.snapPx(rect.y + rect.h, scale);
    return .{ .x = left, .y = top, .w = @max(0, right - left), .h = @max(0, bottom - top) };
}

/// The card's paint and inset. The card is laid out in the window's natural
/// px, so its lengths are the theme's logical ones times `content_scale`,
/// snapped at `natural_scale`; `inset` is border plus padding.
pub fn cardOpts(natural_scale: f32, content_scale: f32, inset: f32) dvui.Options {
    const theme = tokens.current;
    const edge = ds.borderPx(theme.border_width * content_scale, natural_scale);
    const pad = @max(0, ds.snapPx(inset * content_scale, natural_scale) - edge);
    const radius = dvui.CornerRect.round(theme.radius_lg * content_scale);
    return .{
        .background = true,
        .color_fill = .{ .color = theme.surface_2 },
        .color_border = .{ .color = theme.border_subtle },
        .border = dvui.Rect.all(edge),
        .padding = dvui.Rect.all(pad),
        .corners = radius,
        .box_shadow = .{
            .color = theme.shadow_color,
            .corners = radius,
            .offset = .{ .x = 0, .y = theme.elevation_3_offset * content_scale },
            .fade = theme.elevation_3_fade * content_scale,
            .alpha = theme.shadow_alpha,
        },
    };
}
