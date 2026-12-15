//! The geometric rules, run over the widgets one design-system fixture draws.
//!
//! These are the same rules — and the same tolerances — that the engine's
//! `zigame ui lint` runs over a whole editor pane
//! (`D:\Dev\zigame\src\editor\ui_lint.zig`). They live here too because the
//! engine can only see the design system through a pinned commit: a finding it
//! reports against `src/widgets/plan_card.zig:63` has to be *provable and
//! fixable* in this repo, before any pin moves, or the fix is a guess.
//!
//! Only the four rules that ds widgets can actually be responsible for are
//! implemented. Containment, overlap and elision are the composing app's
//! business — a widget cannot know how small a pane it will be put in — except
//! for a widget that promises to fit any width: `elided` checks that one.
//!
//!   snapped    at a fractional scale, everything that draws a visible edge
//!              lands within 0.01 of a whole physical pixel. Half a pixel off
//!              is a grey line where a black one was meant, and that is most of
//!              what "blurry at 175 %" means.
//!   grid       the gap between two siblings of a row or column is a multiple
//!              of 4 logical px (±0.5). 1 px dividers are exempt — a line is
//!              not a box on the grid.
//!   row_centre a child of a horizontal row that does not fill it shares the
//!              row's vertical centre line within 0.5 px.
//!   hit_target anything clickable is at least 24 logical px on both axes.
//!   line       a label is given one whole line of its text: dvui clips a
//!              label's letters to its content rect and draws the line from
//!              the top, so a rect shorter than the line box (1.3 em for every
//!              embedded face) cuts the descenders off at the baseline. A
//!              widget that pins its height has to leave its label that much.
const std = @import("std");
const dvui = @import("dvui");

pub const tolerance: f32 = 0.5;
pub const snap_tolerance: f32 = 0.01;
pub const grid_step: f32 = 4;
pub const min_hit_target: f32 = 24;
pub const divider_thickness: f32 = 1.5;

pub const Rule = enum { snapped, grid, row_centre, hit_target, line };

/// One line of text, in ems: the embedded faces' hhea box (`helpers/fonts.zig`
/// reads it back from the TTF bytes).
pub const line_box_em: f32 = 1.3;

const nl = "\n";

pub const Counts = struct {
    snapped: usize = 0,
    grid: usize = 0,
    row_centre: usize = 0,
    hit_target: usize = 0,
    line: usize = 0,

    pub fn total(self: Counts) usize {
        return self.snapped + self.grid + self.row_centre + self.hit_target + self.line;
    }
};

/// One captured widget, with its rects converted to logical px alongside the
/// physical ones the `snapped` rule measures.
pub const Node = struct {
    id: u64,
    name: []const u8,
    src_file: []const u8,
    src_line: u32,
    background: bool,
    /// Logical (scale-divided) border and content rects.
    border: dvui.Rect,
    content: dvui.Rect,
    physical: dvui.Rect.Physical,
    parent: ?usize,
    children: usize = 0,
    /// The largest font size the widget drew text in (logical px), 0 for none.
    text_size: f32 = 0,
    /// Logical: the whole rect its parent gave it, margin included.
    margin: dvui.Rect = .{},
    expand: dvui.Options.Expand = .none,
    visible: bool = true,
};

fn toLogical(rect: dvui.Rect.Physical, scale: f32) dvui.Rect {
    return .{ .x = rect.x / scale, .y = rect.y / scale, .w = rect.w / scale, .h = rect.h / scale };
}

const clickable_words = [_][]const u8{ "button", "checkbox", "chip", "toggle", "switch", "radio", "tab" };

fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (needle.len == 0 or haystack.len < needle.len) return false;
    var start: usize = 0;
    while (start + needle.len <= haystack.len) : (start += 1) {
        var same = true;
        for (needle, 0..) |wanted, offset| {
            if (std.ascii.toLower(haystack[start + offset]) != std.ascii.toLower(wanted)) {
                same = false;
                break;
            }
        }
        if (same) return true;
    }
    return false;
}

