/// The chat composer at the bottom of the chat pane: a calm card with the entry
/// on top and one row of controls under it.
///
///   - Entry: a multi-line entry over the caller's `buffer`, the card's whole
///     width, growing from one to eight rows with its content and scrolling past
///     that. The buffer is never resized. Its first line is one
///     `chrome_control_height`, the same as the row under it.
///   - Enter submits when the buffer holds more than whitespace; Shift+Enter
///     inserts a newline; Esc reports `interrupted` while `busy`. Keys are read
///     while the entry has focus.
///   - Control row: attach (a ghost paperclip icon button, tooltip "Attach
///     files") on the left, then an optional toggle chip (`.toggle(label, on)`:
///     ghost while off, the tonal accent while on, reporting `toggle_clicked`);
///     then, on the right, an optional dim model pill (the
///     `.modelLabel` text and a chevron, reporting `model_clicked` and its rect
///     as `model_anchor`) and ONE round send button: a circle in the solid
///     accent with an up arrow, dimmed and inert while the buffer is blank,
///     which while `busy` is the round stop button (a square). Its tooltip is the
///     key hint (`hint_text`); there is no hint row under the card.
///   - Card: `surface_2` fill, `border_subtle` border that turns accent while the
///     entry has focus, `radius_lg` corners. Border plus padding is one
///     `space_sm` on every side and the entry and the row are `space_2xs`
///     apart, so a single-line composer is `2·chrome_control_height + space_2xs
///     + 2·space_sm` — 76 logical px, whole physical pixels at 1.0, 1.75 and
///     2.0. See `composerMetrics`.
///
/// Usage:
///   const result = ds.chat.composer(@src(), &buffer).busy(agent_running).draw();
///   if (result.submitted) send(std.mem.sliceTo(&buffer, 0));
///   if (result.interrupted) stop();
///   const picked = ds.chat.composer(@src(), &buffer)
///       .placeholder("Ask anything… (@ files, / commands)")
///       .modelLabel("Opus 4.1")
///       .toggle("Plan first", plan_first)
///       .tag("chat.composer").attachTag("chat.attach").sendTag("chat.send").modelTag("chat.model")
///       .draw();
///   if (picked.model_clicked) picker_open = !picker_open;
///   if (picked.toggle_clicked) plan_first = !plan_first;
///   if (picked.model_anchor) |anchor| picker_anchor = anchor;
const std = @import("std");
const dvui = @import("dvui");
const ds = @import("../../ds.zig");
const tokens = @import("../../tokens.zig");
const anim = @import("../../anim/anim.zig");
const pixels = @import("../../helpers/pixels.zig");

/// What the composer reported this frame.
pub const ComposerResult = struct {
    /// Enter was pressed with a non-empty buffer (or send clicked). The caller
    /// reads the buffer, sends it, and clears it.
    submitted: bool = false,
    /// Esc was pressed or stop clicked while `busy`.
    interrupted: bool = false,
    /// The attach (paperclip) button was clicked.
    attach_clicked: bool = false,
    /// The model pill was clicked (drawn only with `.modelLabel`).
    model_clicked: bool = false,
    /// The toggle chip was clicked (drawn only with `.toggle`).
    toggle_clicked: bool = false,
    /// Where the model pill is this frame, in window logical coordinates: the
    /// anchor a picker opens from (`ds.popover(…).anchor`,
    /// `ds.chat.agentPicker`). Null without `.modelLabel`.
    model_anchor: ?dvui.Rect.Natural = null,
};

/// Build a composer over `buffer` (zero-terminated text, edited in place).
///
///   _ = ds.chat.composer(@src(), &buffer).placeholder("Describe the change…").draw();
pub fn composer(src: std.builtin.SourceLocation, buffer: []u8) Composer {
    return .{ .src = src, .buffer = buffer };
}

