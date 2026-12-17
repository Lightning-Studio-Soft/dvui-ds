/// Design tokens — the theme contract for dvui-ds widgets.
///
/// Consumers create a `Theme` struct with their color/spacing values and
/// pass it to `ds.init()`. Widgets read `tokens.current` at draw time.
const dvui = @import("dvui");
const ds = @import("ds.zig");
const color = @import("helpers/color.zig");

pub const Color = dvui.Color;

pub const Variant = enum {
    filled,
    outlined,
    ghost,
    danger,
    accent_ghost,
    /// A ghost until the pointer is over it, then `danger`: a window's close
    /// button, which is not an alarm while nobody is reaching for it.
    ghost_danger,
};

pub const Size = enum {
    sm,
    md,
    lg,
};

/// Theme token struct — all values required by ds widgets.
/// Named to match the Design System color tokens.
pub const Theme = struct {
    // ── Surfaces ─────────────────────────────────────────────────────────────
    surface_0: Color, // App background
    surface_1: Color, // Cards, panels
    surface_2: Color, // Elevated surfaces
    surface_3: Color, // Borders, dividers
    surface_4: Color, // Hover states

    // ── Text ─────────────────────────────────────────────────────────────────
    text_primary: Color, // Headings, body
    text_secondary: Color, // Descriptions
    text_muted: Color, // Captions, hints
    text_ghost: Color, // Placeholders

    // ── Accent ───────────────────────────────────────────────────────────────
    accent: Color, // Primary interactive
    accent_muted: Color, // Hover/pressed accent

    // Accent *surfaces*: what a selected row, an active chip, an accent pill or
    // a filled button is actually painted with.
    //
    // These exist because the obvious construction does not work. Painting the
    // accent at a low alpha over the app background — 16 % over `#0C0E14` —
    // lands at about 2 % luminance whatever the accent was, so a selected row
    // came out a murky navy and changing the blue did nothing to it. A surface
    // *mixed* towards the accent keeps the luminance the palette asked for, and
    // a selected row reads as a light blue tint.
    //
    // All optional: leave them null and they are derived from `accent` and
    // `surface_0`, so a custom theme still only has to name one blue.
    /// The tonal surface behind accent content.
    accent_soft: ?Color = null,
    /// …hovered.
    accent_soft_hover: ?Color = null,
    /// Text and icons drawn on `accent_soft`. Lighter than `accent`, which is
    /// tuned to read on the app background and only reaches 3.58:1 on the soft
    /// surface — under the 4.5 body-text bar.
    accent_on_soft: ?Color = null,
    /// The accent itself, hovered and pressed.
    accent_hover: ?Color = null,
    accent_pressed: ?Color = null,

    // ── Destructive ──────────────────────────────────────────────────────────
    destructive: Color, // Dangerous actions
    destructive_muted: Color, // Hover/pressed destructive
    /// A caution — a running tool, a non-fatal diagnostic.
    warning: Color = .fromHex("#E8B86D"),
    /// A completed, healthy outcome.
    success: Color = .fromHex("#6FCF97"),

    // ── Borders ──────────────────────────────────────────────────────────────
    border: Color, // Default borders (rgba 255,255,255,0.10)
    border_subtle: Color, // Light dividers (rgba 255,255,255,0.06)
    border_input: Color, // Input field borders (rgba 255,255,255,0.12)
    border_strong: Color, // Emphasis borders (rgba 255,255,255,0.18)

    // ── Spacing ──────────────────────────────────────────────────────────────
    space_3xs: f32 = 2,
    space_2xs: f32 = 4,
    space_xs: f32 = 6,
    space_sm: f32 = 8,
    space_md: f32 = 12,
    space_lg: f32 = 16,
    space_xl: f32 = 20,
    space_2xl: f32 = 24,

    // ── Radii ────────────────────────────────────────────────────────────────
    radius_sm: f32 = 6,
    radius_md: f32 = 8,
    radius_lg: f32 = 12,
    radius_xl: f32 = 16,

    // ── Icon sizes ───────────────────────────────────────────────────────────
    // **On the 4 px grid, matched to the type beside them**: 12 beside a
    // caption (11 / 12), 16 beside the body (13), 20 beside a title (15 / 18) —
    // the browser's 16 px icon in a 13 px UI. An icon is a LEAF that draws an
    // edge, so its size is its own two edges: the old 11 / 14 were 19.25 and
    // 24.5 physical pixels at 175 %, which no position can put back on the
    // grid, and an 11 px icon centred in a 28 px row landed on a half pixel as
    // well (28 − 11 is odd). 12 / 16 / 20 are whole physical pixels at 1.0,
    // 1.25, 1.5, 1.75 and 2.0 and share their parity with a 28 px row.
    icon_sm: f32 = 12,
    icon_md: f32 = 16,
    icon_lg: f32 = 20,

    // ── Spinner sizes ────────────────────────────────────────────────────────
    spinner_sm: f32 = 12,
    spinner_md: f32 = 16,
    spinner_lg: f32 = 20,

    // ── Border widths ────────────────────────────────────────────────────────
    border_width: f32 = 1,

    // ── Font ──────────────────────────────────────────────────────────────────
    font_family: [:0]const u8 = "Geist",
    /// Monospace family: code blocks, inline code, the label `.mono` FontToken,
    /// tool-card names and the composer hint row (`ds.fontMono` / `dvuiTheme().font_mono`).
    font_family_mono: [:0]const u8 = "Geist Mono",

    // ── Font sizes (pixel) ───────────────────────────────────────────────────
    // **One type scale**, CSS pixels (`ds.font` asks dvui for `.pixel` size,
    // the em in logical pixels): 13 is the body — what a desktop app built on
    // the web sets its UI in (VS Code, Figma, Linear) — and every other step is
    // a reason to differ from it:
    //   xs 11  a badge, a key hint, a count: text you glance at, never read;
    //   sm 12  a caption or a meta line under a title (time, size, path);
    //   md 13  the body: labels, fields, buttons, menus, a card's title in
    //          `fontMedium` (weight, not size, makes a title in a dense UI);
    //   lg 15  a sheet's or a section's title;
    //   xl 18  a page's heading (a modal, the welcome sheet's sections);
    //   2xl 22 the one display line (the welcome sheet's wordmark).
    // Above the body the steps grow by about a fifth (13 → 15 → 18 → 22), which
    // reads as a hierarchy without a jump; below it they move by a pixel,
    // because small text only needs to be quieter, not much smaller.
    font_size_xs: u16 = 11,
    font_size_sm: u16 = 12,
    font_size_md: u16 = 13,
    font_size_lg: u16 = 15,
    font_size_xl: u16 = 18,
    font_size_2xl: u16 = 22,

    // ── Line heights (pixel) ─────────────────────────────────────────────────
    // The pitch between two lines of a paragraph at each step, on the 4 px grid
    // (whole physical pixels at 1.25, 1.5, 1.75 and 2.0) and never under the
    // face's own line box (ascender + descender, 1.3 em for Geist): about 1.5
    // for the body, 1.3 for the steps either side. The font helpers set dvui's
    // `line_height_factor` from these (`ds.lineHeight`).
    line_height_xs: f32 = 16,
    line_height_sm: f32 = 16,
    line_height_md: f32 = 20,
    line_height_lg: f32 = 20,
    line_height_xl: f32 = 24,
    line_height_2xl: f32 = 32,

    // ── Opacity ──────────────────────────────────────────────────────────────
    opacity_disabled: f32 = 0.4,
    opacity_fill_rest: u8 = 30,
    opacity_fill_hover: u8 = 64,
    opacity_fill_press: u8 = 76,
    opacity_subtle_rest: u8 = 10,
    opacity_subtle_hover: u8 = 18,
    opacity_subtle_press: u8 = 25,
    opacity_ghost_hover: u8 = 15,
    opacity_ghost_press: u8 = 23,
    opacity_track: u8 = 5, // divisor: track_alpha = color.a / track_opacity

    // ── State layers (Material 3) ──────────────────────────────────────────────
    // Translucent overlay drawn over a control's shape on interaction. Alphas are
    // the M3 ratios (hover 8%, focus 10%, press 12%) expressed as 0–255.
    state_hover: u8 = 20, // ~8%
    state_focus: u8 = 26, // ~10%
    state_press: u8 = 31, // ~12%

    // Tonal fill alpha for chips/badges (a colored wash behind colored text).
    opacity_tonal_fill: u8 = 40, // ~16%

    // ── Elevation / shadow ─────────────────────────────────────────────────────
    // Drop-shadow color + peak alpha for elevated surfaces (cards, dialogs,
    // tooltips). Per-widget blur radius / offset stays in the widget (geometry).
    shadow_color: Color = .black,
    shadow_alpha: f32 = 0.4,

    // ── Glass (backdrop-filter surfaces) ──────────────────────────────
    // A glass surface is three layers: the blurred capture of whatever is
    // behind it, a tint over that (or the blur reads as mush and text loses
    // contrast), and a 1 px highlight along the top inside edge. The highlight
    // is the layer that actually sells it — it is the specular line a real
    // pane of glass catches, and without it a translucent panel just looks
    // like a weak fill.
    /// Tint painted over the blurred capture. `null` → the theme's `surface_1`,
    /// so a custom theme gets coherent glass without naming a new colour.
    glass_tint: ?Color = null,
    /// Alpha of that tint when the blur is live (≈84 %). Measured against a
    /// bright render, not a mockup: at ≈55 % the blur is prettier and the small
    /// text on top of it is genuinely hard to read, which is not a trade a
    /// tool's inspector gets to make. The blur still reads clearly through it —
    /// and the rule that goes with this number is that text *on* glass uses
    /// `.secondary` or `.primary`, never `.muted`/`.weak`, which are tuned for
    /// an opaque dark surface and vanish over a bright one.
    glass_alpha: u8 = 214,
    /// Alpha of the tint when there is no blur — a backend without render
    /// targets, or a caller that asked for `.solid()` / reduced transparency.
    /// Near-opaque, because an un-blurred 55 % panel over a 3-D scene is
    /// unreadable.
    glass_alpha_opaque: u8 = 250,
    /// CSS `backdrop-filter: blur(<radius>)`, in logical px.
    glass_blur: f32 = 24,
    /// White alpha of the 1 px inner highlight along the top edge (≈12 %).
    glass_edge_alpha: u8 = 30,
    /// White alpha of the hairline around a glass surface (≈8 %).
    glass_border_alpha: u8 = 20,

    // ── Scrim (under a sheet or a dialog) ─────────────────────────────
    // What a sheet covers is frosted (the glass scene's capture, blurred)
    // under a dim tint, so the sheet reads as in front and the view behind as
    // out of play. Without a blur (reduced transparency, no render targets)
    // the tint alone, a little darker, does the same job.
    /// The dim's colour.
    scrim_color: Color = .black,
    /// Its alpha over the frosted view (≈25 %): the blur already says
    /// "behind", so the dim only has to quieten it.
    scrim_alpha: u8 = 64,
    /// Its alpha with no blur under it (≈40 %): the solid scrim.
    scrim_alpha_solid: u8 = 102,

    // ── Window chrome (the double border) ───────────────────────────
    // Two hairlines, not one: a near-black outer ring separates the app from
    // whatever is on the desktop behind it, and a light inner ring lifts the
    // app off that ring. One line alone reads as either a smudge (dark) or a
    // cheap outline (light); the pair reads as a machined edge.
    /// Outer ring. `null` → black.
    border_outer: ?Color = null,
    /// White alpha of the inner ring when the window has focus (≈10 %).
    border_inner_alpha: u8 = 26,
    /// …and when it does not. The window visibly recedes when you click away.
    border_inner_alpha_unfocused: u8 = 12,
    /// Corner radius of the window itself.
    radius_window: f32 = 12,

    // ── Preview frame (the picture) ───────────────────────────────
    /// Corner radius of the framed picture.
    preview_radius: f32 = 10,
    /// Gutter between the pane and the picture. On the 4 px grid.
    preview_inset: f32 = 8,
    /// Black alpha at the corners of the inner vignette (≈35 %). The vignette
    /// is what stops a bright render from bleeding into the chrome — and what
    /// keeps the corners, where floating panels live, from being the brightest
    /// part of the picture.
    preview_vignette_alpha: u8 = 90,
    /// Fraction of the way to the corner at which the vignette starts. Below
    /// this the picture is untouched.
    preview_vignette_start: f32 = 0.55,
    /// White alpha of the hairline drawn *over* the picture's edge (≈15 %).
    preview_hairline_alpha: u8 = 38,

    // ── Elevation ───────────────────────────────────────────
    // A three-step shadow scale, shared so every raised surface agrees.
    // `shadow_color`/`shadow_alpha` above give the colour; these give the
    // geometry (y offset and blur fade, both in logical px).
    /// Resting chips, pills, toolbars.
    elevation_1_offset: f32 = 1,
    elevation_1_fade: f32 = 8,
    /// Cards, popovers.
    elevation_2_offset: f32 = 3,
    elevation_2_fade: f32 = 16,
    /// Dialogs, drawers, anything floating over a live view.
    elevation_3_offset: f32 = 6,
    elevation_3_fade: f32 = 28,

    // ── Chrome metrics ─────────────────────────────────────
    // Shared heights so the title bar, the floating toolbar, the status strip
    // and the history strip line up instead of each picking its own number.
    /// Title bar height.
    chrome_titlebar_height: f32 = 36,
    /// Floating toolbar height: a `chrome_chip_size` chip plus 6 px either side.
    chrome_toolbar_height: f32 = 40,
    /// Status strip height.
    chrome_status_height: f32 = 28,
    /// The one height every control in a control *row* takes — a composer's
    /// attach button, its text entry and its Send button; a toolbar's buttons
    /// and its readouts. It is the `sm` button height, so a row of mixed
    /// controls lines up without anyone padding anything by hand.
    ///
    /// The chat composer is the case that named it: three controls of three
    /// different heights (28.00, 32.50, 26.11) in one row, each dropped to the
    /// bottom by a spacer, is what "not uniform" looked like.
    chrome_control_height: f32 = 28,
    /// Square icon chip. Matches the `sm` button height, and is comfortably
    /// over the 24 px minimum hit target.
    chrome_chip_size: f32 = 28,
    /// Status / selection pill height.
    chrome_pill_height: f32 = 24,
    /// A glyph inside an icon-only button or a chip, as a fraction of that
    /// control's height: 0.5 puts a 14 px glyph in a 28 px button.
    ///
    /// A ratio rather than a size, because the thing being matched is the
    /// *button*, not the type beside it. The old value — `icon_sm`, 11 px in a
    /// 28 px button — is a 0.39 ratio, which reads as a small mark adrift in a
    /// big empty square; modern chrome sits at 0.5–0.6. `icon_sm` keeps its own
    /// job: a glyph standing next to caption text, where 12 next to 11–12 is
    /// right and 16 would tower over it.
    icon_button_ratio: f32 = 0.5,

    // ── Sidebar ──────────────────────────────────────────────────────────────
    sidebar_min_width: f32 = 160,
    sidebar_padding_x: f32 = 16,
    sidebar_padding_y: f32 = 20,

    // ── Animation ────────────────────────────────────────────────────────────
    spinner_duration: i32 = 700_000,

    /// The tonal surface behind accent content: a selected row, an active chip,
    /// an accent pill, a filled button.
    pub fn accentSoft(self: Theme) Color {
        return self.accent_soft orelse color.mix(self.accent, self.surface_0, soft_mix);
    }

    /// `accentSoft` under the pointer.
    pub fn accentSoftHover(self: Theme) Color {
        return self.accent_soft_hover orelse color.mix(self.accent, self.surface_0, soft_hover_mix);
    }

    /// Text and icons on `accentSoft`.
    pub fn accentOnSoft(self: Theme) Color {
        return self.accent_on_soft orelse color.mix(self.accent, .white, on_soft_mix);
    }

    /// The accent under the pointer.
    pub fn accentHover(self: Theme) Color {
        return self.accent_hover orelse color.mix(self.accent, .white, hover_mix);
    }

    /// The accent while held.
    pub fn accentPressed(self: Theme) Color {
        return self.accent_pressed orelse color.mix(self.accent, self.surface_0, pressed_mix);
    }

    // ── Status surfaces ──────────────────────────────────────────────────────
    //
    // Danger, warning and success are built the same way as the accent — mixed
    // towards `surface_0`, never the colour at a low alpha — but with their own,
    // *larger* mix. The accent marks the one thing you are meant to reach for,
    // so its surface sits close: a selected row reads blue. A script error is
    // not something to reach for, and an error card is a panel, not a chip. At
    // `soft_mix` a panel-sized red lands at a saturated brick and a column with
    // two of them becomes the loudest thing on screen. `danger_soft_mix` is
    // what keeps it a tint. **Never reach for `soft_mix` for a status colour.**

    /// The tonal surface behind status content, for any status colour.
    ///
    ///   .color_fill = .{ .color = theme.statusSoft(theme.destructive) },
    pub fn statusSoft(self: Theme, base: Color) Color {
        return color.mix(base, self.surface_0, danger_soft_mix);
    }

    /// `statusSoft` under the pointer.
    pub fn statusSoftHover(self: Theme, base: Color) Color {
        return color.mix(base, self.surface_0, danger_soft_hover_mix);
    }

    /// The tint behind a *panel* — an error card, a warning banner — rather than
    /// behind a chip.
    ///
    /// Size is the reason this is a second constant and not a preference. A
    /// tonal chip is 24 px tall and has to be found; the same distance from the
    /// background across a 400x90 card is a slab, and a column with two of them
    /// in it is the loudest thing on screen. Measured on the fixture rather
    /// than argued: `chat_error_card.png` at `statusSoft` reads as a brick,
    /// at `statusWash` as a tint. The rule generalises — the bigger the
    /// surface, the further it sits from the background.
    ///
    ///   .color_fill = .{ .color = theme.statusWash(theme.destructive) },
    pub fn statusWash(self: Theme, base: Color) Color {
        return color.mix(base, self.surface_0, danger_wash_mix);
    }

    /// The tint behind an error panel.
    pub fn dangerWash(self: Theme) Color {
        return self.statusWash(self.destructive);
    }

    /// The tint behind a caution panel.
    pub fn warningWash(self: Theme) Color {
        return self.statusWash(self.warning);
    }

    /// The tint behind a healthy-outcome panel.
    pub fn successWash(self: Theme) Color {
        return self.statusWash(self.success);
    }

    /// Text and icons on `statusSoft`. The base colour itself only reaches
    /// 3.90:1 on its own tint for `destructive` — under the body-text bar — so
    /// status ink is lightened the way `accentOnSoft` is.
    pub fn onStatusSoft(self: Theme, base: Color) Color {
        _ = self;
        return color.mix(base, .white, on_danger_mix);
    }

    /// The tonal surface behind an error: an error card, a danger pill, the
    /// danger button's fill.
    pub fn dangerSoft(self: Theme) Color {
        return self.statusSoft(self.destructive);
    }

    /// `dangerSoft` under the pointer.
    pub fn dangerSoftHover(self: Theme) Color {
        return self.statusSoftHover(self.destructive);
    }

    /// Text and icons on `dangerSoft`.
    pub fn onDangerSoft(self: Theme) Color {
        return self.onStatusSoft(self.destructive);
    }

    /// The tonal surface behind a caution.
    pub fn warningSoft(self: Theme) Color {
        return self.statusSoft(self.warning);
    }

    /// Text and icons on `warningSoft`.
    pub fn onWarningSoft(self: Theme) Color {
        return self.onStatusSoft(self.warning);
    }

    /// The tonal surface behind a healthy outcome.
    pub fn successSoft(self: Theme) Color {
        return self.statusSoft(self.success);
    }

    /// Text and icons on `successSoft`.
    pub fn onSuccessSoft(self: Theme) Color {
        return self.onStatusSoft(self.success);
    }
};

