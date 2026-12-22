/// PictureStrip — several pictures side by side: tiles of one height, in rows
/// that wrap to the room there is. Returns the picture clicked (or opened with
/// Enter or Space), for the caller to show enlarged. CONTRACT:
///   - Every tile is `tileHeight(room)` tall whatever the picture's shape, so a
///     row is level; a picture keeps its aspect ratio and is never shown above
///     its natural size (`ds.imageNaturalSize`): a small or a narrow one sits in
///     the middle of its tile. The height depends on the room alone, never on
///     how many pictures there are: a strip that gains one only ever grows.
///   - Rows are filled from the left, at least two pictures of a screen's shape
///     across, more where there is room.
///   - Under each tile its caption, one line, no wider than the tile: the start
///     of a longer one and "…", and the whole of it (`Picture.hint`) in the
///     tooltip. A strip with no caption at all keeps no line for them.
///   - Every tile is a tab stop with the focus ring; hover lifts its border.
///
/// Usage:
///   if (ds.chat.pictureStrip(@src(), pictures).room(width).idExtra(index).draw()) |picked| open(picked);
///   const height = ds.chat.pictureStrip(@src(), pictures).room(width).height();
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("../../ds.zig");
const tokens = @import("../../tokens.zig");
const anim = @import("../../anim/anim.zig");

/// Natural size assumed when a raster source cannot report one (corrupt bytes).
const fallback_size: dvui.Size = .{ .w = 160, .h = 90 };

/// The narrowest a tile of a screen's shape gets before a row holds one less,
/// and the most such tiles a row is sized for, logical px.
const least_tile_width: f32 = 168;
const most_across: f32 = 4;
/// A tile is never lower or taller than this, nor narrower.
const least_height: f32 = 56;
const most_height: f32 = 148;
const least_width: f32 = 64;

/// One picture of a strip.
pub const Picture = struct {
    image: ds.Source,
    /// The few words under it.
    caption: []const u8 = "",
    /// The whole of what it is (a file's path), in the tooltip; "" for none.
    hint: []const u8 = "",
    /// How opaque it is drawn (a picture that just arrived fades in).
    alpha: f32 = 1,
};

pub fn pictureStrip(src: std.builtin.SourceLocation, pictures: []const Picture) PictureStrip {
    return .{ .src = src, .pictures = pictures };
}

/// How tall every tile is in a strip `room` logical px wide: a screen's shape
/// (16:9), as many across as fit at `least_tile_width`, two at least.
pub fn tileHeight(room: f32, gap: f32) f32 {
    const across = std.math.clamp(@floor((room + gap) / (least_tile_width + gap)), 2, most_across);
    const width = (room - gap * (across - 1)) / across;
    return std.math.clamp(width * 9 / 16, least_height, most_height);
}

/// How wide the tile of a picture of `natural` size is, in tiles `height` tall
/// in a strip `room` wide, its border (`edge` a side) included.
pub fn tileWidth(natural: dvui.Size, height: f32, room: f32, edge: f32) f32 {
    const shown = shownSize(natural, height, room, edge);
    return @min(@max(shown.w + edge * 2, least_width), @max(room, 0));
}

/// The picture inside its tile: all of it, never above its natural size.
fn shownSize(natural: dvui.Size, height: f32, room: f32, edge: f32) dvui.Size {
    return ds.imageFitInside(natural, .{ .w = @max(1, room - edge * 2), .h = @max(1, height - edge * 2) });
}