pub const Composer = struct {
    src: std.builtin.SourceLocation,
    buffer: []u8,
    placeholder_text: []const u8 = "Ask anything…",
    is_busy: bool = false,
    model_label: ?[]const u8 = null,
    model_icon: ?ds.Source = null,
    model_danger: bool = false,
    model_tooltip: []const u8 = "",
    tag_val: ?[]const u8 = null,
    attach_tag: ?[]const u8 = null,
    send_tag: ?[]const u8 = null,
    model_tag: ?[]const u8 = null,
    toggle_label: ?[]const u8 = null,
    toggle_on: bool = false,
    toggle_tag: ?[]const u8 = null,
    id_extra: usize = 0,

    /// Placeholder shown when the buffer is empty.
    ///
    ///   ds.chat.composer(@src(), &buffer).placeholder("Ask anything… (@ files, / commands)")
    pub fn placeholder(self: Composer, val: []const u8) Composer {
        var copy = self;
        copy.placeholder_text = val;
        return copy;
    }

    /// Agent is running: the send button is the stop button; Esc interrupts.
    ///
    ///   ds.chat.composer(@src(), &buffer).busy(agent_running)
    pub fn busy(self: Composer, val: bool) Composer {
        var copy = self;
        copy.is_busy = val;
        return copy;
    }

    /// Show the dim model pill left of send, with this text and a chevron.
    /// Clicking it reports `model_clicked`; it is not drawn unless set.
    ///
    ///   ds.chat.composer(@src(), &buffer).modelLabel("Opus 4.1")
    pub fn modelLabel(self: Composer, text: []const u8) Composer {
        var copy = self;
        copy.model_label = text;
        return copy;
    }

    /// A glyph before the pill's text, for a state the words alone would hide
    /// (a shield crossed out while nothing asks first).
    ///
    ///   ds.chat.composer(@src(), &buffer).modelLabel("Opus 5").modelIcon(.namedIcon("shield-off", ds.icons.shield_off))
    pub fn modelIcon(self: Composer, source: ?ds.Source) Composer {
        var copy = self;
        copy.model_icon = source;
        return copy;
    }

    /// Paint the pill in the danger tint, at rest as under the pointer: what
    /// it opens holds something the person should not forget is on. Never by
    /// colour alone: give it a `modelIcon` and a `modelTooltip` too.
    ///
    ///   ds.chat.composer(@src(), &buffer).modelLabel("Opus 5").modelDanger(skips_prompts)
    pub fn modelDanger(self: Composer, on: bool) Composer {
        var copy = self;
        copy.model_danger = on;
        return copy;
    }

    /// What the pill says on hover; lines may be split with `\n`.
    ///
    ///   ds.chat.composer(@src(), &buffer).modelLabel("Opus 5").modelTooltip("Agent, model and permissions")
    pub fn modelTooltip(self: Composer, text: []const u8) Composer {
        var copy = self;
        copy.model_tooltip = text;
        return copy;
    }

    /// Name the composer's *text entry* for tests and UI automation
    /// (`dvui.tagGet`). The entry rather than the frame, because the entry is
    /// the thing a driver clicks to focus and the thing a test measures.
    ///
    ///   ds.chat.composer(@src(), &buffer).tag("chat.composer")
    pub fn tag(self: Composer, name: []const u8) Composer {
        var copy = self;
        copy.tag_val = name;
        return copy;
    }

    /// Name the attach button, so a test can click it by tag.
    ///
    ///   ds.chat.composer(@src(), &buffer).attachTag("chat.attach")
    pub fn attachTag(self: Composer, name: []const u8) Composer {
        var copy = self;
        copy.attach_tag = name;
        return copy;
    }

    /// Name the round send button (the stop button while busy).
    ///
    ///   ds.chat.composer(@src(), &buffer).sendTag("chat.send")
    pub fn sendTag(self: Composer, name: []const u8) Composer {
        var copy = self;
        copy.send_tag = name;
        return copy;
    }

    /// Name the model pill (drawn only with `.modelLabel`).
    ///
    ///   ds.chat.composer(@src(), &buffer).modelLabel("Opus 4.1").modelTag("chat.model")
    pub fn modelTag(self: Composer, name: []const u8) Composer {
        var copy = self;
        copy.model_tag = name;
        return copy;
    }

    /// Show a small toggle chip right after attach, with this label: a ghost
    /// button while off, the tonal accent while on. Clicking it reports
    /// `toggle_clicked`; the caller owns `on` and flips it. Not drawn unless set.
    ///
    ///   ds.chat.composer(@src(), &buffer).toggle("Plan first", plan_first)
    pub fn toggle(self: Composer, label: []const u8, on: bool) Composer {
        var copy = self;
        copy.toggle_label = label;
        copy.toggle_on = on;
        return copy;
    }

    /// Name the toggle chip (drawn only with `.toggle`).
    ///
    ///   ds.chat.composer(@src(), &buffer).toggle("Plan first", on).toggleTag("chat.plan")
    pub fn toggleTag(self: Composer, name: []const u8) Composer {
        var copy = self;
        copy.toggle_tag = name;
        return copy;
    }

    /// Disambiguate identity when used in a loop / list.
    ///
    ///   ds.chat.composer(@src(), &buffers[index]).idExtra(index)
    pub fn idExtra(self: Composer, val: usize) Composer {
        var copy = self;
        copy.id_extra = val;
        return copy;
    }

    /// Draw the widget and report what happened this frame.
    pub fn draw(self: Composer) ComposerResult {
        const theme = tokens.current;
        const metrics = composerMetrics(ds.pixelScale());
        var result: ComposerResult = .{};

        // Focus is read from the previous frame (the border is painted before the
        // entry exists), keyed like the other DS inputs.
        const focus_key = self.identity();
        const was_focused = dvui.dataGetPtrDefault(null, focus_key, "_ds_focused", bool, false);

        var outer = dvui.box(self.src, .{ .dir = .vertical }, .{
            .id_extra = self.id_extra,
            .expand = .horizontal,
            .margin = dvui.Rect.all(0),
            .padding = dvui.Rect.all(0),
        });
        defer outer.deinit();

        var frame = dvui.box(@src(), .{ .dir = .vertical, .gap = metrics.row_gap }, frameOpts(was_focused.*));
        defer frame.deinit();

        const entry = self.drawEntry();
        was_focused.* = entry.focused;
        if (entry.enter_pressed and !isBlank(entry.text)) result.submitted = true;
        if (entry.escape_pressed) result.interrupted = true;

        var row = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_2xs }, .{
            .expand = .horizontal,
            .margin = dvui.Rect.all(0),
            .padding = dvui.Rect.all(0),
        });
        defer row.deinit();

        {
            // A box around the button holds its rect for the tooltip; an icon
            // button hands no widget back.
            var holder = dvui.box(@src(), .{}, holderOpts());
            defer holder.deinit();
            var attach = ds.iconButton(@src(), "paperclip", ds.icons.paperclip).variant(.ghost).size(.sm);
            if (self.attach_tag) |name| attach = attach.tag(name);
            result.attach_clicked = attach.draw();
            ds.tooltip(@src(), holder.data().rectScale().r).text(attach_tooltip).draw();
        }

        var toggle_width: f32 = 0;
        if (self.toggle_label) |text| {
            const chip_font = ds.fontBold(theme.font_size_sm);
            toggle_width = chip_font.textSize(text).w + 2 * theme.space_md + theme.space_2xs;
            const colors = toggleColors(self.toggle_on);
            var chip = ds.button(@src(), text)
                .variant(.ghost)
                .size(.sm)
                .textColor(colors.text)
                .fillColor(colors.fill)
                .fillHover(colors.fill_hover)
                .fillPress(colors.fill_press);
            if (self.toggle_tag) |name| chip = chip.tag(name);
            result.toggle_clicked = chip.draw();
        }

        _ = dvui.spacer(@src(), .{ .expand = .horizontal });

        if (self.model_label) |text| {
            // The pill gives way, never the buttons beside it: a box wider
            // than its parent loses its LAST child, and that is send.
            const taken = 2 * theme.chrome_control_height + 3 * theme.space_2xs;
            const room = row.data().contentRect().w - taken - toggle_width;
            var holder = dvui.box(@src(), .{}, holderOpts());
            defer holder.deinit();
            result.model_clicked = self.drawPill(text, room);
            const rect = holder.data().rectScale().r;
            result.model_anchor = .cast(dvui.windowRectScale().rectFromPhysical(rect));
            if (self.model_tooltip.len > 0) ds.tooltip(@src(), rect).text(self.model_tooltip).draw();
        }

        if (self.is_busy) {
            if (drawRound(.stop, true, self.send_tag)) result.interrupted = true;
        } else {
            if (drawRound(.send, !isBlank(entry.text), self.send_tag)) result.submitted = true;
        }
        return result;
    }

    /// The model pill: an optional glyph, the text (cut with "…" past `room`),
    /// and a chevron. One control tall, like the buttons beside it.
    fn drawPill(self: Composer, text: []const u8, room: f32) bool {
        const theme = tokens.current;
        const scale = ds.pixelScale();
        const colors = pillColors(self.model_danger);
        const side = ds.snapPx(theme.space_sm, scale);
        const glyph = theme.icon_sm;
        const font = ds.fontBold(theme.font_size_sm);
        const height = ds.snapPx(theme.chrome_control_height, scale);

        var button: dvui.ButtonWidget = undefined;
        button.init(@src(), .{ .draw_focus = ds.focusVisible() }, .{
            .tag = self.model_tag,
            .corners = dvui.CornerRect.round(theme.radius_sm),
            .margin = dvui.Rect.all(0),
            .border = dvui.Rect.all(0),
            .padding = ds.paddingXY(side, 0),
            .min_size_content = .{ .h = height },
            .max_size_content = .height(height),
            .color_fill = .{ .color = colors.fill },
            .color_fill_hover = .{ .color = colors.fill_hover },
            .color_fill_press = .{ .color = colors.fill_press },
        });
        defer button.deinit();
        defer button.drawFocus();
        button.processEvents();
        const target = if (dvui.captured(button.data().id)) colors.fill_press else if (button.hover) colors.fill_hover else colors.fill;
        const fill = anim.color(button.data().id, "fill", target, .{});
        button.data().borderAndBackground(.{ .fill_color = .{ .color = fill } });

        var line = dvui.box(@src(), .{ .dir = .horizontal, .gap = theme.space_2xs }, holderOpts().override(.{ .gravity_y = 0.5 }));
        defer line.deinit();
        var glyphs: f32 = 1;
        if (self.model_icon) |source| if (source.resolveToTvg()) |resolved| {
            pillGlyph(@src(), resolved, colors.text, glyph);
            glyphs = 2;
        };
        const label_room = @max(0, room - 2 * side - glyphs * (glyph + theme.space_2xs));
        dvui.labelNoFmt(@src(), text, .{ .ellipsize = true }, .{
            .font = font,
            .color_text = .{ .color = colors.text },
            .margin = dvui.Rect.all(0),
            .padding = dvui.Rect.all(0),
            .gravity_y = 0.5,
            .max_size_content = .width(label_room),
        });
        if (ds.Source.namedIcon("chevron-down", ds.icons.chevron_down).resolveToTvg()) |resolved| pillGlyph(@src(), resolved, colors.text, glyph);
        return button.clicked();
    }

    const EntryState = struct {
        text: []const u8,
        focused: bool,
        enter_pressed: bool,
        escape_pressed: bool,
    };

    /// The multi-line entry. Enter/Esc are intercepted before the entry sees them
    /// so a plain Enter never inserts a newline; everything else is forwarded.
    fn drawEntry(self: Composer) EntryState {
        const theme = tokens.current;
        const font = composerFont();
        const metrics = composerMetrics(ds.pixelScale());

        var wrap = dvui.box(@src(), .{ .dir = .vertical }, wrapOpts(font.sizeM(natural_width_m, 1).w));
        defer wrap.deinit();

        var entry: dvui.TextEntryWidget = undefined;
        entry.init(@src(), .{
            .text = .{ .buffer = self.buffer },
            .placeholder = self.placeholder_text,
            .placeholder_color = theme.text_ghost,
            .multiline = true,
            .break_lines = true,
            .scroll_horizontal = false,
            .focus_border = false,
        }, entryOpts(font, metrics).override(.{ .tag = self.tag_val }));

        var enter_pressed = false;
        var escape_pressed = false;
        for (dvui.events()) |*event| {
            if (!entry.matchEvent(event)) continue;
            if (event.evt == .key) {
                const key = event.evt.key;
                if (key.action == .down or key.action == .repeat) {
                    switch (keyIntent(key.code, key.mod, self.is_busy)) {
                        .submit => {
                            event.handle(@src(), entry.data());
                            if (key.action == .down) enter_pressed = true;
                            continue;
                        },
                        .interrupt => {
                            event.handle(@src(), entry.data());
                            if (key.action == .down) escape_pressed = true;
                            continue;
                        },
                        .newline, .none => {},
                    }
                }
            }
            entry.processEvent(event);
        }
        entry.draw();

        const focused = if (dvui.focusedWidgetId()) |focused_id| entry.data().id == focused_id else false;
        const text = entry.getText();
        entry.deinit();
        return .{ .text = text, .focused = focused, .enter_pressed = enter_pressed, .escape_pressed = escape_pressed };
    }

    /// Stable per-instance key for cross-frame state (focus).
    ///
    /// Extended from the *parent* as well as the caller's `@src()`, the way dvui
    /// derives every other widget id. Hashing the source line and column alone
    /// looks stable and is not: two composers drawn from one helper function
    /// share a source location, so they shared a focus flag — click the last one
    /// and the first one lit up. `idExtra` was the only way out, and needing it
    /// for correctness rather than for a loop is a trap.
    fn identity(self: Composer) dvui.Id {
        return dvui.parentGet().extendId(self.src, self.id_extra);
    }
};