/// How far each derived accent surface sits between `accent` and its anchor.
/// Tuned against the WCAG table in `tokens_contrast_tests.zig`, which is what
/// stops any of them drifting under the thresholds.
pub const soft_mix: f32 = 0.56;
pub const soft_hover_mix: f32 = 0.50;
pub const on_soft_mix: f32 = 0.60;
pub const hover_mix: f32 = 0.18;
pub const pressed_mix: f32 = 0.18;

/// How far a *status* tonal surface sits from the background — deliberately
/// further than `soft_mix`, so a red panel stays a tint next to a blue control.
///
/// 0.68, not the 0.70 it was drafted at: at 0.70 `destructive` lifts only
/// 1.58:1 off `surface_0`, a hair under the 1.6 floor the band asks for, while
/// 0.68 puts all three of danger / warning / success inside 1.64–2.06. The
/// numbers are asserted in `tokens_contrast_tests.zig`.
pub const danger_soft_mix: f32 = 0.68;
pub const danger_soft_hover_mix: f32 = 0.64;
/// How far a panel-sized status tint sits from the background. Further again
/// than `danger_soft_mix`, because area is loudness: at 0.68 an error card is a
/// brick. 0.84 lands destructive at 1.22:1 — where the old alpha wash sat — but
/// mixed, so it no longer takes its hue from whatever is behind it.
pub const danger_wash_mix: f32 = 0.84;
/// How far status ink is lifted off its base towards white. `destructive` on
/// its own tint is 3.90:1 — under the body bar — so it cannot be its own ink.
///
/// 0.20 is the smallest lift that clears 4.5:1 everywhere the ink is actually
/// drawn: on the tint (4.90), on the tint under the pointer (4.51), and on the
/// approval card, where a *fill-less* danger button sits on a blue-tinted panel
/// (5.24 — the base red only reaches 4.18 there, so "just use `destructive`"
/// was never right either). Smallest, because every step towards white is a
/// step away from reading as red.
pub const on_danger_mix: f32 = 0.20;

