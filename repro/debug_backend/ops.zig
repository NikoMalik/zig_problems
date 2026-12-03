const std = @import("std");

var state: u64 = 0x9E3779B97F4A7C15;
fn next() u64 {
    state ^= state << 13;
    state ^= state >> 7;
    state ^= state << 17;
    return state;
}
fn r128() u128 {
    return (@as(u128, next()) << 64) | next();
}

fn h(acc: *u64, v: anytype) void {
    const T = @TypeOf(v);
    const U = @Int(.unsigned, @bitSizeOf(T));
    const bits: U = @bitCast(v);
    var x: u128 = bits;
    var k: usize = 0;
    while (k < 16) : (k += 1) {
        acc.* = (acc.* ^ @as(u8, @truncate(x))) *% 0x100000001b3;
        x >>= 8;
    }
}

pub fn main() void {
    var res: [32]u64 = @splat(0xcbf29ce484222325);
    var i: usize = 0;
    while (i < 20000) : (i += 1) {
        const a = r128();
        var b = r128() >> @as(u7, @truncate(next() % 120));
        if (b == 0) b = 1;
        const sa: i128 = @bitCast(a);
        const sb: i128 = @bitCast(b);
        const sh: u7 = @truncate(next());
        h(&res[0], a *% b);
        h(&res[1], a / b);
        h(&res[2], a % b);
        h(&res[3], @divTrunc(sa, sb));
        h(&res[4], @rem(sa, sb));
        h(&res[5], @mod(sa, sb));
        h(&res[6], a << sh);
        h(&res[7], sa >> sh);
        h(&res[8], @popCount(a) +% @clz(b) +% @ctz(a));
        const mo = @mulWithOverflow(sa, sb);
        h(&res[9], mo[0]);
        h(&res[9], mo[1]);
        h(&res[10], a +| b);
        h(&res[11], sa *| sb);
        const f: f64 = @floatFromInt(a);
        h(&res[12], f);
        const g: f32 = @floatFromInt(sa);
        h(&res[13], g);
        const x: f64 = @bitCast(next() & 0x43df_ffff_ffff_ffff);
        h(&res[14], @as(u64, @intFromFloat(@abs(x))));
        const y: f128 = @floatFromInt(a);
        h(&res[15], y / @as(f128, @floatFromInt(b)));
        const z: f80 = @floatFromInt(sa);
        h(&res[16], z * 3.5);
        const w: f16 = @floatCast(@as(f64, @floatFromInt(@as(i32, @truncate(sa)))) / 1000.0);
        h(&res[17], w);
        h(&res[18], @as(u128, @intFromFloat(@abs(y) / 3.0)));
        const v1: @Vector(4, u32) = @bitCast(a);
        const v2: @Vector(4, u32) = @bitCast(b);
        h(&res[19], v1 *% v2);
        h(&res[20], v1 / (v2 | @as(@Vector(4, u32), @splat(1))));
        h(&res[21], @reduce(.Add, v1 +% v2));
        const v3: @Vector(16, u8) = @bitCast(a);
        const v4: @Vector(16, u8) = @bitCast(b);
        h(&res[22], v3 +| v4);
        h(&res[23], @as(u16, @bitCast(v3 > v4)));
        h(&res[24], @min(v3, v4));
        h(&res[25], @shuffle(u8, v3, v4, [_]i32{ 0, -1, 2, -3, 4, -5, 6, -7, 8, -9, 10, -11, 12, -13, 14, -15 }));
        const odd: u65 = @truncate(a);
        const odd2: u65 = @truncate(b | 1);
        h(&res[26], odd *% odd2);
        h(&res[27], odd / odd2);
        const s33: i33 = @truncate(sa);
        h(&res[28], s33 >> @as(u6, @truncate(sh % 33)));
        h(&res[29], @byteSwap(a));
        h(&res[30], @bitReverse(sb));
        h(&res[31], std.math.sqrt(@as(f64, @floatFromInt(a >> 64))));
    }
    for (res, 0..) |r, k| std.debug.print("{d} {x}\n", .{ k, r });
}
