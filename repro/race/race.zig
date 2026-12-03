const std = @import("std");

const Stats = struct { requests: u64 = 0 };

fn worker(s: *Stats) void {
    for (0..1_000_000) |_| s.requests += 1;
}

pub fn main() !void {
    var stats: Stats = .{};
    var ts: [4]std.Thread = undefined;
    for (&ts) |*t| t.* = try std.Thread.spawn(.{}, worker, .{&stats});
    for (ts) |t| t.join();
    std.debug.print("requests = {d},expected 4000000\n", .{stats.requests});
}
