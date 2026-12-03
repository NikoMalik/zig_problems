const std = @import("std");

var state: u64 = 0x9E3779B97F4A7C15;
fn next() u64 {
    state ^= state << 13;
    state ^= state >> 7;
    state ^= state << 17;
    return state;
}

fn h(acc: *u64, v: anytype) void {
    const T = @TypeOf(v);
    const U = @Int(.unsigned, @bitSizeOf(T));
    const bits: U = @bitCast(v);
    var x: @Int(.unsigned, @max(@bitSizeOf(T), 8) + 8) = bits;
    var k: usize = 0;
    while (k < (@bitSizeOf(T) + 7) / 8) : (k += 1) {
        acc.* = (acc.* ^ @as(u8, @truncate(x))) *% 0x100000001b3;
        x >>= 8;
    }
}

const P = packed struct(u24) { a: u5, b: i7, c: bool, d: u11 };

fn fl(bits: u64) f64 {
    return @bitCast(bits);
}

pub fn main() void {
    var res: [32]u64 = @splat(0xcbf29ce484222325);
    var i: usize = 0;
    while (i < 20000) : (i += 1) {
        const a: u256 = (@as(u256, next()) << 192) | (@as(u256, next()) << 128) | (@as(u256, next()) << 64) | next();
        var b: u256 = a ^ (@as(u256, next()) << @as(u8, @truncate(next() % 200)));
        b >>= @as(u8, @truncate(next() % 250));
        if (b == 0) b = 3;
        h(&res[0], a / b);
        h(&res[1], a % b);
        h(&res[2], a *% b);
        const sa: i200 = @truncate(@as(i256, @bitCast(a)));
        var sb: i200 = @truncate(@as(i256, @bitCast(b)));
        if (sb == 0) sb = -7;
        h(&res[3], @divFloor(sa, sb));
        h(&res[4], @mod(sa, sb));
        const fa: f64 = @floatFromInt(sa);
        h(&res[5], fa);
        var p: P = @bitCast(@as(u24, @truncate(next())));
        p.b +%= @as(i7, @truncate(@as(i64, @bitCast(next()))));
        p.d = p.d *% 3;
        h(&res[6], p);
        const v3a: @Vector(3, u64) = .{ next(), next(), next() };
        const v3b: @Vector(3, u64) = .{ next() | 1, next() | 1, next() | 1 };
        h(&res[7], v3a / v3b);
        h(&res[8], v3a % v3b);
        const sh: @Vector(3, u6) = .{ @truncate(next()), @truncate(next()), @truncate(next()) };
        h(&res[9], v3a << sh);
        h(&res[10], v3a >> sh);
        const m: @Vector(3, bool) = v3a > v3b;
        h(&res[11], @select(u64, m, v3a, v3b));
        const v5: @Vector(5, i8) = @bitCast(@as(u40, @truncate(next())));
        const v5b: @Vector(5, i8) = @bitCast(@as(u40, @truncate(next())));
        h(&res[12], @reduce(.Min, v5));
        h(&res[13], v5 *| v5b);
        h(&res[14], v5 -| v5b);
        h(&res[15], @abs(v5));
        const nanish = if (next() % 4 == 0) std.math.nan(f32) else @as(f32, @floatFromInt(@as(i32, @truncate(@as(i64, @bitCast(next()))))));
        const vf: @Vector(4, f32) = .{ nanish, 1.5, -0.0, @floatFromInt(@as(u16, @truncate(next()))) };
        const vg: @Vector(4, f32) = .{ 2.0, nanish, 0.0, -3.25 };
        h(&res[16], @min(vf, vg));
        h(&res[17], @max(vf, vg));
        h(&res[18], @mulAdd(@Vector(4, f32), vf, vg, vf));
        const x = fl((next() & 0x40ff_ffff_ffff_ffff) | 0x3000_0000_0000_0000);
        h(&res[19], @round(x));
        h(&res[20], @trunc(x * 0.5));
        h(&res[21], @floor(-x));
        h(&res[22], @ceil(x));
        h(&res[23], @mulAdd(f64, x, x, -x));
        const hf: f16 = @floatCast(x / 4096.0);
        h(&res[24], @sqrt(@abs(hf)));
        h(&res[25], hf * hf - hf);
        const vh: @Vector(8, f16) = @splat(hf);
        h(&res[26], @reduce(.Add, vh * vh));
        const big: u256 = a << @as(u8, @truncate(next()));
        h(&res[27], @as(u32, @clz(big)) + @ctz(big) + @popCount(big));
        const s1 = @shlWithOverflow(a, @as(u8, @truncate(next() % 256)));
        h(&res[28], s1[0]);
        h(&res[28], s1[1]);
        h(&res[29], a <<| @as(u8, @truncate(next() % 256)));
        const ov = @subWithOverflow(sa, sb);
        h(&res[30], ov[0]);
        h(&res[30], ov[1]);
        const vb: @Vector(32, u8) = @bitCast(a);
        h(&res[31], @as(u32, @bitCast(vb == @as(@Vector(32, u8), @splat(@truncate(next()))))));
    }
    for (res, 0..) |r, k| std.debug.print("{d} {x}\n", .{ k, r });
}