/// Which face the round button wears.
const RoundKind = enum { send, stop };

/// The round send (or stop) button: a circle one control tall, its glyph
/// centred on whole physical pixels. Disabled, it keeps its place and its
/// tooltip but takes no clicks and shows no hover.
fn drawRound(kind: RoundKind, enabled: bool, tag_name: ?[]const u8) bool {
    const round = sendMetrics(ds.pixelScale());
    const colors = sendColors(enabled);

    var button: dvui.ButtonWidget = undefined;
    button.init(@src(), .{ .draw_focus = ds.focusVisible() }, .{
        // A different id for each face, so the stop button does not inherit the
        // send button's animated fill (or its hover) on the frame it appears.
        .id_extra = @backingInt(kind),
        .tag = tag_name,
        .corners = dvui.CornerRect.round(round.outer / 2),
        .margin = dvui.Rect.all(0),
        .padding = dvui.Rect.all(round.inset),
        .min_size_content = .{ .w = round.content, .h = round.content },
        .max_size_content = .{ .w = round.content, .h = round.content },
        .color_fill = .{ .color = colors.fill },
        .color_fill_hover = .{ .color = colors.fill_hover },
        .color_fill_press = .{ .color = colors.fill_press },
    });
    defer button.deinit();
    defer button.drawFocus();
    if (enabled) button.processEvents();

    const target = if (!enabled)
        colors.fill
    else if (dvui.captured(button.data().id))
        colors.fill_press
    else if (button.hover)
        colors.fill_hover
    else
        colors.fill;
    const fill = anim.color(button.data().id, "fill", target, .{});
    button.data().borderAndBackground(.{ .fill_color = .{ .color = fill } });

    const glyph_source = switch (kind) {
        .send => ds.Source.namedIcon("arrow-up", ds.icons.arrow_up),
        .stop => ds.Source.namedIcon("square", ds.icons.square),
    };
    if (glyph_source.resolveToTvg()) |resolved| {
        dvui.icon(@src(), resolved.name, resolved.bytes, .{
            .fill_color = .{ .color = colors.glyph },
            .stroke_color = .{ .color = colors.glyph },
        }, .{
            .gravity_x = 0.5,
            .gravity_y = 0.5,
            .min_size_content = .{ .w = round.content, .h = round.content },
        });
    }

    ds.tooltip(@src(), button.data().rectScale().r).text(if (kind == .stop) stop_hint else hint_text).draw();
    return enabled and button.clicked();
}