fn isClickable(node: Node) bool {
    if (std.mem.eql(u8, node.name, "Button")) return true;
    if (std.mem.eql(u8, node.name, "TextEntry")) return true;
    for (clickable_words) |word| {
        if (containsIgnoreCase(node.name, word)) return true;
    }
    return false;
}

fn drawsAnEdge(node: Node) bool {
    if (node.background) return true;
    if (node.border.w <= divider_thickness or node.border.h <= divider_thickness) return true;
    return node.children == 0 and node.name.len == 0;
}

const Orientation = enum { empty, single, horizontal, vertical, stacked };

fn orientationOf(nodes: []const Node, children: []const usize) Orientation {
    if (children.len == 0) return .empty;
    if (children.len == 1) return .single;
    var horizontal = true;
    var vertical = true;
    var advance_x: f32 = 0;
    var advance_y: f32 = 0;
    var index: usize = 1;
    while (index < children.len) : (index += 1) {
        const previous = nodes[children[index - 1]].border;
        const current = nodes[children[index]].border;
        const shared_x = @min(previous.x + previous.w, current.x + current.w) - @max(previous.x, current.x);
        const shared_y = @min(previous.y + previous.h, current.y + current.h) - @max(previous.y, current.y);
        if (current.x <= previous.x + tolerance) horizontal = false;
        if (shared_y <= 0) horizontal = false;
        if (shared_x > 0.5 * @min(previous.w, current.w)) horizontal = false;
        if (current.y <= previous.y + tolerance) vertical = false;
        if (shared_x <= 0) vertical = false;
        if (shared_y > 0.5 * @min(previous.h, current.h)) vertical = false;
        advance_x += current.x - previous.x;
        advance_y += current.y - previous.y;
    }
    if (horizontal and vertical) return if (advance_x >= advance_y) .horizontal else .vertical;
    if (horizontal) return .horizontal;
    if (vertical) return .vertical;
    return .stacked;
}

/// Run the rules over the frame dvui has just built. Arm the capture with
/// `dvui.debug.captureFrame()` before that frame, and call this after it — the
/// capture is retained until the next one.
///
/// `only_file`, when given, limits the report to widgets registered from that
/// source file, so a fixture can hold a page's worth of scaffolding and still
/// assert about exactly one widget.
/// The frame dvui has just built, as a flat array of `Node` in registration
/// order. Arm the capture with `dvui.debug.captureFrame()` before that frame.
/// The caller owns the slice.
///
/// Exposed so a test can assert about a widget's actual rect — "these three
/// controls share a top and a bottom edge" — with the same numbers the rules
/// below are measured in, instead of a second, differently-wrong measurement.
pub fn snapshot(allocator: std.mem.Allocator, scale: f32) ![]Node {
    const captured = dvui.debug.lastCapture() orelse return error.NoCapture;
    return build(allocator, captured.widgets.items, scale);
}

/// `snapshot` of one of the frames `dvui.debug.captureFrames(n)` kept,
/// `index` 0 the oldest: to follow a widget through consecutive frames, from
/// the one it first appears in. The caller owns the slice.
///
///   dvui.debug.captureFrames(4);
///   for (0..5) |_| _ = try dvui.testing.step(frame);
///   const first = try lint.snapshotFrame(allocator, 0, scale);
pub fn snapshotFrame(allocator: std.mem.Allocator, index: usize, scale: f32) ![]Node {
    if (index >= dvui.debug.capturedFrameCount()) return error.NoCapture;
    return build(allocator, dvui.debug.frames.items[index].widgets.items, scale);
}

