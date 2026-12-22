const std = @import("std");
const dvui = @import("dvui");
const ds = @import("dvui_ds");

const Picker = ds.chat.AgentPicker;

const providers = [_]Picker.Provider{
    .{ .name = "Claude Code", .icon = ds.Source.namedIcon("sparkles", ds.icons.sparkles) },
    .{ .name = "Codex CLI", .icon = ds.Source.namedIcon("terminal", ds.icons.terminal) },
    .{ .name = "Gemini CLI", .icon = ds.Source.namedIcon("bot", ds.icons.bot), .installed = false },
};
var models = [_]Picker.Model{
    .{ .label = "gpt-5.5", .detail = "Frontier model for complex coding work", .checked = true },
    .{ .label = "gpt-5.5-mini", .detail = "Faster and cheaper for everyday edits" },
    .{ .label = "gpt-5.5-codex", .detail = "Tuned for long agentic runs in a repository" },
    .{ .label = "o4-mini", .detail = "Small reasoning model" },
    .{ .label = "gpt-4.1", .detail = "Older, very wide context", .hidden = true },
    .{ .label = "codex-mini-latest", .hidden = true },
};
var efforts = [_]Picker.Effort{
    .{ .label = "Minimal" }, .{ .label = "Low" }, .{ .label = "Medium", .checked = true }, .{ .label = "High" }, .{ .label = "Extra high" },
};
var modes = [_]Picker.Mode{ .{ .label = "Ask first", .checked = true }, .{ .label = "Skip prompts", .danger = true } };

var open = false;
var selected_provider: usize = 1;
var search: [64]u8 = @splat(0);
var show_more = false;
var plan_first = false;

fn check(comptime T: type, list: []T, index: usize) void {
    for (list, 0..) |*item, position| item.checked = position == index;
}

pub fn draw() void {
    const theme = ds.tokens.current;
    ds.label(@src(), "Agent picker").style(.title).draw();
    ds.gap(@src(), theme.space_xs);
    ds.label(@src(), "The composer's model menu, on ds.popover: providers in the rail, the models with a search, reasoning effort and the permission modes. Up, Down and Enter pick; Esc closes; typing searches.").style(.muted).draw();
    ds.gap(@src(), theme.space_md);

    var holder = dvui.box(@src(), .{}, .{ .margin = dvui.Rect.all(0), .padding = dvui.Rect.all(0) });
    const anchor: dvui.Rect.Natural = .cast(dvui.windowRectScale().rectFromPhysical(holder.data().rectScale().r));
    if (ds.button(@src(), "gpt-5.5 · medium").variant(.ghost).size(.sm).icon("chevron-down", ds.icons.chevron_down).textColor(theme.text_muted).draw()) open = !open;
    holder.deinit();
    if (!open) return;

    const action = ds.chat.agentPicker(@src())
        .anchor(anchor)
        .providers(&providers, selected_provider)
        .title(providers[selected_provider].name)
        .subtitle("0.160.0 · bundled list")
        .notice("Models come from the list bundled with this version. A change applies from the next turn.")
        .search(&search)
        .models(&models, &show_more)
        .efforts(&efforts, "gpt-5.5")
        .modes(&modes, "Edits stay in this project")
        .alert(if (modes[1].checked) "Every permission prompt is skipped: commands and edits run without asking. Ask first turns it off." else "")
        .option(.{ .label = "Plan first", .detail = "Nothing changes until you approve the agent's plan", .on = plan_first })
        .draw();
    switch (action) {
        .none => {},
        .close => open = false,
        .provider => |index| selected_provider = index,
        .model => |index| {
            check(Picker.Model, &models, index);
            open = false;
        },
        .effort => |index| check(Picker.Effort, &efforts, index),
        .mode => |index| check(Picker.Mode, &modes, index),
        .option => plan_first = !plan_first,
    }
}
