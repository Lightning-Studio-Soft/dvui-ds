const std = @import("std");
const dvui = @import("dvui");
const ds = @import("dvui_ds");

var open = false;
var open_low = false;

/// A trigger button that opens a popover under itself, and closes it again on
/// a second click, a click outside or Esc.
fn trigger(src: std.builtin.SourceLocation, caption: []const u8, flag: *bool) void {
    var holder = dvui.box(src, .{}, .{ .margin = dvui.Rect.all(0), .padding = dvui.Rect.all(0) });
    const anchor: dvui.Rect.Natural = .cast(dvui.windowRectScale().rectFromPhysical(holder.data().rectScale().r));
    if (ds.button(@src(), caption).variant(.outlined).size(.sm).icon("chevron-down", ds.icons.chevron_down).draw()) flag.* = !flag.*;
    holder.deinit();
    if (!flag.*) return;

    var pop = ds.popover(src).anchor(anchor).width(260).maxHeight(320).open();
    defer pop.deinit();
    ds.label(@src(), "Popover").style(.secondary).font(.heading).draw();
    ds.label(@src(), "A floating card hung from its anchor, over everything else. Click outside it or press Esc to close.").style(.muted).draw();
    ds.gap(@src(), ds.tokens.current.space_sm);
    if (ds.button(@src(), "Done").variant(.filled).size(.sm).draw()) flag.* = false;
    if (pop.dismissed()) flag.* = false;
}

pub fn draw() void {
    const theme = ds.tokens.current;
    ds.label(@src(), "Popover").style(.title).draw();
    ds.gap(@src(), theme.space_xs);
    ds.label(@src(), "Hangs below its anchor, left edges together, kept inside the window; opens above when there is no room below.").style(.muted).draw();
    ds.gap(@src(), theme.space_md);
    trigger(@src(), "Open a popover", &open);
    ds.gap(@src(), theme.space_md);
    trigger(@src(), "Another one", &open_low);
}