fn build(allocator: std.mem.Allocator, raw: []const dvui.Debug.CapturedWidget, scale: f32) ![]Node {
    var nodes = try allocator.alloc(Node, raw.len);
    errdefer allocator.free(nodes);

    var positions: std.AutoHashMapUnmanaged(u64, usize) = .empty;
    defer positions.deinit(allocator);
    try positions.ensureTotalCapacity(allocator, @intCast(raw.len + 1));
    for (raw, 0..) |node, index| {
        const key = node.id.asU64();
        if (!positions.contains(key)) positions.putAssumeCapacity(key, index);
    }

    for (raw, 0..) |node, index| {
        const id = node.id.asU64();
        const parent_id = node.parent_id.asU64();
        nodes[index] = .{
            .id = id,
            .name = node.name orelse "",
            .src_file = std.fs.path.basename(node.src_file),
            .src_line = node.src_line,
            .background = node.background,
            .border = toLogical(node.rect_border, scale),
            .content = toLogical(node.rect_content, scale),
            .physical = node.rect_border,
            .margin = toLogical(node.rect_margin, scale),
            .expand = node.expand,
            .visible = node.visible,
            .parent = if (parent_id == id) null else positions.get(parent_id),
            .text_size = tallest: {
                var tallest: f32 = 0;
                for (node.textSizes()) |size| tallest = @max(tallest, size);
                break :tallest tallest;
            },
        };
    }
    for (nodes) |node| {
        if (node.parent) |slot| nodes[slot].children += 1;
    }
    return nodes;
}

pub fn run(allocator: std.mem.Allocator, scale: f32, only_file: ?[]const u8, print: bool) !Counts {
    const nodes = try snapshot(allocator, scale);
    defer allocator.free(nodes);
    const raw_len = nodes.len;

    // children of each node, in registration order
    var children_of = try allocator.alloc(std.ArrayListUnmanaged(usize), raw_len);
    defer {
        for (children_of) |*list| list.deinit(allocator);
        allocator.free(children_of);
    }
    for (children_of) |*list| list.* = .empty;
    for (nodes, 0..) |node, index| {
        if (node.parent) |slot| try children_of[slot].append(allocator, index);
    }

    var counts: Counts = .{};

    const mine = struct {
        fn check(node: Node, filter: ?[]const u8) bool {
            const want = filter orelse return true;
            return std.mem.eql(u8, node.src_file, want);
        }
    }.check;

    // ── snapped ──────────────────────────────────────────────────────────────
    if (scale > 1 + snap_tolerance) {
        for (nodes) |node| {
            if (!mine(node, only_file)) continue;
            if (!drawsAnEdge(node)) continue;
            if (node.physical.w <= 0 or node.physical.h <= 0) continue;
            const edges = [_]f32{
                node.physical.x,
                node.physical.y,
                node.physical.x + node.physical.w,
                node.physical.y + node.physical.h,
            };
            const edge_names = [_][]const u8{ "left", "top", "right", "bottom" };
            for (edges, edge_names) |edge, edge_name| {
                if (@abs(edge - @round(edge)) <= snap_tolerance) continue;
                counts.snapped += 1;
                if (print) std.debug.print(
                    "  snapped: {s}:{d} {s} {s} edge {d:.3} rect {d:.3},{d:.3} {d:.3}x{d:.3}" ++ nl,
                    .{ node.src_file, node.src_line, node.name, edge_name, edge, node.physical.x, node.physical.y, node.physical.w, node.physical.h },
                );
                break;
            }
        }
    }

    // ── hit_target ───────────────────────────────────────────────────────────
    for (nodes) |node| {
        if (!mine(node, only_file)) continue;
        if (!isClickable(node)) continue;
        if (node.border.w < min_hit_target - tolerance or node.border.h < min_hit_target - tolerance) {
            counts.hit_target += 1;
            if (print) std.debug.print(
                "  hit_target: {s}:{d} {s} is {d:.2} x {d:.2}\n",
                .{ node.src_file, node.src_line, node.name, node.border.w, node.border.h },
            );
        }
    }

    // ── line ─────────────────────────────────────────────────────────────────
    for (nodes) |node| {
        if (!mine(node, only_file)) continue;
        if (node.text_size == 0 or !std.mem.eql(u8, node.name, "Label")) continue;
        const needed = node.text_size * line_box_em;
        if (node.content.h + tolerance >= needed) continue;
        counts.line += 1;
        if (print) std.debug.print(
            "  line: {s}:{d} {s} has {d:.2} px for a {d:.2} px line of {d} px text" ++ nl,
            .{ node.src_file, node.src_line, node.name, node.content.h, needed, node.text_size },
        );
    }

    // ── grid + row_centre ────────────────────────────────────────────────────
    for (nodes, 0..) |_, index| {
        const children = children_of[index].items;
        if (children.len < 2) continue;
        const direction = orientationOf(nodes, children);
        if (direction != .horizontal and direction != .vertical) continue;

        var step: usize = 1;
        while (step < children.len) : (step += 1) {
            const previous = nodes[children[step - 1]];
            const current = nodes[children[step]];
            if (!mine(current, only_file)) continue;
            const gap = if (direction == .horizontal)
                current.border.x - (previous.border.x + previous.border.w)
            else
                current.border.y - (previous.border.y + previous.border.h);
            if (gap < 0) continue;
            const thin = if (direction == .horizontal)
                previous.border.w <= divider_thickness or current.border.w <= divider_thickness
            else
                previous.border.h <= divider_thickness or current.border.h <= divider_thickness;
            if (thin) continue;
            const nearest = @round(gap / grid_step) * grid_step;
            if (@abs(gap - nearest) <= tolerance) continue;
            counts.grid += 1;
            if (print) std.debug.print(
                "  grid: {s}:{d} {s} sits {d:.2} px after {s} (nearest {d:.0})\n",
                .{ current.src_file, current.src_line, current.name, gap, previous.name, nearest },
            );
        }

        if (direction != .horizontal) continue;
        const row = nodes[index];
        if (row.content.h <= 0) continue;
        const row_centre_y = row.content.y + row.content.h / 2;
        for (children) |child_index| {
            const child = nodes[child_index];
            if (!mine(child, only_file)) continue;
            // A child that fills the row has nothing to centre.
            if (child.border.h >= row.content.h - tolerance) continue;
            const child_centre = child.border.y + child.border.h / 2;
            const delta = @abs(child_centre - row_centre_y);
            if (delta <= tolerance) continue;
            counts.row_centre += 1;
            if (print) std.debug.print(
                "  row_centre: {s}:{d} {s} is {d:.2} px off the row centre\n",
                .{ child.src_file, child.src_line, child.name, delta },
            );
        }
    }

    return counts;
}

