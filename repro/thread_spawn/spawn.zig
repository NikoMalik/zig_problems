const std = @import("std");
const linux = std.os.linux;
const build_options = @import("build_options");

pub const std_options: std.Options = .{
    .signal_stack_size = if (build_options.no_sigstack) null else @as(?u64, 1 << 18),
};

fn now() i64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @as(i64, ts.sec) * 1_000_000_000 + ts.nsec;
}

fn work(x: *usize) void {
    x.* += 1;
}

pub fn main() void {
    const n = 20000;
    var x: usize = 0;
    const t0 = now();
    for (0..n) |_| {
        const t = std.Thread.spawn(.{ .stack_size = build_options.stack_size }, work, .{&x}) catch @panic("spawn");
        t.join();
    }
    const t1 = now();
    std.debug.print("{d:.0} ns per spawn+join,x={d}\n", .{ @as(f64, @floatFromInt(t1 - t0)) / n, x });
}