/// Active theme — set via `ds.init()`.
pub var current: Theme = default_theme;

/// Returns a dvui.Theme that matches our ds tokens so widgets
/// that fall back to the dvui theme use the correct colors.
pub fn dvuiTheme() dvui.Theme {
    const t = current;
    // Start from Adwaita dark to get embedded fonts, then override colors.
    var theme = dvui.Theme.builtin.adwaita_dark;
    theme.name = "dvui-ds";
    theme.focus = t.accent;
    theme.fill = t.surface_0;
    theme.fill_hover = t.surface_3;
    theme.fill_press = t.surface_4;
    theme.text = t.text_primary;
    theme.border = t.border;
    theme.control = .{
        .fill = t.surface_2,
        .fill_hover = t.surface_3,
        .fill_press = t.surface_4,
    };
    theme.window = .{
        .fill = t.surface_0,
    };
    theme.highlight = .{
        .fill = t.accent,
        .fill_hover = t.accent_muted,
        .text = t.text_primary,
    };
    theme.err = .{
        .fill = t.destructive,
        .fill_hover = t.destructive_muted,
        .text = t.text_primary,
    };
    // Geist (sans) + Geist Mono — using .pixel size_mode for CSS/iced-compatible sizing.
    // From the type scale: body = md (13/20), heading = lg bold (15/20),
    // title = xl bold (18/24).
    theme.embedded_fonts = &geist_fonts;
    theme.font_body = ds.font(current.font_size_md);
    theme.font_heading = ds.fontBold(current.font_size_lg);
    theme.font_title = ds.fontBold(current.font_size_xl);
    theme.font_mono = ds.fontMono(current.font_size_md);
    return theme;
}

