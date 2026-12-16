/// Draw something that is coming or going (`anim.presence`): faded by its
/// phase, risen into place by `motion.rise`, and **inert while it goes**.
///
/// Inert means a panel on its way out never takes input that was meant for
/// what is under it: a glass panel or popover drawn inside the scope makes a
/// subwindow that the mouse passes through (dvui's `mouse_events = false`) and
/// hands the keyboard back if it had it, and every event this frame is hidden
/// from the draw (marked handled, then put back as it was for whatever draws
/// next). A click on the page behind a closing sheet lands on the frame it
/// happens.
///
/// Usage:
///   if (ds.anim.presence(id, "sheet", open, .{ .duration = ds.motion.normal })) |p| {
///       var scope = ds.appear(p);
///       defer scope.end();
///       drawSheet(scope.lift(rect));
///   }
const std = @import("std");
const dvui = @import("dvui");
const motion = @import("../motion.zig");
const Presence = @import("presence.zig").Presence;

/// How deep the draw is inside inert scopes; >0 means "make nothing that takes
/// input". A process global like `tokens.current`, set and put back per scope.
var inert_depth: u32 = 0;

/// True inside a scope whose panel is going away: a floating panel made now
/// must let the mouse through and must not keep the keyboard.
pub fn inert() bool {
    return inert_depth > 0;
}

/// The open scope. `end()` it after the draw.
pub const Appear = struct {
    previous_alpha: f32,
    phase: f32,
    leaving: bool,
    /// Indexes of the events this scope marked handled (they were not).
    hidden: []u16 = &.{},

    /// `rect` moved down by what is left of the rise, snapped to whole
    /// physical pixels so a moving panel's edges stay sharp.
    pub fn lift(self: Appear, rect: dvui.Rect) dvui.Rect {
        var moved = rect;
        moved.y += offset(self.phase);
        return moved;
    }

    /// The rise still to go at this phase, in logical px, on whole physical pixels.
    pub fn offset(phase: f32) f32 {
        const scale = dvui.windowNaturalScale();
        const logical = motion.rise * (1 - std.math.clamp(phase, 0, 1));
        if (scale <= 0) return logical;
        return @round(logical * scale) / scale;
    }

    pub fn end(self: Appear) void {
        dvui.alphaSet(self.previous_alpha);
        if (!self.leaving) return;
        inert_depth -= 1;
        const events = dvui.events();
        for (self.hidden) |index| {
            if (index < events.len) events[index].handled = false;
        }
    }
};

/// Open a scope for a thing at `p`. See the file comment.
pub fn appear(p: Presence) Appear {
    var scope: Appear = .{
        .previous_alpha = dvui.alpha(p.phase),
        .phase = p.phase,
        .leaving = p.leaving(),
    };
    if (!scope.leaving) return scope;
    inert_depth += 1;
    const events = dvui.events();
    var count: usize = 0;
    for (events) |event| {
        if (!event.handled) count += 1;
    }
    if (count == 0) return scope;
    const hidden = dvui.currentWindow().arena().alloc(u16, count) catch return scope;
    var at: usize = 0;
    for (events, 0..) |*event, index| {
        if (event.handled or index > std.math.maxInt(u16)) continue;
        event.handled = true;
        hidden[at] = @intCast(index);
        at += 1;
    }
    scope.hidden = hidden[0..at];
    return scope;
}

/// A floating panel being made inside an inert scope: if it held the keyboard,
/// give it back to the subwindow it was opened from, so a key pressed while it
/// fades out reaches the page.
pub fn releaseFocus(panel_id: dvui.Id, parent_subwindow: dvui.Id) void {
    if (!inert()) return;
    if (dvui.focusedSubwindowId() == panel_id) dvui.focusSubwindow(parent_subwindow, null);
}
