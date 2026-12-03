const std = @import("std");
pub fn main() !void {
const i = std.mem.indexOfScalar(u8, "abc", 98); std.debug.print("{any}\n", .{i});
}
