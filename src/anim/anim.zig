/// dvui-ds — Animation utilities.
///
/// Provides simple, reusable animated value helpers built on dvui's
/// animation system. Any widget can smoothly transition colors or floats
/// without managing state manually.
///
/// Usage:
///   const fill = anim.color(widget_id, "fill", target_color, .{});
///   const opacity = anim.float(widget_id, "opacity", 1.0, .{});
pub const color = @import("color.zig").color;
pub const float = @import("float.zig").float;
pub const utils = @import("utils.zig");
pub const TransitionOptions = @import("options.zig").TransitionOptions;

/// A thing that comes and goes, eased in and out (`presence.zig`).
pub const presence = @import("presence.zig").presence;
pub const Presence = @import("presence.zig").Presence;
/// Draw a coming-or-going thing: faded, risen, inert on its way out (`appear.zig`).
pub const appear = @import("appear.zig").appear;
pub const Appear = @import("appear.zig").Appear;
pub const inert = @import("appear.zig").inert;

/// Material 3 state-layer overlay (hover/focus/press), animated.
pub const stateLayer = @import("state_layer.zig").overlay;
pub const InteractionState = @import("state_layer.zig").InteractionState;

test {
    _ = @import("anim_tests.zig");
    _ = @import("state_layer_tests.zig");
}