/// The round send button's geometry: a circle `chrome_control_height` across,
/// its glyph `icon_button_ratio` of that, inset and glyph on whole physical
/// pixels (`pixels.squareMetrics`).
pub fn sendMetrics(scale: f32) ds.Square {
    const theme = tokens.current;
    return pixels.squareMetrics(theme.chrome_control_height, theme.chrome_control_height * theme.icon_button_ratio, scale);
}

/// The four colours the round button is painted with.
pub const SendColors = struct { fill: dvui.Color, fill_hover: dvui.Color, fill_press: dvui.Color, glyph: dvui.Color };

/// Solid accent with dark ink (as `button(.filled)`) when it can be pressed;
/// the filled variant's disabled pair, with no hover, when the buffer is blank.
pub fn sendColors(enabled: bool) SendColors {
    const theme = tokens.current;
    if (!enabled) {
        const off = ds.buttonDisabledColors(.filled);
        return .{ .fill = off.fill, .fill_hover = off.fill, .fill_press = off.fill, .glyph = off.label };
    }
    return .{
        .fill = theme.accent,
        .fill_hover = theme.accentHover(),
        .fill_press = theme.accentPressed(),
        .glyph = theme.surface_0,
    };
}

/// The toggle chip's paint: the ghost button's while off (no fill, muted
/// text, the ghost hover wash), the tonal accent while on.
pub const ToggleColors = struct { fill: dvui.Color, fill_hover: dvui.Color, fill_press: dvui.Color, text: dvui.Color };

