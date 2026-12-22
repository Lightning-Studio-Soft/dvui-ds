/// Scrim — the layer between a sheet (or a dialog) and what it covers: what is
/// behind, frosted (blurred), under a dim tint, fading in and out with the
/// sheet.
///
/// The blur is not a capture of its own. It samples a glass scene the caller
/// already captured for its glass panels (`ds.glassScene`), so a frosted scrim
/// costs one textured quad and one fill a frame on top of that capture — and
/// while the capture is cached (a still view), nothing else. Without a capture
/// — `.solid(true)`, a scene opened without a `rect` (the "reduced
/// transparency" answer), a backend with no render targets, or the first frame
/// before the capture exists — it is the dim tint alone, a little darker.
///
/// The open and close fade is the scrim's own: call `draw()` **every frame**
/// with `.open(sheet_is_up)`, closed frames included, so it can fade out after
/// the sheet is gone and fade in from nothing the next time (it returns before
/// drawing anything once it has faded out).
///
/// It never takes the pointer: a click on the scrim reaches whatever is under
/// it, as before there was one. Dismiss-on-outside-click is the caller's call.
///
/// Usage — draw it before the sheet, inside the scene's bracket (see
/// `glass.zig`'s ⚠ about the bracket):
///   var scene = ds.glassScene(@src()).rect(viewport).witness(frame_no).begin();
///   drawPreview();
///   _ = ds.scrim(@src()).rect(free_area).scene(scene).open(sheet_open).draw();
///   if (sheet_open) {
///       var sheet = ds.glass(@src()).rect(sheet_rect).scene(scene).draw();
///       defer sheet.deinit();
///       // ... the sheet's rows ...
///   }
///   scene.end();
const std = @import("std");
const dvui = @import("dvui");
const tokens = @import("../tokens.zig");
const anim = @import("../anim/anim.zig");
const motion = @import("../motion.zig");
const glass = @import("glass.zig");

/// Start a scrim. See the file doc comment.
pub fn scrim(src: std.builtin.SourceLocation) Scrim {
    return .{ .src = src };
}

pub const Scrim = struct {
    src: std.builtin.SourceLocation,
    area: ?dvui.Rect = null,
    backdrop: ?*dvui.BlurBackdrop = null,
    open_val: bool = true,
    is_solid: bool = false,
    corners_val: dvui.CornerRect = .square,
    tag_val: ?[]const u8 = null,
    id_extra: usize = 0,

    /// The area it covers, in logical window coordinates — usually the part of
    /// the view the sheet centres on.
    pub fn rect(self: Scrim, value: dvui.Rect) Scrim {
        var copy = self;
        copy.area = value;
        return copy;
    }

    /// The glass scene whose capture it frosts with. A scene opened without a
    /// rect has no capture, and the scrim is then the solid one.
    pub fn scene(self: Scrim, value: glass.Scene) Scrim {
        var copy = self;
        copy.backdrop = value.backdrop;
        return copy;
    }

    /// Whether the sheet it is under is up. Fades toward it.
    pub fn open(self: Scrim, value: bool) Scrim {
        var copy = self;
        copy.open_val = value;
        return copy;
    }

    /// The dim tint alone, even over a capture (reduced transparency).
    pub fn solid(self: Scrim, value: bool) Scrim {
        var copy = self;
        copy.is_solid = value;
        return copy;
    }

    /// The rounding of what it covers (`previewFrame`'s `corners()`), so a view
    /// with rounded corners keeps them under a sheet. Square by default.
    pub fn corners(self: Scrim, value: dvui.CornerRect) Scrim {
        var copy = self;
        copy.corners_val = value;
        return copy;
    }

    /// A dvui tag on the scrim while it shows (its rect, for a test).
    pub fn tag(self: Scrim, name: []const u8) Scrim {
        var copy = self;
        copy.tag_val = name;
        return copy;
    }

    /// Disambiguate instances built from the same `@src()`.
    pub fn idExtra(self: Scrim, value: usize) Scrim {
        var copy = self;
        copy.id_extra = value;
        return copy;
    }

    /// Draw this frame's scrim. Answers how far open it is, 0 (gone) to 1, so
    /// a caller can fade something of its own with it.
    pub fn draw(self: Scrim) f32 {
        const theme = tokens.current;
        // Keyed by the call site, not by a widget: the phase has to live on
        // through the frames the scrim draws nothing.
        const id: dvui.Id = @fromBackingInt(@intCast(@as(usize, self.src.line) +% (@as(usize, self.src.column) *% 65599) +% self.id_extra +% 0x5c71));
        const phase = anim.float(id, "phase", if (self.open_val) 1.0 else 0.0, .{ .duration = motion.normal, .easing = motion.out });
        const area = self.area orelse return 0;
        if (area.w <= 0 or area.h <= 0) return 0;
        // ⚠ Drawn while open even at phase 0 — the frame the sheet opens on.
        // A floating layer stays where it first joined dvui's stack, so one
        // that joined a frame AFTER the sheet would sit on top of it.
        if (!self.open_val and phase < 0.01) return 0;

        // A floating layer of its own, so it is over the view and the panels
        // already up, and under the sheet drawn after it. Never the pointer's.
        var layer = dvui.widgetAlloc(dvui.FloatingWidget);
        // dvui's own name ("Floating"), as every glass panel has, so a tool
        // that reads the widget tree by name sees the floating layer it is.
        layer.init(self.src, .{ .mouse_events = false }, .{ .rect = area, .id_extra = self.id_extra });
        defer layer.deinit();

        const covered = dvui.windowRectScale().rectToPhysical(area);
        const previous_clip = dvui.clipGet();
        dvui.clipSet(covered);
        defer dvui.clipSet(previous_clip);

        const rounded = self.corners_val.scale(dvui.windowNaturalScale(), dvui.CornerRect.Physical);
        // A soft edge only where there is an arc to soften: a straight one is on
        // a whole pixel, and the clip above ends it there.
        const fade: f32 = if (std.meta.eql(self.corners_val, .square)) 0 else 1;
        const frosted = paintFrost(self.backdrop, self.is_solid, covered, self.corners_val, fade, phase);
        const alpha: f32 = @floatFromInt(if (frosted) theme.scrim_alpha else theme.scrim_alpha_solid);
        covered.fill(rounded, .{ .color = .{ .color = theme.scrim_color.opacity(alpha / 255.0 * phase) }, .fade = fade });
        if (self.tag_val) |name| dvui.tag(name, .{ .id = layer.data().id, .rect = covered, .visible = true });
        return phase;
    }
};

/// The captured view, blurred, over `covered` at `phase` opacity — the blur
/// fades in with the scrim. Answers false when there is nothing to frost with.
fn paintFrost(backdrop: ?*dvui.BlurBackdrop, solid: bool, covered: dvui.Rect.Physical, corners: dvui.CornerRect, fade: f32, phase: f32) bool {
    if (solid) return false;
    const capture = backdrop orelse return false;
    const texture = capture.small orelse return false;
    // Only where the capture is: outside it the texture has nothing to say,
    // and stretching its edge texels over the rest reads as a smear.
    const frosted = covered.intersect(capture.rect);
    if (frosted.empty()) return false;
    dvui.renderTexture(texture, .{ .r = frosted, .s = dvui.windowNaturalScale() }, .{
        .uv_rect = capture.rect,
        .colormod = dvui.Color.white.opacity(phase),
        .corners = corners,
        .fade = fade,
    }) catch return false;
    return true;
}

test {
    _ = @import("scrim_tests.zig");
}
