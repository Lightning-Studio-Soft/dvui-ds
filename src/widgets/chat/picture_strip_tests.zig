/// Tests for the picture strip's builder and its sizes as numbers. The strip
/// laid out for real is in `test/viewers_tests.zig`.
const std = @import("std");
const widget = @import("picture_strip.zig");
const Source = @import("../../source.zig");

const rgba = [_]u8{ 0, 0, 0, 255 };

test "pictureStrip: setters copy instead of mutating" {
    const pictures = [_]widget.Picture{.{ .image = Source.pixels(&rgba, 1, 1) }};
    const base = widget.pictureStrip(@src(), &pictures);
    const narrow = base.room(200).idExtra(3);
    try std.testing.expectEqual(@as(f32, 420), base.room_width);
    try std.testing.expectEqual(@as(usize, 0), base.id_extra);
    try std.testing.expectEqual(@as(f32, 200), narrow.room_width);
    try std.testing.expectEqual(@as(usize, 3), narrow.id_extra);
}

test "tileHeight: two or more pictures of a screen's shape fit across every room, and a wider one holds more" {
    const gap: f32 = 8;
    var room: f32 = 220;
    var most: f32 = 0;
    while (room < 1400) : (room += 7) {
        const height = widget.tileHeight(room, gap);
        const across = @floor((room + gap) / (height * 16 / 9 + gap) + 0.001);
        try std.testing.expect(across >= 2);
        try std.testing.expect(across >= most);
        most = @max(most, @min(across, 4));
        try std.testing.expect(height >= 56 and height <= 148);
    }
}

test "tileWidth: a picture keeps its shape, a small one is not blown up, a panorama stays inside the room" {
    // 16:9, larger than the tile: the tile's own height decides.
    try std.testing.expectApproxEqAbs(@as(f32, 98 * 16.0 / 9.0 + 2), widget.tileWidth(.{ .w = 1280, .h = 720 }, 100, 560, 1), 0.01);
    // A small sprite: its natural size, in the narrowest tile.
    try std.testing.expectEqual(@as(f32, 64), widget.tileWidth(.{ .w = 32, .h = 32 }, 100, 560, 1));
    // A tall one is no narrower than its caption needs.
    try std.testing.expectEqual(@as(f32, 64), widget.tileWidth(.{ .w = 300, .h = 1200 }, 100, 560, 1));
    // A panorama.
    try std.testing.expectEqual(@as(f32, 300), widget.tileWidth(.{ .w = 4000, .h = 400 }, 100, 300, 1));
}
