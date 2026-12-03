const std = @import("std");

const E = error{ A, B };

fn eq(a: ?E, b: ?E) bool {
    return a == b;
}

fn eqAny(a: ?anyerror, b: ?anyerror) bool {
    return a == b;
}

pub fn main() void {
    var n1: ?E = null;
    var n2: ?E = null;
    var a1: ?E = error.A;
    var a2: ?E = error.A;
    var b1: ?E = error.B;
    std.mem.doNotOptimizeAway(&n1);
    std.mem.doNotOptimizeAway(&n2);
    std.mem.doNotOptimizeAway(&a1);
    std.mem.doNotOptimizeAway(&a2);
    std.mem.doNotOptimizeAway(&b1);
    std.debug.print("?E    null==null {} A==A {} A==B {} A==null {}\n", .{ eq(n1, n2), eq(a1, a2), eq(a1, b1), eq(a1, n1) });
    var x1: ?anyerror = null;
    var x2: ?anyerror = null;
    var y1: ?anyerror = error.A;
    var y2: ?anyerror = error.A;
    std.mem.doNotOptimizeAway(&x1);
    std.mem.doNotOptimizeAway(&x2);
    std.mem.doNotOptimizeAway(&y1);
    std.mem.doNotOptimizeAway(&y2);
    std.debug.print("?any  null==null {} A==A {} A==null {}\n", .{ eqAny(x1, x2), eqAny(y1, y2), eqAny(y1, x1) });
}