/// The toggle chip's colours for `on`.
pub fn toggleColors(on: bool) ToggleColors {
    const theme = tokens.current;
    if (on) return .{
        .fill = theme.accentSoft(),
        .fill_hover = theme.accentSoftHover(),
        .fill_press = theme.accentSoftHover(),
        .text = theme.accentOnSoft(),
    };
    return .{
        .fill = .transparent,
        .fill_hover = ds.alpha(.white, theme.opacity_ghost_hover),
        .fill_press = ds.alpha(.white, theme.opacity_ghost_press),
        .text = theme.text_muted,
    };
}

/// The model pill's paint: a ghost control's while all is as usual, the
/// danger tint, at rest too, for `.modelDanger`.
pub fn pillColors(danger: bool) ToggleColors {
    const theme = tokens.current;
    if (danger) return .{
        .fill = theme.dangerSoft(),
        .fill_hover = theme.dangerSoftHover(),
        .fill_press = theme.dangerSoftHover(),
        .text = theme.onDangerSoft(),
    };
    return .{
        .fill = .transparent,
        .fill_hover = ds.alpha(.white, theme.opacity_ghost_hover),
        .fill_press = ds.alpha(.white, theme.opacity_ghost_press),
        .text = theme.text_secondary,
    };
}

fn pillGlyph(src: std.builtin.SourceLocation, resolved: anytype, color: dvui.Color, size: f32) void {
    dvui.icon(src, resolved.name, resolved.bytes, .{
        .fill_color = .{ .color = color },
        .stroke_color = .{ .color = color },
    }, .{
        .gravity_y = 0.5,
        .margin = dvui.Rect.all(0),
        .padding = dvui.Rect.all(0),
        .min_size_content = .{ .w = size, .h = size },
    });
}