/// The engine's `elided` rule, for a widget whose contract says it fits any
/// width it is given (a tool card's row): a leaf that does not stretch
/// across and was given less width than dvui measured for it (its last
/// `minSizeGet`, margin included) is cut off. Returns how many from
/// `only_file` are. Not part of `run`: most widgets leave the room to the app.
///
///   const nodes = try lint.snapshot(allocator, scale);
///   try std.testing.expectEqual(@as(usize, 0), lint.elided(nodes, "tool_card.zig", true));
pub fn elided(nodes: []const Node, only_file: ?[]const u8, print: bool) usize {
    var count: usize = 0;
    for (nodes) |node| {
        if (node.children != 0 or !node.visible or node.expand.isHorizontal()) continue;
        if (only_file) |want| if (!std.mem.eql(u8, node.src_file, want)) continue;
        const wanted = dvui.minSizeGet(@fromBackingInt(@intCast(node.id))) orelse continue;
        if (wanted.w <= 0 and wanted.h <= 0) continue;
        const margin = @max(0, node.margin.w - node.border.w);
        const cut = wanted.w - node.border.w - margin;
        if (cut <= tolerance) continue;
        count += 1;
        if (print) std.debug.print(
            "  elided: {s}:{d} {s} wants {d:.2} px but has {d:.2} ({d:.2} px cut off)\n",
            .{ node.src_file, node.src_line, node.name, wanted.w, node.border.w, cut },
        );
    }
    return count;
}