const font_family_default: [:0]const u8 = "Geist";
const font_family_mono_default: [:0]const u8 = "Geist Mono";

/// Every face embedded in the binary (SIL OFL, see src/fonts/). Sans: Regular/Medium/Bold.
/// Mono: Regular/Medium — the chat cards ask for `.medium` mono, so both weights ship;
/// a missing weight makes dvui fall back to the nearest one and log it every frame.
const geist_fonts: [5]dvui.Font.Source = .{
    .{
        .family = dvui.Font.array(font_family_default),
        .bytes = @embedFile("fonts/Geist-Regular.ttf"),
    },
    .{
        .family = dvui.Font.array(font_family_default),
        .weight = .medium,
        .bytes = @embedFile("fonts/Geist-Medium.ttf"),
    },
    .{
        .family = dvui.Font.array(font_family_default),
        .weight = .bold,
        .bytes = @embedFile("fonts/Geist-Bold.ttf"),
    },
    .{
        .family = dvui.Font.array(font_family_mono_default),
        .bytes = @embedFile("fonts/GeistMono-Regular.ttf"),
    },
    .{
        .family = dvui.Font.array(font_family_mono_default),
        .weight = .medium,
        .bytes = @embedFile("fonts/GeistMono-Medium.ttf"),
    },
};

