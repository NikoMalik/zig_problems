const std = @import("std");
pub fn main() !void {
var gpa: std.heap.GeneralPurposeAllocator(.{}) = .init; defer _ = gpa.deinit(); const a = gpa.allocator(); const p = try a.alloc(u8, 4); a.free(p);
}
