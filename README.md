# why i moved from zig to rust

all numbers are from this machine,x86-64,zig 0.17.1 and 0.15.2,rustc 1.91.1
libc table is from [benchlibc](https://github.com/NikoMalik/benchlibc),median of 3 runs,ns per call
code to reproduce is in `repro/`

the numbered list of problems is in [problems.md](problems.md),sections here use the same numbers
points with a measurement or code go first,then the ones from experience,those need their own links to commits and issues

## how to run

everything is pinned in `flake.nix`: zig 0.17.1 and 0.15.2 from ziglang.org tarballs,rust 1.91.1 from rust-overlay,gcc,static musl gcc,llvm tools,the exact nixpkgs commit is in `flake.lock`,caches go to `.cache/` inside the repo,so nothing from your own zig or rust install is used

```fish
nix develop -c ./run.fish
nix develop -c ./run.fish slice_ub debug_backend
```

flakes have to be enabled,add this to `~/.config/nix/nix.conf` (or `/etc/nix/nix.conf`,on NixOS `nix.settings.experimental-features = [ "nix-command" "flakes" ];` in configuration.nix):

```
experimental-features = nix-command flakes
```

or without touching the config,for one run:

```fish
nix --extra-experimental-features 'nix-command flakes' develop -c ./run.fish
```

needs only nix and x86_64 linux,fish,zig,rust and the rest come from the flake,`nix develop -i` with a clean environment works too

sections: `libc_diff malloc_oom api_break size noalias simd slice_ub debug_backend llvm_intrinsic safe_bench alloc_vtable thread_spawn debug_allocator dangling aliasing lazy race packed translate_c arena compile_time`
zig builds that link libc use `-target x86_64-linux-gnu`,so zig takes its own bundled glibc and doesn't depend on the host glibc
timings depend on the cpu,ratios should stay close,the libc speed table needs [benchlibc](https://github.com/NikoMalik/benchlibc)

## 19. ReleaseSafe compiles an out of bounds write

`repro/slice_ub/slice.zig`:

```zig
const std = @import("std");

fn foo(buf: []u8, start: usize, n: usize) void {
    const dst = buf[start..][0..n];
    for (dst) |*elem| {
        elem.* = 4;
    }
}

pub fn main() void {
    var mem: [16]u8 = @splat(0);
    const buf: []u8 = mem[4..12];
    const start: usize = std.math.maxInt(usize) - 2;
    foo(buf, start, 5);
    std.debug.print("no panic, mem = {any}\n", .{mem});
}
```

Debug,Debug `-fllvm` and ReleaseSafe all print the same:

```
no panic, mem = { 0, 4, 4, 4, 4, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
```

`buf` is `mem[4..12]`,but bytes `mem[1..6]` got written,that's 3 bytes before the slice start,a write out of bounds in the "safe" mode with no panic
looks like zig merges `buf[start..]` and `[0..n]` into one check `start + n <= buf.len`,and `maxInt - 2 + 5` wraps around to 2,so the check passes and the pointer goes to `buf.ptr - 3`

same thing in rust,`repro/slice_ub/slice.rs`,`-O`:

```
thread 'main' panicked at slice.rs:2:23:
range start index 18446744073709551613 out of range for slice of length 8
```

the check depends on how you write the slice,`repro/slice_ub/start_*.zig`,returning only `.len`,no writes:

| code | Debug | ReleaseSafe |
|---|---|---|
| `buf[start..]` | panic: start index ... is larger than end index 8 | same |
| `buf[start .. start + 5]` | panic: integer overflow | same |
| `buf[start..][0..5]` | no panic,`.len = 5` | panic: index out of bounds: index 2,len 8 |

so the merged form has no `start <= len` check at all,whether it panics depends on the optimizer,with a write loop (the example above) it doesn't panic in either mode,and when it does,the message shows the wrapped `start + 5 = 2`
i didn't find an issue for this in the zig tracker


## 12. zig cc replaces musl functions with its own,slower and buggy

since 0.15 zig drops parts of musl C code and puts its own libzigc in their place ([commit 1f896c1](https://git.medv.io/zig/commit/1f896c1bf89aa0e3d2a0dce1f4cf6ba6ce5ae9ed.html),[#30872](https://codeberg.org/ziglang/zig/issues/30872)),the goal is to replace all of musl,wasi-libc and mingw ([osnews](https://www.osnews.com/story/144329/zig-replaces-third-party-c-code-with-zigs-own-code/))
so `zig cc -target x86_64-linux-musl` is not musl anymore

| func | glibc | musl | zig-musl | zig-musl / musl | zig-musl / glibc |
|---|---:|---:|---:|---:|---:|
| strlen_1048576 | 22269 | 100855 | 612686 | 6.1x | 27.5x |
| strcpy_1048576 | 52974 | 147125 | 1075738 | 7.3x | 20.3x |
| mempcpy_4096 | 47.65 | 97.92 | 1774.08 | 18.1x | 37.2x |
| explicit_bzero_1048576 | 33979 | 34174 | 239769 | 7.0x | 7.1x |
| calloc_1048576 | 34258 | 5444 | 361389 | 66.4x | 10.5x |
| hypot | 5.76 | 11.88 | 75.22 | 6.3x | 13.1x |
| strtod | 108.60 | 333.06 | 595.56 | 1.8x | 5.5x |
| strlen_rand | 7.26 | 21.77 | 93.33 | 4.3x | 12.9x |
| strcpy_rand | 11.39 | 31.61 | 157.57 | 5.0x | 13.8x |
| rss_freed_mb | 0.19 | 1.70 | 116.04 | memory never goes back | |

`_rand` is strings of 2-257 bytes at different addresses,closest to real code

why,you can see it right in the binary,`objdump -d bench_zigmusl`:

```
<compiler_rt.strlen>:
  mov    $0xffffffffffffffff,%rax
  cmpb   $0x0,0x1(%rdi,%rax,1)
  lea    0x1(%rax),%rax
  jne    <compiler_rt.strlen+0x10>
```

```
<c.string.mempcpy>:
  movzbl (%rsi,%rcx,1),%edi
  mov    %dil,(%rax,%rcx,1)
  add    $0x1,%rcx
  cmp    %rdx,%rcx
  jb     <c.string.mempcpy+0x10>
```

strlen,memcmp,bcmp,memrchr,mempcpy are a loop over one byte at a time
funny part,in `lib/c/string.zig` mempcpy is just `@memcpy`,but inside libc it turns into a byte loop,so memcpy_4096 is 96 ns and mempcpy_4096 is 1774 ns on the same bytes
explicit_bzero is `std.crypto.secureZero`,writes one byte at a time

bugs,found with a diff test `repro/libc_diff/t.c`,same C built with glibc,musl and zig cc:

- `tolower(EOF)` and `toupper(EOF)` return 255 instead of -1,the standard says EOF must come back as is,the loop `while ((c = tolower(getchar())) != EOF)` never ends on zig-musl
  the cause is in `lib/c/ctype.zig`: `std.ascii.toLower(@truncate(@as(c_uint, @bitCast(c))))`,the same @truncate from point 14
- `strtol` puts endptr in the wrong place on overflow:

```
glibc,musl: L 99999999999999999999999 b0 -> 9223372036854775807 end=23 errno=34
zig-musl:   L 99999999999999999999999 b0 -> 9223372036854775807 end=19 errno=34
```

  endptr must point past all the digits,zig stops at the 19th,a parser that keeps reading from endptr gets "9999" as the next token,same in base 16 and in strtoul
- `hypot` on 200k random doubles: error up to 1.68 ulp,glibc and musl up to 0.8 ulp,2.2x more wrongly rounded results (1263 vs 565),and 6x slower than musl on top of that
- `realloc(NULL, 0)` returns NULL,glibc and musl return a pointer,the standard allows both,but the behavior silently changed

to be fair: the worst case is 66x (calloc 1 MB vs musl) and 37x (mempcpy 4 KB vs glibc),not tens of thousands
and there are places where zig-musl is faster than musl: atoi,rand,strverscmp,qsort,multithreaded malloc

## 20. zig cc malloc never gives memory back,apps hit OOM

`zig cc -target x86_64-linux-musl` doesn't use musl malloc,`lib/c/malloc.zig` wraps `std.heap.SmpAllocator` (`BrkAllocator` if single threaded)
`SmpAllocator.free` for small blocks just pushes the block onto a free list of its size class:

```zig
    const class = sizeClassIndex(memory.len, alignment);
    if (class >= size_class_count) {
        @branchHint(.unlikely);
        return PageAllocator.unmap(@alignCast(memory));
    }
    ...
    node.* = t.frees[class];
    t.frees[class] = @intFromPtr(node);
```

so memory freed in one size class never goes back to the os and can't be reused by another size class,`rss_freed_mb` in the libc table is 116 MB for zig-musl vs 1.7 MB for musl

`repro/malloc_oom/phases.c`: 8 phases,each allocates 512 MB in blocks of one size (16,32,...,2048),touches them,frees all,run under `ulimit -v 1572864` (1.5 GB),live memory never goes above 512 MB:

```
== glibc,limit 1.5 GB
block   16: allocated and freed 512 MB,rss after free 1026 MB
block   32: allocated and freed 512 MB,rss after free 1026 MB
...
block 2048: allocated and freed 512 MB,rss after free 1026 MB
done
== musl,limit 1.5 GB
block   16: allocated and freed 512 MB,rss after free 44 MB
...
block 2048: allocated and freed 512 MB,rss after free 44 MB
done
== zigmusl,limit 1.5 GB
block   16: allocated and freed 512 MB,rss after free 1024 MB
block 32: malloc returned NULL after 191 MB,rss -1 MB
```

(`rss -1` is because even `fopen` of /proc failed,no memory left)
the same C code that works with glibc and musl dies on the second phase when built with zig cc
any long running C program whose allocation sizes change over time (caches,parsers,servers) grows until OOM

## 21. thread spawn is 5-9x slower

`std.Thread.spawn` + `join` in a loop,20k threads,`repro/thread_spawn/`,ReleaseFast,baseline x86-64:

| build | ns per spawn+join |
|---|---:|
| C pthread (glibc) | 15 700 |
| rust `std::thread::spawn` | 22 200 |
| zig default | 101 600 - 135 900 |
| zig,stack 2 MB | 100 800 - 102 300 |
| zig,`signal_stack_size = null` | 21 000 - 21 800 |
| zig,`signal_stack_size = null`,stack 2 MB | 20 700 - 21 700 |

the reason is the alternate signal stack,`std.options.signal_stack_size` is `1 << 18` by default and it lives in TLS,`lib/std/Thread.zig`:

```zig
    const global = struct {
        threadlocal var signal_stack: [size]u8 = undefined;
    };
```

so every thread's TLS block has 256 KB in it,and `std.os.linux.tls.prepareArea` clears the whole TLS area on every spawn:

```zig
    // Clear the area we're going to use, just to be safe.
    @memset(area, 0);
```

that's memset of 256 KB on a fresh `mmap`,which is already zero,64 page faults per thread for nothing
glibc and rust don't keep the signal stack in TLS,glibc caches and reuses thread stacks,zig does a new `mmap` + `mprotect` for every thread
with `signal_stack_size = null` zig is on the rust level,so the whole 5x is this one TLS array

also the default thread stack is `default_stack_size = 16 * 1024 * 1024`,16 MB per thread,glibc default is 8 MB (`ulimit -s`),rust is 2 MB
it doesn't change the speed here because pages are mapped lazily,but it's 16 MB of address space per thread

## 9. zig cc overrides symbols

this follows straight from point 12,`nm bench_zigmusl` shows `compiler_rt.strlen`,`compiler_rt.memcmp`,`c.string.mempcpy`,`c.malloc.calloc`,`c.math.hypot`,`c.ctype.tolower`,so this is zig code,not musl
you build a C project with zig cc and get a different libc with different bugs,there is no flag to turn it off,so cross builds go through nix and real musl now

## 1. every version breaks the api

`repro/api_break/`: 12 short snippets for the most basic things,all build on 0.15.2,on 0.17.1 10 of 12 break:

```
s_args.zig      'process' has no member named 'args'
s_env.zig       'posix' has no member named 'getenv'
s_file.zig      'fs' has no member named 'cwd'
s_gpa.zig       'heap' has no member named 'GeneralPurposeAllocator'
s_mutex.zig     'Thread' has no member named 'Mutex'
s_net.zig       'std' has no member named 'net'
s_sleep.zig     'Thread' has no member named 'sleep'
s_stdout.zig    'fs' has no member named 'File'
s_timer.zig     'time' has no member named 'Timer'
s_time.zig      'time' has no member named 'nanoTimestamp'
```

that's stdout,files,args,env,time,mutex,allocator,network,so any program bigger than hello world
and the other way: `zig_bench.zig` from [benchlibc](https://github.com/NikoMalik/benchlibc) is written for 0.17.1 and fails on 0.15.2 already at `main`: `'process' has no member named 'Init'`
every dependency has to move to the same zig version at the same time or the project doesn't build,in rust editions and crates from different years build together

## 11. binary size regressions

`repro/size/hello.zig`,one `std.debug.print`,`-fstrip -target x86_64-linux`:

| mode | 0.15.2 | 0.17.1 | growth |
|---|---:|---:|---:|
| ReleaseFast | 14 696 | 220 984 | 15.0x |
| ReleaseSmall | 9 968 | 134 896 | 13.5x |
| ReleaseSafe | 27 608 | 299 096 | 10.8x |

hello world grew 10-15x in two minor versions,ReleaseSmall too
known open issue with the regression label: [codeberg #31421](https://codeberg.org/ziglang/zig/issues/31421),empty `main` 4.9K -> 101K from 0.15.2 to 0.16,"Still a thing in 0.17",same thing happened before in [#20711](https://github.com/ziglang/zig/issues/20711) (4.6K -> 13K by 0.13.0),perf regression [#17768](https://github.com/ziglang/zig/issues/17768) stayed open 2.5 years,see "proof from existing issues" below

## 17. noalias

in rust `&mut T` is always unique,the compiler gives llvm `noalias` by itself,in zig you write `noalias` by hand on every param,and pointers and slices may overlap by default
`repro/noalias/`,same code,`-O ReleaseFast` and `-C opt-level=3`:

```zig
export fn twice(a: *u32, b: *const u32) void {
    a.* += b.*;
    a.* += b.*;
}
```

zig:
```
mov  eax, dword ptr [rsi]
add  eax, dword ptr [rdi]
mov  dword ptr [rdi], eax
add  eax, dword ptr [rsi]
mov  dword ptr [rdi], eax
```

rust:
```
movl  (%rsi), %eax
addl  %eax, %eax
addl  %eax, (%rdi)
```

zig reads `b` twice and writes `a` twice,because `a` may be `b`
the loop `a[i] += b[0]` rust vectorizes into `paddd` 4 elements at a time,zig unrolls into 8 scalar `add` and no simd

## 15. ReleaseSafe is slower than rust release

`repro/safe_bench/`: the same algorithms written by hand in zig (`bench.zig`) and rust (`src/main.rs`),index loops,no std helpers,so the only difference is the language and its checks
zig with `-mcpu=baseline -lc` and `std.heap.c_allocator`,rust in `--release`,so both use the same glibc malloc and the same baseline x86-64,inputs are hidden from the optimizer in both (`black_box` in rust,empty `asm volatile` in zig),median of 3 runs,ns per call

| func | zig ReleaseFast | zig ReleaseSafe | zig safe/fast | rust release | rust + overflow-checks | zig safe / rust release |
|---|---:|---:|---:|---:|---:|---:|
| find_byte_4096 | 2520.85 | 2547.68 | 1.01x | 2543.01 | 2508.75 | 1.00x |
| histogram_4096 | 1859.85 | 2711.49 | 1.46x | 2781.98 | 2870.05 | 0.97x |
| heapsort_4096 | 272856.14 | 328716.62 | 1.20x | 321682.26 | 325227.31 | 1.02x |
| matmul_64 | 230701.02 | 389749.26 | 1.69x | 315777.95 | 390431.08 | 1.23x |
| sieve_65536 | 189643.99 | 189191.22 | 1.00x | 188610.31 | 196874.16 | 1.00x |
| alloc_16384 | 38.59 | 250.38 | 6.49x | 27.22 | 26.77 | 9.20x |
| alloc_1048576 | 35.98 | 37967.69 | 1055.24x | 28.20 | 27.78 | 1346.37x |

what this shows:

- zig ReleaseSafe is never faster than rust release,on matmul it's 1.23x slower,on allocations 9x and 1346x slower
- zig ReleaseSafe checks both bounds and integer overflow,rust release checks only bounds and wraps on overflow,that's why zig safe matmul (389 750) is the same as rust with `overflow-checks = true` (390 431),and rust release is 1.23x faster
- zig ReleaseFast beats rust release on histogram,heapsort,matmul because it has no bounds checks at all,so you get zig speed only by turning every check off
- in rust you can keep bounds checks and still choose per place: iterators,`chunks_exact`,`get_unchecked` in an `unsafe` block,in zig it's one switch for the whole build or `@setRuntimeSafety(false)` per scope

allocations are the worst part: `std.mem.Allocator.alloc` does `@memset(byte_ptr[0..byte_count], undefined)` and `free` does `@memset(bytes, undefined)`,in safe modes that writes `0xaa` over the whole block twice,and for big blocks glibc gives fresh mmap pages,so every page gets faulted in just to be filled with garbage,the cost grows with the size
in the [benchlibc](https://github.com/NikoMalik/benchlibc) table it's the same with `smp_allocator`: malloc_1048576 1397 ns Fast vs 352998 ns Safe
any code that allocates buffers (network,parsing,io) pays this in ReleaseSafe,so people build ReleaseFast and lose all checks

note: parse_u64,itoa and alloc_64 are left out of the table,they take 10-35 ns and the difference there is the bench loop itself
an empty `noop` function costs 10.4 ns in the zig loop and 2.1 ns in the rust loop,`parseU64` compiles to the same instructions in both,and in ReleaseFast zig removes the allocator vtable,`allocFree` is a direct `call malloc@plt` + `call free@plt`,same glibc as rust
minus the loop cost,malloc+free is the same in both: alloc_64 9.7 vs 11.4 ns,alloc_16384 26.8 vs 25.9 ns,alloc_1048576 24.9 vs 26.5 ns,so the 9x and 1346x in ReleaseSafe are the `0xaa` memset,not the call
the first version of this bench passed zig the inputs as comptime tuple fields,llvm specialized `findByte` for the known length 4096 and unrolled it,which made zig look 2x faster than rust,fixed by passing runtime values

## 22. every allocation goes through a vtable and gets filled twice in ReleaseSafe

short version: the indirect call itself is cheap (0.7 ns on malloc 64 bytes,1-2.5 ns on a bump allocator),the real cost is the two 0xaa fills in ReleaseSafe (+9 ns at 64 bytes,+427 ns at 16 KB) and in 0.17.1 the atomics inside `ArenaAllocator` (+21 ns),the vtable matters because it stops llvm from removing the fill before `free` and from inlining cheap allocators

in zig an allocator is `std.mem.Allocator`,a pointer plus a vtable,and that's what you pass to every function and store in every struct,so `alloc` and `free` are indirect calls
in rust the default is generic: collections take `A: Allocator`,the code is compiled for each allocator with direct calls,a vtable only appears if you write `dyn Allocator` yourself
on my app the zig vtable path was 3-4% of the whole time

`repro/alloc_vtable/`: alloc+free in a loop,both sides call the same glibc `malloc`/`free`,inputs hidden through a register in both,so an empty call costs 1.2-1.4 ns in both loops,best of 3,ns per alloc+free
rust uses `allocator-api2` 0.2.22,the same trait as `std::alloc::Allocator`,which is still unstable on rustc 1.91.1 (`error[E0658]: use of unstable library feature allocator_api`)

| | 64 bytes | 16384 bytes |
|---|---:|---:|
| rust,generic `A: Allocator` over malloc | 8.70 | 25.08 |
| rust,`&dyn Allocator` over malloc | 10.45 | 27.24 |
| rust,`Global` (`__rust_alloc`) | 11.33 | 28.30 |
| zig ReleaseFast,`c_allocator` | 9.37 | 27.98 |
| zig ReleaseSafe,`c_allocator` | 18.67 | 455.53 |
| zig ReleaseFast,`smp_allocator` | 26.15 | 27.26 |
| zig ReleaseSafe,`smp_allocator` | 42.10 | 457.52 |

zig rows pass the allocator as a runtime `std.mem.Allocator`,like a real app does

what it shows:

- in rust you get the generic direct path without doing anything,in zig the real app always has a runtime `Allocator`,so the vtable path is the only path
- zig ReleaseSafe vs rust generic: 18.67 vs 8.70 ns (2.1x) at 64 bytes,455.53 vs 25.08 ns (18x) at 16 KB
- the asm shows why ReleaseSafe is so slow: `alloc` and `free` both do `@memset(..., undefined)`,and through the vtable llvm can't see that the block is freed right after,so there are two `compiler_rt.fastMemset` calls per alloc+free:

```
call   QWORD PTR [r12]
call   compiler_rt.fastMemset
call   compiler_rt.fastMemset
call   QWORD PTR [r12+0x18]
```

- why the memsets are there at all: zig can't check at compile time that you don't read memory you never wrote or memory you already freed,so in Debug and ReleaseSafe it fills the block with 0xaa on alloc and again on free,a read of uninitialized or freed memory then shows up as `0xaaaa...` instead of old data,it's a runtime trace instead of a compile time guarantee and every alloc+free pays for it
- the one before `rawFree` can't be removed even when the allocator never reads it,the call goes through the vtable and llvm has to assume the callee may read those bytes,for 16 KB that's 455.53 ns in ReleaseSafe vs 27.98 ns in ReleaseFast (table above)
- rust has nothing like that in any mode: `Vec::with_capacity` has len 0 and you can only read what you pushed,uninitialized memory is a separate type (`MaybeUninit`) readable only through `unsafe`,and use after free doesn't compile because of the borrow checker,bugs inside `unsafe` are found with miri or ASan,not by filling memory in every build
- `smp_allocator` itself is ~2.8x slower than glibc malloc on 64 byte blocks in ReleaseFast (26.15 vs 9.37 ns)
- to be fair on the rust side: plain `Box`/`Vec` go through `Global`/`__rust_alloc`,which is ~2.6 ns slower than calling malloc directly,still 1.6x-16x faster than zig ReleaseSafe

### arenas

`repro/arena/`,1000 allocations per round then reset,20k rounds,ns per allocation,best of 3,zig `ArenaAllocator` and `FixedBufferAllocator` vs rust `bumpalo`:

| | zig ReleaseFast | zig ReleaseSafe | rust release | rust + overflow checks |
|---|---:|---:|---:|---:|
| `ArenaAllocator` through `std.mem.Allocator`,64 byte nodes | 25.73 | 29.25 | | |
| `ArenaAllocator`,slices of 4..16 u32 | 24.66 | 29.44 | | |
| `FixedBufferAllocator` through vtable,64 byte nodes | 6.53 | 7.94 | | |
| `FixedBufferAllocator` through vtable,slices | 7.09 | 12.90 | | |
| `FixedBufferAllocator` inlined,64 byte nodes | 5.40 | 5.50 | | |
| `FixedBufferAllocator` inlined,slices | 6.02 | 10.46 | | |
| `bumpalo`,64 byte nodes | | | 4.92 | 5.10 |
| `bumpalo`,slices | | | 5.53 | 5.70 |

- the vtable itself costs 1-2.5 ns per allocation on a bump allocator (fba through vtable vs inlined),that's 20-45%
- the big one is `ArenaAllocator` itself: in 0.17.1 it's threadsafe and does `@atomicRmw` (`lock xadd`) plus sometimes `cmpxchg` on every allocation,even when one thread uses it,5x slower than bumpalo
- it's a regression: the same bench on 0.15.2 ReleaseSafe gives 11.30 and 16.73 ns for the arena rows
- slices in ReleaseSafe are slower even inlined,`Allocator.alloc` fills the memory with 0xaa first
- rust drop costs nothing here: whether a type needs drop is known at compile time,`Node` has no `Drop` so no code is generated,and bumpalo never runs destructors for what it allocates,it just resets the pointer
- `&Bump` is a concrete type,so every call is direct and inlined,with `allocator_api` collections (`Vec::new_in(&bump)`) it's generic and inlined too,an indirect call only appears with `dyn Allocator` which you write yourself

## 18. debug builds

since 0.15 debug on x86_64 linux uses zig's own backend instead of llvm by default ([0.15.1 release notes](https://ziglang.org/download/0.15.1/release-notes.html),[ziggit](https://ziggit.dev/t/self-hosted-x86-backend-is-now-default-in-debug-mode/10447?page=2))
so you get two different compilers: one builds debug,another builds release,a codegen bug in one is not visible in the other,with `-fllvm` debug is slow again
also people report lldb doesn't stop on breakpoints with this backend ([ziggit](https://ziggit.dev/t/codelldb-doesnt-stop-at-breakpoints-with-zig-0-15-master/11122))

build time,clean local cache,global cache warm:

| file | Debug self-hosted | Debug `-fllvm` | ReleaseSafe |
|---|---:|---:|---:|
| repro/debug_backend/ops2.zig | 0.37 s | 2.87 s | 17.2 s |
| [benchlibc](https://github.com/NikoMalik/benchlibc) zig_bench.zig | 0.44 s | 3.30 s | 19.3 s |

so the moment you need llvm in debug,builds get 7-8x slower

### compile time vs rust,same code,same llvm

`repro/safe_bench/`,the same ~200 lines in `bench.zig` and `src/main.rs`,clean project cache,zig global cache (compiler_rt,libc) warm,rust std is prebuilt anyway,median of 3,seconds:

| mode | zig | rust | zig / rust |
|---|---:|---:|---:|
| debug through llvm,with debug info (`-O Debug -fllvm` vs `cargo build`) | 3.12 | 0.17 | 18x |
| release,no debug info (`-O ReleaseSafe -fstrip` vs `cargo build --release`) | 4.20 | 0.27 | 16x |
| release,with debug info (`-O ReleaseSafe` vs `--release` + `debug = true`) | 15.42 | 0.31 | 50x |
| zig debug,self-hosted backend | 0.37 | | |

rebuild after changing one constant,debug through llvm,both with debug info:

| mode | zig | rust | zig / rust |
|---|---:|---:|---:|
| debug through llvm | 3.08 | 0.09 | 33x |
| zig debug,self-hosted | 0.37 | | |

is it fair:

- debug info is matched: zig ReleaseSafe writes debug info by default and rust release doesn't,so release is compared both ways,my first version compared zig with debug info to rust without and showed 58x,the fair numbers are 16x and 50x
- clean build: both caches wiped,no incremental on either side,the only difference is that rust std is precompiled and zig compiles the parts of std you use with your code,but zig pays that on every build
- `codegen-units` doesn't matter on a crate this small: rust release is 0.27 s with 1 and 0.28 s with 16
- rebuild: rust debug uses incremental by default,zig with llvm has no incremental at all:

```
$ zig build-exe -O Debug -fllvm -fincremental ...
error(compilation): TODO implement saving linker state for lld
```

  same with ReleaseSafe,the self-hosted backend with `-fincremental` from the command line also rebuilt everything (0.44 s),real incremental there only works under `zig build --watch` and only without llvm,a zig rebuild costs the same as a clean build

why zig is slow with llvm:

- one module,one core: the linker gets one object for all zig code (`bench_zcu.o`) plus `libcompiler_rt.a`,llvm runs on it on one core,`/usr/bin/time` shows 99-101% cpu on a 12 core machine,there is no `codegen-units`,`-j` only limits side jobs like building libc and compiler_rt
- rust with `codegen-units = 1` is also one module on one core,but per crate: its module for this code is 251 KB of IR with 27 functions,std is a separate precompiled crate,zig's module is 22 MB of IR with 436 functions (3.9 MB and 263 functions with `-fstrip`),because all of the std that gets pulled in is compiled and optimized again every build
- 152 of those 263 functions are `Io.Threaded`,the whole io runtime gets pulled in for one `std.debug.print`,the same thing as the binary size issue [codeberg #31421](https://codeberg.org/ziglang/zig/issues/31421)
- ThinLTO: `exe.lto = .thin` in build.zig (or `-flto=thin`) is accepted,but `.thin` and `.full` give a byte-identical binary (same md5) and the same time (18.2 vs 18.3 s,vs 15.4 s without lto),there is only one zig module,so there is nothing for ThinLTO to split

### code that uses llvm doesn't build in default debug

zig has no simd intrinsics (point 8),so for `pshufb` you call the llvm intrinsic yourself,`repro/llvm_intrinsic/pshufb.zig`:

```zig
extern fn @"llvm.x86.ssse3.pshuf.b.128"(a: V, b: V) V;
```

```
== -O Debug
error: undefined symbol: llvm.x86.ssse3.pshuf.b.128
    note: referenced by pshufb.o:pshufb.main
== -O Debug -fllvm
{ 25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10 }
== -O ReleaseSafe
{ 25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10 }
```

so any project with such code has to build debug with `-fllvm`,3 s instead of 0.37 s on 200 lines,18x slower than rust debug
and the code without llvm calls that does build on the fast backend can hit the miscompiles below,so a bug either shows up only in debug or gets lost and only shows on the llvm build

debug info from the self-hosted backend is broken,`llvm-dwarfdump --verify` on the debug build of `slice.zig`:

```
self-hosted: error: DIE with tag DW_TAG_imported_declaration has DW_AT_abstract_origin that points to DIE with incompatible tag DW_TAG_constant
-fllvm:      No errors.
```

on an object with the simd functions below it's 135 such errors,objdump prints `Bogus end-of-siblings marker` on it,llvm build is clean
that's the kind of thing that breaks breakpoints and variable view in a debugger

the code is also much bigger,same functions from `repro/simd/simd.zig` in Debug:

| func | self-hosted | llvm |
|---|---:|---:|
| sad | 1229 bytes | 233 bytes |
| maddubs | 1448 bytes | 291 bytes |

the `Bogus end-of-siblings marker` problem is a known open issue since Feb 2025: [#22949 Invalid Debug Info For Self-Hosted Backend on Linux x86_64](https://github.com/ziglang/zig/issues/22949),still there in 0.17.1

### wrong code in the default debug build,0.17.1

`repro/debug_backend/opt_error_eq.zig`,comparing two optional errors:

```zig
const E = error{ A, B };

fn eq(a: ?E, b: ?E) bool {
    return a == b;
}
```

```
== Debug (default,self-hosted)
?E    null==null false A==A false A==B false A==null false
?any  null==null false A==A false A==null false
== Debug -fllvm
?E    null==null true A==A true A==B false A==null false
?any  null==null true A==A true A==null false
```

`null == null` is false and `error.A == error.A` is false,in a plain `zig build` debug build on the current release
any code like `if (last_err == err)` or a test with `expectEqual` on an optional error silently takes the wrong branch in debug and the right one in release
first reported outside the zig tracker in [cocuyo#62](https://github.com/c4milo/cocuyo/issues/62) for 0.16.0,the author checked 0.17.0 and 0.17.1 and says there was no matching zig issue

### other self-hosted backend miscompiles in the zig tracker

| issue | version | what goes wrong | status |
|---|---|---|---|
| [#22790](https://github.com/ziglang/zig/issues/22790) | master,regression from 0.13.0 | river compositor miscompiled,keyboard input doesn't reach clients | closed Mar 2025 |
| [#25174](https://github.com/ziglang/zig/issues/25174) | 0.16.0-dev | `@min` on `@Vector(16, u16)` gives a wrong lane,passes with `-fllvm` | closed Sep 2025 |
| [codeberg #36772](https://codeberg.org/ziglang/zig/issues/36772) | 0.17.0-dev | packed struct reads garbage bits,`switch on corrupt value` panic | open |
| [codeberg #36819](https://codeberg.org/ziglang/zig/issues/36819) | 0.17.0-dev,also 0.16 | segfault from nested loops + payload capture + C call | closed Sep 2026 |
| [ziggit: chasing #31133](https://ziggit.dev/t/chasing-a-miscompilation-31133/14934) | 0.16.0 | nested loops print 145 instead of 1045,loop variable register overwritten | forum thread |

all of them pass with llvm,so the bug only exists in the debug build,exactly the build you use to find bugs

my own diff tests `repro/debug_backend/ops.zig` and `ops2.zig` (u128/u256/i200 math,int<->float with f16/f80/f128,odd vectors,packed struct,`@select`,`@mulAdd`) gave the same results on both backends,so plain arithmetic is fine now,the bugs are in control flow,optionals and packed types

## 14. number conversions

zig std itself trips on this,see tolower above: `@truncate` silently cuts -1 to 255 and breaks EOF
in zig `@intCast` in ReleaseFast is UB with no check,`@truncate` cuts silently,and nobody writes `std.math.cast` on every step
to be fair: in rust `as` also cuts silently,the difference is `TryFrom`/`try_into()` in the language and clippy `cast_possible_truncation`,`cast_sign_loss`,`cast_possible_wrap` that find every such place

## 16. swallowed errors

zig also doesn't let you just ignore an error union,`foo();` without `try` doesn't compile
the real difference: an error in zig is only a name with no data,context is lost,and `catch {}` and `catch unreachable` are one line,in rust `#[must_use]` on Result and clippy `let_underscore_must_use`,`unwrap_used`,`expect_used` catch all these places

## 5,7,8. tooling and simd

rust has things zig doesn't have at all: miri (catches UB and aliasing in unsafe),loom and shuttle (try all thread orderings),verus and kani (proofs),cargo-fuzz,asan/tsan/msan through `-Zsanitizer`,clippy
runtime simd: `is_x86_feature_detected!` plus `#[target_feature(enable = "avx2")]` on a function,one binary runs on any x86-64 and picks the path itself,in zig `@Vector` is fixed by `-mcpu` at build time,for dispatch you build several objects or go into asm

zig has no intrinsics at all,only `@Vector` and hoping llvm guesses the instruction you want
`repro/simd/`,three common simd building blocks,zig with vectors vs rust with intrinsics,`ReleaseFast` and `opt-level=3`,instructions in the function body:

| func | what it is | zig baseline | zig `-mcpu=x86_64_v3` | rust |
|---|---|---:|---:|---:|
| lookup | 16 byte table lookup,`pshufb` | 64 | 64 | 5 |
| maddubs | u8*i8 pairwise add,`pmaddubsw` | 24 | 6 | 4 |
| sad | sum of abs diffs,`psadbw` | 6 | 5 | 6 |

lookup is the base of simd utf-8 validation,hex/base64 decode,byte classification
in zig you can't even write it with vectors,`repro/simd/runtime_index.zig`:

```
simd/runtime_index.zig:7:38: error: vector index not comptime known
    inline for (0..16) |k| r[k] = t[i[k]];
                                    ~^~~
```

`@shuffle` wants a comptime mask too,so the only way is going through an array,and then even with avx2 on you get 16 scalar loads and stores:

```
movzx  eax, byte ptr [rsi]
and    eax, 15
movzx  eax, byte ptr [rdi + rax]
mov    byte ptr [rdx], al
... x16
```

rust:

```
movdqu  (%rdi), %xmm0
movdqu  (%rsi), %xmm1
pand    .LCPI0_0(%rip), %xmm1
pshufb  %xmm1, %xmm0
movdqu  %xmm0, (%rdx)
```

maddubs in zig baseline is 24 instructions of unpack/shift/pack,rust gets `pmaddubsw` via `#[target_feature(enable = "ssse3")]` on that one function only,the rest of the binary stays baseline
to be fair: sad came out fine,llvm recognized `@max - @min` and emitted `psadbw` itself,but you only find out by reading asm every time

## 23. dangling pointers compile and run silently

`repro/dangling/stack.zig`,returns a slice to a local buffer:

```zig
fn name(id: u8) []const u8 {
    var buf: [16]u8 = undefined;
    return std.fmt.bufPrint(&buf, "conn-{d}", .{id}) catch unreachable;
}
```

```
Debug:       name = ������
ReleaseSafe: name = conn-7
```

no compile error,no panic,in ReleaseSafe it even prints the right thing by luck,the same in rust:

```
error[E0515]: cannot return reference to local variable `s`
```

`repro/dangling/list.zig`,a pointer into an ArrayList kept across append,the classic connection list bug:

```zig
const first = &conns.items[0];
for (0..1000) |i| try conns.append(gpa, .{ .fd = @intCast(i + 4), .open = true });
first.open = false;
```

```
Debug:       conns[0].open = true
ReleaseSafe: conns[0].open = true
```

the write went into the old freed buffer and got lost,rust:

```
error[E0499]: cannot borrow `conns` as mutable more than once at a time
```

zig only catches the most direct form (`return &local`),[#25286](https://github.com/ziglang/zig/pull/25286) tried to add basic escape detection and was closed,[#25313](https://github.com/ziglang/zig/issues/25313) proposes to make such returns `undefined` instead of an error

## 24. assigning a struct literal that reads the same variable gives wrong values

`repro/aliasing/swap.zig`,same result in Debug,ReleaseSafe and ReleaseFast:

```zig
p = .{ .a = p.b, .b = p.a };
arr = .{ arr[1], arr[0] };
r = .{ .lo = r.hi, .hi = r.hi + (r.hi - r.lo) };
```

```
struct swap: a=2 b=2,expected a=2 b=1
array swap: 2 2,expected 2 1
window shift: lo=20 hi=20,expected lo=20 hi=30
```

rust on the same code prints the expected values
the literal writes field by field straight into `p` (result location),so the second field reads the already overwritten first one,no warning and no safety check
[#12064](https://github.com/ziglang/zig/issues/12064) "Design flaw: Swapping struct fields yields unexpected value",open since 2022,the same thing with tagged unions was a miscompile that panicked or silently reinterpreted the payload ([codeberg #31838](https://codeberg.org/ziglang/zig/issues/31838),fixed in 2026)

## 25. functions nobody calls are not checked

`repro/lazy/unused.zig`:

```zig
fn closeAll(conns: []i32) void {
    for (conns) |c| std.posix.close(c);
    const total: u32 = "not a number";
    std.debug.print("closed {d}\n", .{total + conns.len});
}

pub fn parse(s: []const u8) u32 {
    return std.fmt.parseInt(u32, s, 10);
}
```

builds and runs in Debug and ReleaseSafe,`zig build-lib` and `zig test` pass too,even the `pub` one with a missing `try`,rust on the same code:

```
error[E0308]: mismatched types
error[E0308]: mismatched types
error[E0277]: cannot add `usize` to `u32`
error[E0308]: mismatched types
```

so a library can carry broken code for versions until somebody calls that function,this is also why point 1 hurts so much,after an api break you only find the broken places one call at a time
[#2529](https://github.com/ziglang/zig/issues/2529) "remove lazy analysis" was closed in favor of [#3028](https://github.com/ziglang/zig/issues/3028) "multibuilds",open since 2019,the workaround is `std.testing.refAllDecls` in tests,also [ziggit thread](https://ziggit.dev/t/lazy-compilation-causing-no-compile-errors-within-unused-functions-is-a-headache/11821)

## 26. no ASan for zig code,no Send/Sync

`zig build-exe -fsanitize-address` -> `error: unrecognized parameter`,the only sanitizers are `-fsanitize-c` (C code) and `-fsanitize-thread`,for memory bugs in zig code there's only DebugAllocator,which loses double free and use after free once there are live neighbors (see 4,6 below) and doesn't see the stack cases from 23 at all

`repro/race/race.zig`,4 threads increment a field of a shared struct:

```
Debug:       requests = 1720256,expected 4000000
ReleaseSafe: requests = 1495952,expected 4000000
```

compiles without a word,TSan does catch it at runtime (`-fsanitize-thread -lc`),rust rejects it at compile time:

```
error[E0499]: cannot borrow `stats` as mutable more than once at a time
```

## 27. packed struct bugs

`repro/packed/field_bytes.zig`,a pointer to a byte aligned field of a packed struct:

```zig
const Msg = packed struct { f0: u8, f1: u16, f2: u16, f3: u8 };
const m: Msg = .{ .f0 = 0x30, .f1 = 0, .f2 = 0, .f3 = 0 };
std.mem.asBytes(&m.f1)
```

```
0.15.2 ReleaseSafe:       f0=30 f1=0000 f2=0000 f3=00
0.17.1 Debug:             f0=30 f1=3000 f2=3000 f3=30
0.17.1 Debug -fllvm:      f0=30 f1=3000 f2=3000 f3=30
0.17.1 ReleaseSafe:       f0=30 f1=3000 f2=3000 f3=30
```

f1,f2,f3 are zero,but reading them through a pointer gives the byte of f0,in every mode and on both backends,0.15.2 was correct,so it's a regression,[codeberg #35298](https://codeberg.org/ziglang/zig/issues/35298) open since 0.16.0

`repro/packed/enum_switch.zig`,a packed struct with a `u1` enum inside,built by an `inline fn` and switched on:

```
Debug:        panic: switch on corrupt value
Debug -fllvm: red
ReleaseSafe:  red
```

the default debug backend corrupts the value,[codeberg #36772](https://codeberg.org/ziglang/zig/issues/36772) open,labeled miscompilation
older ones of the same kind: [#19981](https://github.com/ziglang/zig/issues/19981) packed struct(u2) printed one value and read another (regression in 0.13),[codeberg #30233](https://codeberg.org/ziglang/zig/issues/30233) a `@Vector(7, u5)` inside a packed struct returned values like 160 (regression in 0.16,fixed)

to be fair: `repro/packed/packed.zig` fuzzes plain field writes,`+%=`,bit pointers,signed fields,`[N]u2`,`@Vector(16, u2)` and `?u2` 200k times against manual bit math,0 fails on all backends,so the simple cases work,the bugs are in combinations (pointers to fields,inline,switch on packed)

## 28. translate-c gives up on bitfields and atomics

`repro/translate_c/structs.h` and `cascade.h` through `zig translate-c -lc`:

| C | zig 0.17.1 |
|---|---|
| bitfields `uint16_t fin : 1, syn : 1, ...` | `opaque {}` |
| mixed bitfields `unsigned a : 3; int b : 5; ...` | `opaque {}` |
| `_Atomic int refs` | `opaque {}` |
| libc `struct iphdr`,`struct tcphdr` (glibc on the host,musl inside nix) | `opaque {}` |
| struct that has a bitfield struct as a field | `opaque {}`,"struct demoted to opaque type - has opaque field" |
| `struct conn conns[16]` of such a struct | `error: array of opaque type 'cascade.struct_conn' not allowed` |
| `struct tcp_flags get_flags(int)` | `extern fn get_flags(fd: c_int) struct_tcp_flags`,returns an opaque by value,can't be called |
| flexible array,anonymous union,packed,alignas | ok |
| simple function-like macros (`FLAG`,`MAX`,`ARR_LEN`) | ok,`inline fn` with `anytype` |

bitfields are everywhere in system and network headers,one bitfield deep inside makes the whole chain of structs unusable,you have to rewrite the struct by hand as a `packed struct` and hope the layout matches the C compiler

to be fair: rust bindgen doesn't translate function-like macros at all,only constants,zig is better there,bindgen does handle bitfields with generated getters and setters,but i didn't run bindgen here

## from existing issues

reports by other people that back the points,grouped by number,every link was opened and checked,status as of 2026-12-03

### 1. api breaks

- 0.15 "writergate": all old `std.io` readers and writers deprecated,`std.ArrayList` switched to unmanaged,`std.fifo` deleted ([devclass](https://www.devclass.com/development/2025/07/07/zig-lead-makes-extremely-breaking-change-to-stdio-ahead-of-async-and-awaits-return/1628802),[ziggit: writergate migration experience](https://ziggit.dev/t/writergate-migration-experience/12095))
- 0.16 "I/O as an interface": every io function now needs an `Io` instance,`std.fs` moved to `std.Io.Dir`/`std.Io.File`,`main` gets `process.Init` ([0.16.0 release notes](https://ziglang.org/download/0.16.0/release-notes.html))
- that's two full rewrites of io in two minor versions,on top of what `repro/api_break/` shows

### 7,8. simd and runtime dispatch

- [#1018 Proposal: Function multi-versioning](https://github.com/ziglang/zig/issues/1018),open since May 2018,accepted but not done after 8 years,this is exactly "compile a function for avx2 and pick it at runtime",what rust has with `#[target_feature]`
- [codeberg #37600 Meta-Proposal: My vision for and problems with SIMD in Zig](https://codeberg.org/ziglang/zig/issues/37600),open,Nov 2026,lists missing intrinsics,no runtime shuffle (`vpshufb`,`tbl`),llvm not folding chained shuffles,missing masked/gather/scatter builtins and multi-target compilation,the same things as in my simd section

### 9. zig cc overrides symbols

- [#19089 static zig libraries are exporting getauxval which is overriding libc symbol](https://github.com/ziglang/zig/issues/19089),0.12.0-dev,zig's own `getauxval` replaced libc's,returned 0 and startup panicked,closed Jul 2024
- [roc#12876 Update Zig to 0.17.1](https://github.com/roc-lang/roc/pull/12876),Nov 2026: in 0.17.1 `strcmp`,`memcpy`,`memset`,`strlen` moved out of `libc.a` into `libzigc.a`/`libcompiler_rt.a`,a rebuilt `libc.a` alone fails with `undefined symbol: strcmp`

### 11. regressions in size and speed

- [codeberg #31421 unused std.Io functions are not optimized out leading to executable bloat](https://codeberg.org/ziglang/zig/issues/31421),open,labels regression + optimization: empty `main` ReleaseSmall stripped 4.9K on 0.15.2 -> 101K on 0.16.0-dev (21x),Windows hello world 11.7 kB -> 365 kB,a comment from Oct 2026 says "Still a thing in 0.17",matches my 14.7K -> 221K
- [#20711 HelloWorld binary size increased a lot in recent Zig versions](https://github.com/ziglang/zig/issues/20711),2024,ReleaseSmall hello world 4.6K (0.9.1) -> 13K (0.13.0),closed in 0.14,then it came back in 0.16
- [#17768 20%+ regression in ReleaseFast performance since 0.11.0](https://github.com/ziglang/zig/issues/17768),opened Oct 2023,closed Jun 2026,a perf regression that stayed open for 2.5 years

### 12. replaced libc is slower and buggy

- [dionysus#196 Release builds link libc for size: memcpy and memset are 12-32x slower than glibc](https://github.com/heavycircle/dionysus/issues/196),0.17.1,Nov 2026: 4 KiB memcpy 1865 ns with `zig cc -static -Oz` vs 61 ns gcc+glibc,4 KiB strlen 1076-1207 ns at any -O vs 39 ns gcc,strlen/strcmp/memchr/strstr 7-25x slower than glibc on 1 KiB,same picture as my table
- [special-circumstances#1598 Zig 0.16 libc strnlen/memchr/memccpy read past the buffer and segfault at a page boundary](https://github.com/ctoforaday/special-circumstances/issues/1598),Oct 2026: zig's libc `memchr` read 16 bytes past the buffer and crashed `sscanf` 1 time in 40,upstream ziglang/zig#36844,0.17.0 "fixed" it by making strnlen and memchr byte at a time,which is why they are so slow now,`memccpy` still vectorized
- [roc#12876](https://github.com/roc-lang/roc/pull/12876),0.17.1: llvm turned compiler-rt's `memcpyFast` copy loop back into a call to `memcpy`,so memcpy called itself,depth len/16,a 3 MB copy overflowed an 8 MB stack,fixed on their side with `.no_builtin = true`

### 13. broken releases

- 0.15.0 was retracted,the 0.15.1 announcement says only "(0.15.0 was retracted)" with no reason ([ziggit](https://ziggit.dev/t/zig-0-15-1-released/11583))
- the libc overread above shipped in the 0.16.0 release,the memcpy recursion in 0.17.1

### 16. errors without context

- [#2647 Allow returning a value with an error](https://github.com/ziglang/zig/issues/2647),2019-2024,closed as not planned: "Error codes are for control flow.",so an error can't say where or why,you need a separate diagnostics out-param everywhere

### 18. self-hosted backend miscompiles and debug issues

| issue | version | what goes wrong | status |
|---|---|---|---|
| [cocuyo#62](https://github.com/c4milo/cocuyo/issues/62) | 0.16.0,0.17.x | `==` on two `?E` wrong,reproduced here on 0.17.1 (`repro/debug_backend/opt_error_eq.zig`) | open,no zig issue |
| [codeberg #36772](https://codeberg.org/ziglang/zig/issues/36772) | 0.17.0-dev | packed struct reads garbage bits,`switch on corrupt value` | open |
| [codeberg #36819](https://codeberg.org/ziglang/zig/issues/36819) | 0.17.0-dev,0.16 | segfault from nested loops + payload capture + C call | closed Sep 2026 |
| [ziggit: chasing #31133](https://ziggit.dev/t/chasing-a-miscompilation-31133/14934) | 0.16.0 | nested loops print 145 instead of 1045 | forum thread |
| [#25174](https://github.com/ziglang/zig/issues/25174) | 0.16.0-dev | `@min` on `@Vector(16, u16)` wrong lane | closed Sep 2025 |
| [#22790](https://github.com/ziglang/zig/issues/22790) | regression from 0.13.0 | river compositor miscompiled,no keyboard input | closed Mar 2025 |
| [#25111](https://github.com/ziglang/zig/issues/25111) | 0.15.1 | debug code ~200x slower than `-fllvm` debug (17.8 s vs 0.09 s),array indexing copied the whole array | closed Sep 2025 |
| [#22949](https://github.com/ziglang/zig/issues/22949) | 0.14.0-dev | invalid debug info,bogus end-of-siblings markers,seen here on 0.17.1 | open since Feb 2025 |

### 4,6. memory safety

- [How (memory) safe is zig?](https://www.scattered-thoughts.net/writing/how-safe-is-zig/) (2021,updated 2022): use after free,use after realloc / iterator invalidation and invalidated interior pointers into a union are not caught,"It is still trivial to violate memory safety in zig"
- the article says the std debug allocator catches double free and use after free at runtime,i checked `std.heap.DebugAllocator` on 0.17.1 (`repro/debug_allocator/`),it only works when the block is alone in its page:

| case | block alone in its page | 100 live blocks of the same size around (like a real server) |
|---|---|---|
| double free | `Segmentation fault` in its own `@memset`,no "double free" message | `error(DebugAllocator): Double free detected` is only logged,the program keeps running,final leak check says `.ok` |
| free through a stale copy of a struct (`old.deinit(a)`) | `Segmentation fault` | logged,keeps running |
| write after free | `Segmentation fault` | nothing,the write goes through silently |
| leak inside a nested struct | reported at `deinit()` at exit | reported at `deinit()` at exit |

same in Debug and ReleaseSafe
so a double free in a busy program is a log line you may never see,a use after free is not detected at all,and with `c_allocator` or `smp_allocator`,what you actually ship,nothing is checked

## 2,3,4,6,10,13. from experience

no measurements here yet,to make these proof and not opinion,attach:
- 4 and 6: concrete places where rust refused what zig let through,and commits fixing double free/use after free on connection close
- 13: which versions and what was broken,links to issues
- 11 for perf: same code measured on two zig versions
- 3 and 10: which crates replaced own code
- 2: how many lines of own code went away after the move
