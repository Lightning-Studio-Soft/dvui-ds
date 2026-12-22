const std = @import("std");
const dvui = @import("dvui");
const scrim_mod = @import("scrim.zig");
const tokens = @import("../tokens.zig");

test "scrim defaults: open, frosted when it can be, no area, no scene" {
    const layer = scrim_mod.scrim(@src());
    try std.testing.expect(layer.area == null);
    try std.testing.expect(layer.backdrop == null);
    try std.testing.expect(layer.open_val);
    try std.testing.expect(!layer.is_solid);
    try std.testing.expect(layer.tag_val == null);
    try std.testing.expectEqual(dvui.CornerRect.square, layer.corners_val);
}

test "scrim setters copy-on-set" {
    const base = scrim_mod.scrim(@src());
    const styled = base
        .rect(.{ .x = 10, .y = 20, .w = 300, .h = 200 })
        .open(false)
        .solid(true)
        .tag("sheet-scrim")
        .corners(.round(8))
        .idExtra(2);
    try std.testing.expect(base.area == null);
    try std.testing.expect(base.open_val);
    try std.testing.expect(!base.is_solid);
    try std.testing.expectEqual(@as(f32, 300), styled.area.?.w);
    try std.testing.expect(!styled.open_val);
    try std.testing.expect(styled.is_solid);
    try std.testing.expectEqualStrings("sheet-scrim", styled.tag_val.?);
    try std.testing.expectEqual(@as(usize, 2), styled.id_extra);
    try std.testing.expectEqual(dvui.CornerRect.round(8), styled.corners_val);
    try std.testing.expectEqual(dvui.CornerRect.square, base.corners_val);
}

test "the solid scrim is darker than the dim over a blur, and both let the view through" {
    const theme = tokens.default_theme;
    try std.testing.expect(theme.scrim_alpha_solid > theme.scrim_alpha);
    try std.testing.expect(theme.scrim_alpha_solid < 160);
}
