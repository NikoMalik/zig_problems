# problems with zig

the list of what pushed me from zig to rust,numbers in [README.md](README.md) use the same numbering

1. the api breaks every version,updating libraries and zig itself is basically impossible
2. maintaining self-written stuff is very hard
3. rust has tons of ready wrappers and solutions i need,and i don't want to maintain them myself
4. rust caught a lot of bugs while porting that i didn't notice in zig
5. rust has huge tooling: miri,verus,loom,sanitizers,fuzzer,shuttle,lints built into the compiler
6. in zig i constantly had double free and use after free on closing connections
7. in rust i finally made a sane runtime simd implementation,not tied to the target machine
8. with vectors in zig you can't do anything complex,you have to dig into asm or wrappers,which also produces bugs
9. zig cc overrides symbols,cross builds go through nix now
10. more contributors and testers in rust
11. constant zig compiler regressions in every new version,both perf regressions and binary size regressions
12. zig replaces battle-tested libc functions with its own,which are many times slower and also buggy
13. release versions constantly get dropped with something broken in zig
14. number conversions in zig are dangerous and inconvenient,it's easy to lose the numbers you need,which happened to me all the time
15. ReleaseSafe build in zig runs much slower than rust,you only get even in ReleaseFast
16. the compiler catches swallowed errors,unlike zig
17. free noalias in rust and because of that better generated code,llvm knows data doesn't overlap,plus higher chance of autovectorization
18. llvm debug is very slow unlike rust,and plain debug without llvm just didn't generate code because i used llvm api,and in code where i didn't use it it often miscompiled,so bugs got lost or were caught only on the llvm build again
19. ReleaseSafe compiles an out of bounds write without a panic,it's UB in a "safe" mode
20. zig cc replaces malloc with its own smp allocator that never gives memory back,an app linked through zig cc grows until OOM
21. zig threads are 5-9x slower to create because of a 256 KB signal stack kept in TLS and cleared with memset on every spawn,plus a new mmap per thread and a 16 MB default stack
22. every zig allocation goes through the std.mem.Allocator vtable and in ReleaseSafe the block is filled with 0xaa twice,on alloc and on free,the vtable call itself is cheap but it stops llvm from removing the fill and from inlining small allocators like a bump arena,3-4% of the whole time in my app
23. nothing stops dangling pointers: a slice to a local array returned from a function or a pointer into an ArrayList kept across append compile fine and pass silently even in ReleaseSafe,rust rejects both at compile time
24. `x = .{ .a = x.b, .b = x.a }` gives wrong values in every build mode,the literal writes straight into `x` while it's still being read,open since 2022 as a "design flaw"
25. functions nobody calls are not type checked at all,a type error in library code stays hidden until someone calls it,`zig test` and `build-lib` pass too
26. no AddressSanitizer for zig code and no Send/Sync,a data race on a shared struct compiles in every mode,only TSan catches it at runtime,rust rejects it at compile time
27. packed structs: a pointer to a field of a packed struct reads bytes of other fields in every build mode (regression since 0.16,0.15.2 was right),and in the default debug backend a switch on a packed struct with a u1 enum panics with "switch on corrupt value"
28. translate-c turns any C struct with a bitfield or `_Atomic` field into an opaque type,and every struct that contains it by value becomes opaque too,libc `struct iphdr` and `struct tcphdr` included,so you can't read their fields,return them by value or keep an array of them
