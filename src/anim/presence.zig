/// Animated presence — a thing that comes and goes (a sheet, a menu, a toast)
/// eased in and out instead of appearing or vanishing on one frame.
///
/// Call every frame with the same `id` + `key` and whether the thing is wanted.
/// It answers null when there is nothing to draw (never shown, or gone and the
/// way out finished), else the phase to draw it at: 0 is gone, 1 is fully in.
/// Keep drawing while it answers non-null, also after `shown` went false — that
/// is the way out. While going out the thing must not take input
/// (`ds.appear` makes a draw inert).
///
/// - **First state first:** a thing shown for the first time starts at 0 on that
///   frame, so the frame it is asked for already draws it (faint), and input
///   never waits for an animation.
/// - **Interruptible:** asked back while on its way out (or out while on its
///   way in), it turns around from where it is, and takes only the part of the
///   duration the remaining distance needs.
/// - **Reduced motion** (`motion.reduced`): 1 on the first frame it is shown,
///   null on the first frame it is not.
/// - **Costs nothing when still:** it asks for frames (`dvui.refresh`) only while
///   moving; a thing never shown keeps no state at all.
///
/// Example:
///   if (ds.anim.presence(id, "sheet", self.open, .{ .duration = ds.motion.normal })) |p| {
///       var scope = ds.appear(p);
///       defer scope.end();
///       drawSheet();
///   }
const std = @import("std");
const dvui = @import("dvui");
const motion = @import("../motion.zig");
const TransitionOptions = @import("options.zig").TransitionOptions;

/// Where a coming-or-going thing is this frame.
pub const Presence = struct {
    /// 0 gone … 1 fully in, eased.
    phase: f32,
    /// What the caller asked for this frame: false is the way out.
    shown: bool,

    /// On its way out: draw it, but give it no input.
    pub fn leaving(self: Presence) bool {
        return !self.shown;
    }

    /// At rest, fully in: no animation running.
    pub fn settled(self: Presence) bool {
        return self.shown and self.phase >= 1;
    }
};

const State = struct {
    /// Phase the running animation started from.
    from: f32 = 0,
    /// Phase it is heading to: 0 or 1.
    target: f32 = 0,
};

/// See the file comment. `opts.duration` is the time a whole way in or out
/// takes; a partial one (a reversal) takes its share of it.
pub fn presence(id: dvui.Id, key: []const u8, shown: bool, opts: TransitionOptions) ?Presence {
    const state_key = id.update(key).update("_ps");
    const anim_key = id.update(key).update("_pa");
    const target: f32 = if (shown) 1 else 0;

    if (motion.reduced()) {
        if (!shown) return null;
        dvui.dataSet(null, state_key, "_p", State{ .from = 1, .target = 1 });
        return .{ .phase = 1, .shown = true };
    }

    // Nothing kept for a thing never shown (or long gone): dvui forgets data
    // not touched in a frame, so a closed thing costs one hash lookup.
    var state = dvui.dataGet(null, state_key, "_p", State) orelse blk: {
        if (!shown) return null;
        break :blk State{ .from = 0, .target = 0 };
    };

    if (state.target != target) {
        const now = current(state, anim_key);
        state.from = now;
        state.target = target;
        const distance = @abs(target - now);
        const whole: f32 = @floatFromInt(opts.duration);
        const duration: i32 = @max(1, @as(i32, @intFromFloat(whole * distance)));
        dvui.animation(anim_key, "_p", .{
            .easing = opts.easing,
            .start_val = 0,
            .end_val = 1,
            .end_time = duration,
        });
    }

    const phase = current(state, anim_key);
    const moving = dvui.animationGet(anim_key, "_p") != null;
    if (!shown and !moving) return null;
    if (!shown and phase <= 0) return null;
    if (moving) dvui.refresh(null, @src(), id);
    dvui.dataSet(null, state_key, "_p", state);
    return .{ .phase = std.math.clamp(phase, 0, 1), .shown = shown };
}

fn current(state: State, anim_key: dvui.Id) f32 {
    if (dvui.animationGet(anim_key, "_p")) |running| {
        return std.math.lerp(state.from, state.target, running.value());
    }
    return state.target;
}