/// A bare box around one control, no inset of its own, so its rect is the
/// control's.
fn holderOpts() dvui.Options {
    return .{ .margin = dvui.Rect.all(0), .padding = dvui.Rect.all(0), .background = false };
}

/// What a key press means to the composer.
pub const KeyIntent = enum { none, submit, newline, interrupt };

/// Enter submits, Shift+Enter is a newline, Esc interrupts only while busy.
pub fn keyIntent(code: dvui.enums.Key, mod: dvui.enums.Mod, is_busy: bool) KeyIntent {
    return switch (code) {
        .enter, .kp_enter => if (mod.shift()) .newline else .submit,
        .escape => if (is_busy) .interrupt else .none,
        else => .none,
    };
}

/// True when the text holds nothing but whitespace (a blank message is never sent).
pub fn isBlank(text: []const u8) bool {
    return std.mem.trim(u8, std.mem.sliceTo(text, 0), " \t\r\n").len == 0;
}

/// Row bounds of the auto-growing entry.
pub const min_rows: f32 = 1;
pub const max_rows: f32 = 8;
/// Natural entry width in "M"s, matching the DS text inputs; `expand` fills wider rows.
const natural_width_m: f32 = 14;
/// The keys, as the send button's tooltip says them.
pub const hint_text = "Enter to send · Shift+Enter for a new line";
/// The same button while the agent works.
pub const stop_hint = "Stop the agent (Esc) · Enter still sends what you type";
/// The attach button's tooltip.
pub const attach_tooltip = "Attach files";

/// Everything the composer's height is made of, in logical px, each already
/// rounded to a whole number of physical pixels at `scale`.
///
/// It is a function rather than a pile of constants because the answer depends
/// on the display: `(control - line) / 2` is 3.75 logical px, which is 6.5625
/// physical at 175 % — and an entry padded by a half pixel is an entry whose
/// text sits half a pixel off centre and whose box is half a pixel off the grid.
pub const Metrics = struct {
    /// Every control in the row is this tall, and so is the entry's first line.
    control_height: f32,
    /// The frame's padding inside its border.
    frame_padding: f32,
    /// The frame's border.
    border: f32,
    /// Padding above and below the entry's text, centring one line in
    /// `control_height`.
    entry_padding_y: f32,
    /// The entry's content height for one row — what each further line adds.
    entry_row: f32,
    /// Between the entry and the control row under it.
    row_gap: f32,
    /// A composer holding one line, outer height.
    single_line_height: f32,
};

/// The font the entry and its placeholder are set in: the same one
/// `ds.chat.message` and `ds.chat.markdown` set body text in, because the
/// composer is where that body text is written.
pub fn composerFont() dvui.Font {
    return ds.font(tokens.current.font_size_md);
}

