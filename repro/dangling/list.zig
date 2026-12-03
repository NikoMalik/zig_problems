const std = @import("std");

const Conn = struct { fd: i32, open: bool };

pub fn main() !void {
    const gpa = std.heap.page_allocator;
    var conns: std.ArrayList(Conn) = .empty;
    defer conns.deinit(gpa);
    try conns.append(gpa, .{ .fd = 3, .open = true });
    const first = &conns.items[0];
    for (0..1000) |i| try conns.append(gpa, .{ .fd = @intCast(i + 4), .open = true });
    first.open = false;
    std.debug.print("conns[0].open = {}\n", .{conns.items[0].open});
}
