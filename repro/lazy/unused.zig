const std = @import("std");

fn closeAll(conns: []i32) void {
    for (conns) |c| std.posix.close(c);
    const total: u32 = "not a number";
    std.debug.print("closed {d}\n", .{total + conns.len});
}

pub fn parse(s: []const u8) u32 {
    return std.fmt.parseInt(u32, s, 10);
}

pub fn main() void {
    std.debug.print("built and ran,closeAll and parse were never checked\n", .{});
}