/// The composer's geometry at `scale` (see `Metrics`).
///
///   const height = ds.chat.composerMetrics(ds.pixelScale()).single_line_height; // 76
pub fn composerMetrics(scale: f32) Metrics {
    const theme = tokens.current;
    const control = ds.snapPx(theme.chrome_control_height, scale);
    const border = ds.borderPx(theme.border_width, scale);
    // `space_sm` is the *outer* inset — border plus padding — so the frame comes
    // out at the same height however thick the border is at this scale.
    const inset = ds.snapPx(theme.space_sm, scale);
    const padding = @max(0, inset - border);
    const gap = ds.snapPx(theme.space_2xs, scale);
    const line = lineBox(scale);
    const padding_y = ds.snapPx(@max(0, (control - line) / 2), scale);
    return .{
        .control_height = control,
        .frame_padding = padding,
        .border = border,
        .entry_padding_y = padding_y,
        // Derived from the remainder, not from the line: `control - 2·padding_y`
        // leaves nothing over, so the entry's outer height is *exactly* the
        // control height rather than a rounding away from it.
        .entry_row = @max(0, control - 2 * padding_y),
        .row_gap = gap,
        .single_line_height = 2 * control + gap + 2 * (padding + border),
    };
}

/// One line of `font`, or a nominal line with no window to measure against.
fn lineBoxOf(font: dvui.Font) f32 {
    if (dvui.current_window == null) {
        return @as(f32, @floatFromInt(tokens.current.font_size_md)) * 1.55;
    }
    return font.lineHeight();
}

/// One line of the entry's font, snapped. Falls back to a nominal 1.55 × the
/// font size with no window to ask (`opts` resolvers are unit-tested with no
/// font cache); the value only feeds `entry_padding_y`, which is asserted for
/// snapping rather than for a particular number.
fn lineBox(scale: f32) f32 {
    if (dvui.current_window == null) {
        return ds.snapPx(@as(f32, @floatFromInt(tokens.current.font_size_md)) * 1.55, scale);
    }
    return ds.snapPx(composerFont().lineHeight(), scale);
}

/// The card: `surface_2`, a subtle border that turns accent while focused,
/// `radius_lg` corners.
pub fn frameOpts(focused: bool) dvui.Options {
    const theme = tokens.current;
    const metrics = composerMetrics(ds.pixelScale());
    return .{
        .expand = .horizontal,
        .background = true,
        .color_fill = .{ .color = theme.surface_2 },
        .color_border = .{ .color = if (focused) theme.accent.opacity(0.6) else theme.border_subtle },
        .border = dvui.Rect.all(metrics.border),
        .corners = dvui.CornerRect.round(theme.radius_lg),
        .padding = dvui.Rect.all(metrics.frame_padding),
        .margin = dvui.Rect.all(0),
    };
}

/// The box around the entry: pins the entry's min width (a wrapped entry reports
/// its unwrapped width otherwise) while `expand` fills the card; height is free.
pub fn wrapOpts(natural_width: f32) dvui.Options {
    return .{
        .expand = .horizontal,
        .min_size_content = .{ .w = natural_width, .h = 0 },
        .max_size_content = .{ .w = natural_width, .h = dvui.max_float_safe },
        .padding = dvui.Rect.all(0),
        .margin = dvui.Rect.all(0),
    };
}

/// The bare multi-line entry: no chrome of its own, one to eight rows tall, and
/// on one row exactly `chrome_control_height` from top to bottom, like the row
/// of controls under it. Its text starts `space_xs` in from the card's padding,
/// about where the paperclip's glyph starts below it.
pub fn entryOpts(font: dvui.Font, metrics: Metrics) dvui.Options {
    const theme = tokens.current;
    return .{
        .expand = .horizontal,
        .background = false,
        .border = dvui.Rect.all(0),
        .margin = dvui.Rect.all(0),
        .padding = ds.paddingXY(theme.space_xs, metrics.entry_padding_y),
        .color_text = .{ .color = theme.text_primary },
        .font = font,
        .min_size_content = .{ .w = 0, .h = metrics.entry_row * min_rows },
        .max_size_content = .{
            .w = dvui.max_float_safe,
            .h = metrics.entry_row + (max_rows - 1) * lineBoxOf(font),
        },
    };
}

test {
    _ = @import("composer_tests.zig");
}
