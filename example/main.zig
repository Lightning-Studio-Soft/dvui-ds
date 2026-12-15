/// dvui-ds Storybook — visual component showcase.
///
/// Demonstrates all ds widgets with the default dark theme.
/// Run with: cd vendor/dvui-ds && zig build example
const std = @import("std");
const ds = @import("dvui_ds");
const pages = @import("pages/pages.zig");
const title_bar = @import("title_bar.zig");

/// Custom log handler with timestamps.
pub const std_options: std.Options = .{
    .log_level = .info,
    .logFn = ds.log.timestamped,
};

pub fn main() !void {
    ds.log.init();
    applyStartPage();
    try ds.runner.run(.{
        .title = "dvui-ds Storybook",
        .width = 900,
        .height = 600,
    }, &storybookFrame);
}

const Page = enum {
    colors,
    typography,
    spacing,
    icons,
    buttons,
    icon_button,
    input,
    textarea,
    labels,
    panel,
    menu_bar,
    toolbar,
    card,
    checkbox,
    radio,
    toggle,
    slider,
    tabs,
    dropdown,
    modal,
    badge,
    tooltip,
    popover,
    glass,
    window_frame,
    preview_frame,
    chip,
    pill,
    editor_chrome,
    chat,
    chat_cards,
    composer,
    agent_picker,
};

var router = ds.Router(Page).init(.buttons);

/// Open the storybook straight onto one page: `DVUI_DS_PAGE=glass zig build example`.
///
/// A screenshot script cannot click a sidebar, and every visual check of a page
/// that needs a real GPU — the blur ones especially — is a screenshot script.
fn applyStartPage() void {
    var buffer: [64]u8 = undefined;
    const environ: std.process.Environ = .{ .block = .global };
    const wanted = environ.getAlloc(std.heap.page_allocator, "DVUI_DS_PAGE") catch return;
    defer std.heap.page_allocator.free(wanted);
    if (wanted.len == 0 or wanted.len >= buffer.len) return;
    const lowered = std.ascii.lowerString(buffer[0..wanted.len], wanted);
    const info = @typeInfo(Page).@"enum";
    inline for (info.field_names, info.field_values) |name, value| {
        if (std.mem.eql(u8, name, lowered)) {
            router.active = @fromBackingInt(@intCast(value));
            return;
        }
    }
    std.log.warn("DVUI_DS_PAGE={s} is not a page", .{wanted});
}

fn storybookFrame() bool {
    // The window is borderless, so the storybook draws its own title bar — and
    // in doing so is the worked example of `ds.windowChrome`.
    var shell = ds.column(@src()).expand(.both).draw();
    defer shell.deinit();
    const keep_running = title_bar.draw("dvui-ds Storybook");

    // Main layout: sidebar + content
    var main_box = ds.row(@src()).expand(.both).draw();
    defer main_box.deinit();

    // ─── Sidebar ─────────────────────────────────────────────────────────────
    {
        var sb = router.sidebar(@src());
        defer sb.deinit();

        // Branding
        ds.label(@src(), "dvui-ds").style(.title).paddingRect(ds.paddingXY(ds.tokens.current.space_sm, 0)).draw();
        ds.label(@src(), "DESIGN SYSTEM").style(.weak).paddingRect(ds.paddingEach(ds.tokens.current.space_3xs, ds.tokens.current.space_sm, 0, ds.tokens.current.space_sm)).draw();

        router.gap(@src(), ds.tokens.current.space_2xl);

        router.section(@src(), "FOUNDATIONS");
        router.link(@src(), .colors, "Colors");
        router.link(@src(), .typography, "Typography");
        router.link(@src(), .spacing, "Spacing");
        router.link(@src(), .icons, "Icons");

        router.gap(@src(), ds.tokens.current.space_lg);

        router.section(@src(), "CORE COMPONENTS");
        router.link(@src(), .buttons, "Button");
        router.link(@src(), .icon_button, "Icon Button");
        router.link(@src(), .input, "Text Input");
        router.link(@src(), .textarea, "Text Area");
        router.link(@src(), .labels, "Label");
        router.link(@src(), .panel, "Panel");
        router.link(@src(), .menu_bar, "Menu Bar");
        router.link(@src(), .toolbar, "Toolbar");

        router.gap(@src(), ds.tokens.current.space_lg);

        router.section(@src(), "MATERIAL");
        router.link(@src(), .card, "Card");
        router.link(@src(), .checkbox, "Checkbox");
        router.link(@src(), .radio, "Radio");
        router.link(@src(), .toggle, "Switch");
        router.link(@src(), .slider, "Slider");
        router.link(@src(), .tabs, "Tabs");
        router.link(@src(), .dropdown, "Dropdown");
        router.link(@src(), .modal, "Modal");
        router.link(@src(), .badge, "Badge");
        router.link(@src(), .tooltip, "Tooltip");
        router.link(@src(), .popover, "Popover");

        router.gap(@src(), ds.tokens.current.space_lg);

        router.section(@src(), "CHROME");
        router.link(@src(), .glass, "Glass");
        router.link(@src(), .window_frame, "Window Frame");
        router.link(@src(), .preview_frame, "Preview Frame");
        router.link(@src(), .chip, "Chip");
        router.link(@src(), .pill, "Pill");
        router.link(@src(), .editor_chrome, "Editor Chrome");

        router.gap(@src(), ds.tokens.current.space_lg);

        router.section(@src(), "CHAT");
        router.link(@src(), .chat, "Messages");
        router.link(@src(), .chat_cards, "Cards");
        router.link(@src(), .composer, "Composer");
        router.link(@src(), .agent_picker, "Agent Picker");
    }

    // ─── Content Area ────────────────────────────────────────────────────────
    {
        var content = ds.column(@src()).padding(ds.tokens.current.space_lg).expand(.both).draw();
        defer content.deinit();

        switch (router.active) {
            .colors => pages.colors.draw(),
            .typography => pages.typography.draw(),
            .spacing => pages.spacing.draw(),
            .icons => pages.icons.draw(),
            .buttons => pages.buttons.draw(),
            .icon_button => pages.icon_button.draw(),
            .input => pages.input.draw(),
            .textarea => pages.textarea.draw(),
            .labels => pages.labels.draw(),
            .panel => pages.panel.draw(),
            .menu_bar => pages.menu_bar.draw(),
            .toolbar => pages.toolbar.draw(),
            .card => pages.card.draw(),
            .checkbox => pages.checkbox.draw(),
            .radio => pages.radio.draw(),
            .toggle => pages.switch_page.draw(),
            .slider => pages.slider.draw(),
            .tabs => pages.tabs.draw(),
            .dropdown => pages.dropdown.draw(),
            .modal => pages.modal.draw(),
            .badge => pages.badge.draw(),
            .tooltip => pages.tooltip.draw(),
            .popover => pages.popover.draw(),
            .glass => pages.glass.draw(),
            .window_frame => pages.window_frame.draw(),
            .preview_frame => pages.preview_frame.draw(),
            .chip => pages.chip.draw(),
            .pill => pages.pill.draw(),
            .editor_chrome => pages.editor_chrome.draw(),
            .chat => pages.chat.draw(),
            .chat_cards => pages.chat_cards.draw(),
            .composer => pages.composer.draw(),
            .agent_picker => pages.agent_picker.draw(),
        }
    }

    return keep_running;
}
