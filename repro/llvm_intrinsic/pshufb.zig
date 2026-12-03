const std = @import("std");

const V = @Vector(16, i8);

extern fn @"llvm.x86.ssse3.pshuf.b.128"(a: V, b: V) V;

pub fn main() void {
    var table: V = .{ 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25 };
    var idx: V = .{ 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0 };
    std.mem.doNotOptimizeAway(&table);
    std.mem.doNotOptimizeAway(&idx);
    const r = @"llvm.x86.ssse3.pshuf.b.128"(table, idx);
    std.debug.print("{any}\n", .{r});
}