/// The embedded font sources `dvuiTheme()` registers (read-only view for tests/tools).
pub fn embeddedFonts() []const dvui.Font.Source {
    return &geist_fonts;
}

/// Fallback dark theme — Cosmic Teal.
pub const default_theme: Theme = blk: {
    @setEvalBranchQuota(10000);
    break :blk .{
        // Surfaces
        .surface_0 = .fromHex("#0C0E14"), // App background
        .surface_1 = .fromHex("#12141A"), // Cards, panels
        .surface_2 = .fromHex("#181B22"), // Elevated surfaces
        .surface_3 = .fromHex("#1F222A"), // Borders, dividers
        .surface_4 = .fromHex("#2A2D36"), // Hover states

        // Text
        .text_primary = .fromHex("#E8EAF0"),
        .text_secondary = .fromHex("#A0A5B0"),
        .text_muted = .fromHex("#646A78"),
        .text_ghost = .fromHex("#3D4250"),

        // Accent — a light modern azure. Chosen over the darker #3B9DFF /
        // #4DA6FF / #5AB0FF candidates in `test/accent_candidates.zig`: all
        // three are *less* luminous than the blue they would have replaced, and
        // the picture shows it — their selected rows read deeper navy, not
        // lighter. Rationale + the WCAG table: AGENTS.md, "The accent, and
        // why a hex is not the decision".
        .accent = .fromHex("#7CC0FF"),
        // The darker step, used for the text-selection highlight under the
        // pointer. Kept in step with `accentPressed()`.
        .accent_muted = .fromHex("#68A0D5"),

        // Destructive
        .destructive = .fromHex("#E87070"),
        .destructive_muted = .fromHex("#B85555"),

        // Status — the same lightness family as the accent, so a row of status
        // dots reads as one set.
        .warning = .fromHex("#E8B86D"),
        .success = .fromHex("#6FCF97"),

        // Borders (approximated as solid for dvui — original uses rgba)
        .border = .fromHex("#2A2C33"), // ~rgba(255,255,255,0.10) on #0C0E14
        .border_subtle = .fromHex("#1E2028"), // ~rgba(255,255,255,0.06) on #0C0E14
        .border_input = .fromHex("#2E3038"), // ~rgba(255,255,255,0.12) on #0C0E14
        .border_strong = .fromHex("#3A3D46"), // ~rgba(255,255,255,0.18) on #0C0E14
    };
};
