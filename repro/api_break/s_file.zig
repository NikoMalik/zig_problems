const std = @import("std");
pub fn main() !void {
const f = try std.fs.cwd().openFile("s_file.zig", .{}); defer f.close(); var b: [8]u8 = undefined; _ = try f.read(&b);
}