pub const PictureStrip = struct {
    src: std.builtin.SourceLocation,
    pictures: []const Picture,
    room_width: f32 = 420,
    id_extra: usize = 0,

    /// The width the rows wrap to, logical pixels (default 420).
    pub fn room(self: PictureStrip, val: f32) PictureStrip {
        var copy = self;
        copy.room_width = val;
        return copy;
    }

    /// Disambiguate identity when used in a loop / list.
    pub fn idExtra(self: PictureStrip, val: usize) PictureStrip {
        var copy = self;
        copy.id_extra = val;
        return copy;
    }

    /// The sizes every tile of this strip is laid out with, on whole pixels.
    const Metrics = struct {
        room: f32,
        gap: f32,
        /// A tile without its caption, and the caption's line under it.
        tile: f32,
        caption: f32,
        edge: f32,
    };

    fn metrics(self: PictureStrip) Metrics {
        const theme = tokens.current;
        const gap = ds.snapPx(theme.space_sm, ds.pixelScale());
        const captioned = for (self.pictures) |picture| {
            if (picture.caption.len > 0) break true;
        } else false;
        const inside = floorPx(@max(self.room_width, 0));
        return .{
            .room = inside,
            .gap = gap,
            .tile = floorPx(tileHeight(inside, gap)),
            .caption = if (captioned) ceilPx(ds.font(theme.font_size_sm).textHeight() + theme.space_2xs * 2) else 0,
            .edge = ds.border(theme.border_width).x,
        };
    }

    fn widthOf(self: PictureStrip, index: usize, sizes: Metrics) f32 {
        const picture = self.pictures[index];
        const wide = switch (picture.image.kind) {
            .image => |image| tileWidth(ds.imageNaturalSize(image) catch fallback_size, sizes.tile, sizes.room, sizes.edge),
            .tvg, .named_icon => @min(sizes.tile, sizes.room),
        };
        return @min(ceilPx(wide), sizes.room);
    }

    /// The first picture of the row after the one `first` starts.
    fn rowEnd(self: PictureStrip, first: usize, sizes: Metrics) usize {
        var used = self.widthOf(first, sizes);
        var index = first + 1;
        while (index < self.pictures.len) : (index += 1) {
            used += sizes.gap + self.widthOf(index, sizes);
            if (used > sizes.room + 0.01) break;
        }
        return index;
    }

    /// How many rows the pictures make in this room.
    pub fn rows(self: PictureStrip) usize {
        const sizes = self.metrics();
        var count: usize = 0;
        var first: usize = 0;
        while (first < self.pictures.len) : (count += 1) first = self.rowEnd(first, sizes);
        return count;
    }

    /// How tall the strip is in this room, logical px: what `draw` lays out,
    /// known before it is drawn.
    pub fn height(self: PictureStrip) f32 {
        const sizes = self.metrics();
        const count: f32 = @floatFromInt(self.rows());
        return @max(0, count * (sizes.tile + sizes.caption + sizes.gap) - sizes.gap);
    }

    /// Draw the widget. The picture clicked this frame, by its place in the list.
    pub fn draw(self: PictureStrip) ?usize {
        const sizes = self.metrics();
        var picked: ?usize = null;
        // Every tile lies in the strip itself, at its own place: a strip that
        // wraps elsewhere (a pane dragged) moves its tiles and makes none anew.
        var strip = dvui.box(self.src, .{ .dir = .vertical }, .{
            .id_extra = self.id_extra,
            .min_size_content = .{ .w = self.widest(sizes), .h = self.height() },
        });
        defer strip.deinit();
        var place: dvui.Point = .{};
        var first: usize = 0;
        while (first < self.pictures.len) {
            const end = self.rowEnd(first, sizes);
            place.x = 0;
            for (first..end) |index| {
                if (self.drawTile(index, place, sizes)) picked = index;
                place.x += self.widthOf(index, sizes) + sizes.gap;
            }
            place.y += sizes.tile + sizes.caption + sizes.gap;
            first = end;
        }
        return picked;
    }

    /// The width of the widest row.
    fn widest(self: PictureStrip, sizes: Metrics) f32 {
        var most: f32 = 0;
        var first: usize = 0;
        while (first < self.pictures.len) {
            const end = self.rowEnd(first, sizes);
            var used: f32 = -sizes.gap;
            for (first..end) |index| used += self.widthOf(index, sizes) + sizes.gap;
            most = @max(most, used);
            first = end;
        }
        return most;
    }

    fn drawTile(self: PictureStrip, index: usize, place: dvui.Point, sizes: Metrics) bool {
        const theme = tokens.current;
        const picture = self.pictures[index];
        const width = self.widthOf(index, sizes);
        const alpha_before: ?f32 = if (picture.alpha < 1) dvui.alpha(std.math.clamp(picture.alpha, 0, 1)) else null;
        defer if (alpha_before) |alpha| dvui.alphaSet(alpha);

        var button: dvui.ButtonWidget = undefined;
        button.init(@src(), .{ .draw_focus = ds.focusVisible() }, .{
            .id_extra = index,
            .name = "picture tile",
            .rect = .{ .x = place.x, .y = place.y, .w = width, .h = sizes.tile + sizes.caption },
            .margin = dvui.Rect.all(0),
            .padding = dvui.Rect.all(0),
            .background = false,
            .corners = dvui.CornerRect.round(theme.radius_md),
        });
        defer button.deinit();
        defer button.drawFocus();
        button.processEvents();
        const lifted = button.hovered() or (ds.focusVisible() and button.focused());
        const border_color = anim.color(button.data().id, "bd", if (lifted) theme.border_strong else theme.border_subtle, .{});

        var cell = dvui.box(@src(), .{ .dir = .vertical }, .{ .expand = .both });
        defer cell.deinit();
        {
            var frame = dvui.box(@src(), .{}, .{
                .min_size_content = .{ .w = width - sizes.edge * 2, .h = sizes.tile - sizes.edge * 2 },
                .max_size_content = .{ .w = width - sizes.edge * 2, .h = sizes.tile - sizes.edge * 2 },
                .background = true,
                .color_fill = .{ .color = theme.surface_2 },
                .border = ds.border(theme.border_width),
                .color_border = .{ .color = border_color },
                .corners = dvui.CornerRect.round(theme.radius_md),
            });
            defer frame.deinit();
            switch (picture.image.kind) {
                .image => |image| {
                    const natural = ds.imageNaturalSize(image) catch fallback_size;
                    _ = dvui.image(@src(), .{ .source = image, .shrink = .ratio }, .{
                        .name = "image",
                        .min_size_content = shownSize(natural, sizes.tile, width, sizes.edge),
                        .gravity_x = 0.5,
                        .gravity_y = 0.5,
                        .corners = dvui.CornerRect.round(@max(0, theme.radius_md - sizes.edge)),
                    });
                },
                .tvg, .named_icon => {
                    var holder = dvui.box(@src(), .{}, .{ .gravity_x = 0.5, .gravity_y = 0.5 });
                    defer holder.deinit();
                    ds.icon(@src(), picture.image).size(.lg).style(.secondary).draw();
                },
            }
        }
        if (sizes.caption > 0) {
            // One line, however long: the tooltip has the whole of it.
            dvui.labelNoFmt(@src(), picture.caption, .{ .ellipsize = true }, .{
                .color_text = .{ .color = theme.text_muted },
                .font = ds.font(theme.font_size_sm),
                .padding = ds.paddingXY(0, theme.space_2xs),
                .margin = dvui.Rect.all(0),
                .max_size_content = .{ .w = width, .h = sizes.caption },
            });
        }
        if (picture.hint.len > 0) {
            ds.tooltip(@src(), button.data().borderRectScale().r).text(picture.hint).draw();
        }
        return button.clicked();
    }
};

fn floorPx(value: f32) f32 {
    const scale = ds.pixelScale();
    return if (scale > 0) @floor(value * scale + 0.01) / scale else value;
}

fn ceilPx(value: f32) f32 {
    const scale = ds.pixelScale();
    return if (scale > 0) @ceil(value * scale - 0.01) / scale else value;
}

test {
    _ = @import("picture_strip_tests.zig");
}
