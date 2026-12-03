export fn twice(a: *u32, b: *const u32) void {
    a.* += b.*;
    a.* += b.*;
}
export fn addv(a: [*]u32, b: [*]const u32, n: usize) void {
    var i: usize = 0;
    while (i < n) : (i += 1) a[i] += b[0];
}
