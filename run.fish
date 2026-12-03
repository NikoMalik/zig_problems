#!/usr/bin/env -S fish --no-config
cd (dirname (status filename))

set -g Z zig-0.17.1
set -g Z15 zig-0.15.2
set -g OUT $PWD/.cache/out
mkdir -p $OUT

function header
    echo
    echo "===== $argv"
end

function median
    printf '%s\n' $argv | sort -n | sed -n 2p
end

function secs
    set -l s (date +%s.%N)
    $argv >/dev/null 2>&1
    set -l e (date +%s.%N)
    echo "$e - $s" | bc
end

function run_libc_diff
    header "libc diff: glibc vs musl vs zig cc (repro/libc_diff)"
    gcc -O1 -fno-builtin repro/libc_diff/t.c -lm -o $OUT/libc_glibc; or return 1
    x86_64-unknown-linux-musl-gcc -O1 -fno-builtin -static repro/libc_diff/t.c -lm -o $OUT/libc_musl; or return 1
    $Z cc -O1 -fno-builtin -target x86_64-linux-musl repro/libc_diff/t.c -lm -o $OUT/libc_zig; or return 1
    for b in glibc musl zig
        $OUT/libc_$b >$OUT/libc_$b.txt
    end
    echo "-- musl vs zig cc,hypot lines excluded"
    diff (grep -v '^H' $OUT/libc_musl.txt | psub) (grep -v '^H' $OUT/libc_zig.txt | psub)
    echo "-- hypot results that differ from glibc out of" (grep -c '^H' $OUT/libc_glibc.txt)
    for b in musl zig
        echo "$b:" (paste -d' ' (grep '^H' $OUT/libc_glibc.txt | psub) (grep '^H' $OUT/libc_$b.txt | psub) | awk '$2!=$4' | wc -l)
    end
end

function run_malloc_oom
    header "malloc phases under a 1.5 GB limit (repro/malloc_oom)"
    gcc -O2 repro/malloc_oom/phases.c -o $OUT/oom_glibc; or return 1
    x86_64-unknown-linux-musl-gcc -O2 -static repro/malloc_oom/phases.c -o $OUT/oom_musl; or return 1
    $Z cc -O2 -target x86_64-linux-musl repro/malloc_oom/phases.c -o $OUT/oom_zigmusl; or return 1
    for b in glibc musl zigmusl
        echo "-- $b"
        fish --no-config -c "ulimit -v 1572864; $OUT/oom_$b"
    end
end

function run_api_break
    header "0.15.2 snippets on 0.17.1 (repro/api_break)"
    for f in repro/api_break/*.zig
        set -l r15 ok
        $Z15 build-exe -fno-emit-bin $f >/dev/null 2>&1; or set r15 FAIL
        set -l e ($Z build-exe -fno-emit-bin $f 2>&1 | grep -m1 'error:')
        test -z "$e"; and set e ok
        printf '%-28s 0.15.2=%s 0.17.1=%s\n' (basename $f) $r15 $e
    end
end

function run_size
    header "hello world size,stripped (repro/size)"
    for v in 0.15.2 0.17.1
        for o in ReleaseFast ReleaseSmall ReleaseSafe
            zig-$v build-exe -O $o -fstrip -target x86_64-linux repro/size/hello.zig -femit-bin=$OUT/hello_{$v}_$o 2>/dev/null; or return 1
            printf '%-7s %-13s %8d bytes\n' $v $o (stat -c %s $OUT/hello_{$v}_$o)
        end
    end
end

function run_noalias
    header "noalias codegen (repro/noalias)"
    $Z build-obj -O ReleaseFast -fstrip -fno-emit-bin -femit-asm=$OUT/noalias_zig.s repro/noalias/a.zig; or return 1
    rustc --crate-type=lib -C opt-level=3 --emit=asm -o $OUT/noalias_rust.s repro/noalias/a.rs; or return 1
    echo "-- zig twice"
    awk '/^\.?L?a\.twice:|^twice:/{p=1} p{print} p&&/ret/{exit}' $OUT/noalias_zig.s | grep -E '^\s+[a-z]' | grep -vE '^\s*\.'
    echo "-- rust twice"
    awk '/^twice:/{p=1} p{print} p&&/ret/{exit}' $OUT/noalias_rust.s | grep -E '^\s+[a-z]' | grep -vE '^\s*\.'
end

function run_simd
    header "simd: zig vectors vs rust intrinsics (repro/simd)"
    echo "-- runtime index into a vector"
    $Z build-obj -fno-emit-bin repro/simd/runtime_index.zig 2>&1 | head -3
    for cpu in baseline x86_64_v3
        $Z build-obj -O ReleaseFast -mcpu=$cpu -fstrip -fno-emit-bin -femit-asm=$OUT/simd_$cpu.s repro/simd/simd.zig; or return 1
    end
    rustc --crate-type=lib -C opt-level=3 -C target-feature=+sse4.1 --emit=asm -o $OUT/simd_rust.s repro/simd/simd.rs; or return 1
    for fn in lookup sad maddubs
        set -l counts
        for f in $OUT/simd_baseline.s $OUT/simd_x86_64_v3.s
            set -a counts (awk -v f=".Lsimd.$fn" '$0 == f":"{p=1} p{print} p&&/^\.Lfunc_end/{exit}' $f | grep -E '^\s+[a-z]' | grep -vcE '^\s*\.|push|pop|mov\s+rbp|vzeroupper|ret')
        end
        set -a counts (awk -v f="$fn" '$0 == f":"{p=1} p{print} p&&/^\.Lfunc_end/{exit}' $OUT/simd_rust.s | grep -E '^\s+[a-z]' | grep -vcE '^\s*\.|push|pop|vzeroupper|ret')
        printf '%-8s zig-baseline=%s zig-v3=%s rust=%s\n' $fn $counts
    end
end

function run_slice_ub
    header "slice out of bounds (repro/slice_ub)"
    for o in Debug ReleaseSafe
        $Z build-exe -O $o repro/slice_ub/slice.zig -femit-bin=$OUT/slice_$o; or return 1
        echo "-- slice.zig $o:" ($OUT/slice_$o 2>&1 | head -1)
    end
    rustc -O repro/slice_ub/slice.rs -o $OUT/slice_rust; or return 1
    echo "-- slice.rs:" ($OUT/slice_rust 2>&1 | head -2 | tail -1)
    for f in start_len start_only start_end
        for o in Debug ReleaseSafe
            $Z build-exe -O $o repro/slice_ub/$f.zig -femit-bin=$OUT/{$f}_$o; or return 1
            echo "-- $f $o:" ($OUT/{$f}_$o 2>&1 | head -1)
        end
    end
end

function run_debug_backend
    header "self-hosted debug backend vs llvm (repro/debug_backend)"
    for f in ops ops2
        $Z build-exe -O Debug repro/debug_backend/$f.zig -femit-bin=$OUT/{$f}_self; or return 1
        $Z build-exe -O Debug -fllvm repro/debug_backend/$f.zig -femit-bin=$OUT/{$f}_llvm; or return 1
        $OUT/{$f}_self >$OUT/{$f}_self.txt 2>&1
        $OUT/{$f}_llvm >$OUT/{$f}_llvm.txt 2>&1
        if diff -q $OUT/{$f}_self.txt $OUT/{$f}_llvm.txt >/dev/null
            echo "-- $f.zig: same results on both backends"
        else
            echo "-- $f.zig: DIFFERENT"
            diff $OUT/{$f}_self.txt $OUT/{$f}_llvm.txt
        end
    end
    $Z build-exe -O Debug repro/debug_backend/opt_error_eq.zig -femit-bin=$OUT/opterr_self; or return 1
    $Z build-exe -O Debug -fllvm repro/debug_backend/opt_error_eq.zig -femit-bin=$OUT/opterr_llvm; or return 1
    echo "-- ?E == ?E,default debug"
    $OUT/opterr_self 2>&1
    echo "-- ?E == ?E,debug -fllvm"
    $OUT/opterr_llvm 2>&1
    echo "-- llvm-dwarfdump --verify on debug builds of slice.zig"
    $Z build-exe -O Debug repro/slice_ub/slice.zig -femit-bin=$OUT/dw_self; or return 1
    $Z build-exe -O Debug -fllvm repro/slice_ub/slice.zig -femit-bin=$OUT/dw_llvm; or return 1
    echo "self-hosted:" (llvm-dwarfdump --verify $OUT/dw_self 2>&1 | grep -E 'error:|No errors' | head -1)
    echo "llvm:       " (llvm-dwarfdump --verify $OUT/dw_llvm 2>&1 | grep -E 'error:|No errors' | head -1)
end

function run_llvm_intrinsic
    header "llvm intrinsic in default debug (repro/llvm_intrinsic)"
    for m in "-O Debug" "-O Debug -fllvm" "-O ReleaseSafe"
        echo "-- $m"
        rm -f $OUT/pshufb
        if $Z build-exe (string split -- ' ' $m) -mcpu=x86_64_v2 repro/llvm_intrinsic/pshufb.zig -femit-bin=$OUT/pshufb 2>$OUT/pshufb.err
            $OUT/pshufb 2>&1
        else
            head -2 $OUT/pshufb.err
        end
    end
end

function run_safe_bench
    header "same code in zig and rust,ReleaseFast/ReleaseSafe vs release (repro/safe_bench)"
    pushd repro/safe_bench
    for o in ReleaseFast ReleaseSafe
        $Z build-exe -O $o -target x86_64-linux-gnu -mcpu=baseline -lc bench.zig -femit-bin=$OUT/sb_zig_$o; or begin; popd; return 1; end
    end
    cargo build -q --release; or begin; popd; return 1; end
    cp $CARGO_TARGET_DIR/release/safe_bench $OUT/sb_rust_release
    cargo build -q --profile release-ovf; or begin; popd; return 1; end
    cp $CARGO_TARGET_DIR/release-ovf/safe_bench $OUT/sb_rust_ovf
    popd
    for b in sb_zig_ReleaseFast sb_zig_ReleaseSafe sb_rust_release sb_rust_ovf
        for r in 1 2 3
            $OUT/$b >$OUT/$b.$r.txt 2>&1
        end
    end
    python3 -I -c '
import statistics,sys
out=sys.argv[1]
cols=["sb_zig_ReleaseFast","sb_zig_ReleaseSafe","sb_rust_release","sb_rust_ovf"]
data={}
for c in cols:
    for r in (1,2,3):
        for l in open(f"{out}/{c}.{r}.txt"):
            k,v=l.split();data.setdefault(k,{}).setdefault(c,[]).append(float(v))
print("%-16s %12s %12s %12s %12s" % ("func","zig fast","zig safe","rust","rust ovf"))
for k,d in data.items():
    print(f"{k:16} "+" ".join(f"{statistics.median(d[c]):12.2f}" for c in cols))
' $OUT
end

function run_alloc_vtable
    header "alloc+free through std.mem.Allocator vs rust Allocator (repro/alloc_vtable)"
    pushd repro/alloc_vtable
    for o in ReleaseFast ReleaseSafe
        $Z build-exe -O $o -target x86_64-linux-gnu -mcpu=baseline -lc bench.zig -femit-bin=$OUT/av_zig_$o; or begin; popd; return 1; end
    end
    cargo build -q --release; or begin; popd; return 1; end
    cp $CARGO_TARGET_DIR/release/alloc_vtable $OUT/av_rust
    popd
    for b in av_rust av_zig_ReleaseFast av_zig_ReleaseSafe
        echo "-- $b"
        $OUT/$b 2>&1
    end
end

function run_thread_spawn
    header "thread spawn+join (repro/thread_spawn)"
    pushd repro/thread_spawn
    for v in default sig2m nosig nosig2m
        $Z build-exe -O ReleaseFast -target x86_64-linux --dep build_options -Mroot=spawn.zig -Mbuild_options=opts_$v.zig -femit-bin=$OUT/ts_zig_$v; or begin; popd; return 1; end
    end
    gcc -O2 -pthread spawn.c -o $OUT/ts_c_glibc; or begin; popd; return 1; end
    rustc -O spawn.rs -o $OUT/ts_rust_std; or begin; popd; return 1; end
    popd
    for b in c_glibc rust_std zig_default zig_sig2m zig_nosig zig_nosig2m
        printf '%-12s %s\n' $b ($OUT/ts_$b 2>&1)
    end
end

function run_debug_allocator
    header "what DebugAllocator catches (repro/debug_allocator)"
    pushd repro/debug_allocator
    for c in a b c d e f g
        set -l f da.zig
        contains $c e f g; and set f da2.zig
        for o in Debug ReleaseSafe
            $Z build-exe -O $o --dep build_options -Mroot=$f -Mbuild_options=opt_$c.zig -femit-bin=$OUT/da_{$c}_$o; or begin; popd; return 1; end
            echo "-- case $c $o:" ($OUT/da_{$c}_$o 2>&1 | grep -E 'finished|Double free|Segmentation|leaked|leak check|write after' | head -3 | string join ' | ')
        end
    end
    popd
end

function zig_vs_rust
    set -l name $argv[1]
    set -l zig_file $argv[2]
    set -l rs_file $argv[3]
    for o in Debug ReleaseSafe
        $Z build-exe -O $o $zig_file -femit-bin=$OUT/{$name}_$o; or return 1
        echo "-- zig $o:" ($OUT/{$name}_$o 2>&1 | string join ' | ')
    end
    if rustc --edition 2021 -O $rs_file -o $OUT/{$name}_rust 2>$OUT/{$name}_rust.err
        echo "-- rust:" ($OUT/{$name}_rust 2>&1 | string join ' | ')
    else
        echo "-- rust:" (grep -E '^error' $OUT/{$name}_rust.err | string join ' | ')
    end
end

function run_dangling
    header "dangling pointers (repro/dangling)"
    zig_vs_rust stack repro/dangling/stack.zig repro/dangling/stack.rs
    zig_vs_rust list repro/dangling/list.zig repro/dangling/list.rs
end

function run_aliasing
    header "struct literal reads the variable it's assigned to (repro/aliasing)"
    zig_vs_rust swap repro/aliasing/swap.zig repro/aliasing/swap.rs
end

function run_lazy
    header "functions nobody calls are not checked (repro/lazy)"
    zig_vs_rust unused repro/lazy/unused.zig repro/lazy/unused.rs
    echo "-- zig build-lib:" ($Z build-lib -fno-emit-bin repro/lazy/unused.zig 2>&1; and echo ok)
end

function run_race
    header "data race on a shared struct (repro/race)"
    zig_vs_rust race repro/race/race.zig repro/race/race.rs
    echo "-- zig -fsanitize-address:" ($Z build-exe -fsanitize-address repro/race/race.zig 2>&1 | head -1)
    $Z build-exe -O Debug -fsanitize-thread -lc -target x86_64-linux-gnu repro/race/race.zig -femit-bin=$OUT/race_tsan; or return 1
    echo "-- zig tsan:" ($OUT/race_tsan 2>&1 | grep -m1 SUMMARY)
end

function run_packed
    header "packed struct bugs (repro/packed)"
    for f in field_bytes enum_switch packed
        for m in "-O Debug" "-O Debug -fllvm" "-O ReleaseSafe"
            rm -f $OUT/pk
            $Z build-exe (string split -- ' ' $m) repro/packed/$f.zig -femit-bin=$OUT/pk; or return 1
            echo "-- $f $m:" ($OUT/pk 2>&1 | head -1)
        end
    end
    $Z15 build-exe -O ReleaseSafe repro/packed/field_bytes.zig -femit-bin=$OUT/pk15; or return 1
    echo "-- field_bytes 0.15.2 ReleaseSafe:" ($OUT/pk15 2>&1)
end

function run_translate_c
    header "translate-c on bitfields and atomics (repro/translate_c)"
    for h in structs cascade
        $Z translate-c -lc repro/translate_c/$h.h >$OUT/tc_$h.zig 2>&1; or return 1
        grep -E 'pub const struct_(tcp_flags|packet|with_union|wire_hdr|aligned_buf|bitfield_mix|atomic_counter|conn|server|iphdr|tcphdr) =|demoted' $OUT/tc_$h.zig
    end
    cp $OUT/tc_cascade.zig $OUT/cascade.zig
    printf 'const c = @import("cascade.zig");\npub fn main() void {\n    var s: c.struct_server = undefined;\n    s.count = 0;\n}\n' >$OUT/tc_use.zig
    echo "-- using struct_server:" ($Z build-exe -lc $OUT/tc_use.zig -femit-bin=$OUT/tc_use 2>&1 | grep -m1 'error:')
end

function run_arena
    header "arena allocators,ns per allocation (repro/arena)"
    pushd repro/arena
    for o in ReleaseFast ReleaseSafe
        $Z build-exe -O $o -target x86_64-linux-gnu -mcpu=baseline -lc bench.zig -femit-bin=$OUT/ar_zig_$o; or begin; popd; return 1; end
    end
    $Z15 build-exe -O ReleaseSafe -target x86_64-linux-gnu -mcpu=baseline -lc bench.zig -femit-bin=$OUT/ar_zig15_ReleaseSafe; or begin; popd; return 1; end
    cargo build -q --release; or begin; popd; return 1; end
    cp $CARGO_TARGET_DIR/release/arena $OUT/ar_rust
    popd
    for b in ar_zig_ReleaseFast ar_zig_ReleaseSafe ar_zig15_ReleaseSafe ar_rust
        echo "-- $b"
        $OUT/$b 2>&1
    end
end

function run_compile_time
    header "clean build time,same code,median of 3,seconds (repro/safe_bench)"
    pushd repro/safe_bench
    set -l zc $OUT/ct_zig_cache
    set -l ct $OUT/ct_cargo_target
    for m in "-O Debug" "-O Debug -fllvm" "-O ReleaseSafe -fstrip" "-O ReleaseSafe"
        set -l r
        for i in 1 2 3
            rm -rf $zc
            set -a r (secs $Z build-exe (string split -- ' ' $m) -target x86_64-linux-gnu -mcpu=baseline -lc --cache-dir $zc bench.zig -femit-bin=$OUT/ct_zig)
        end
        printf 'zig  %-24s %s\n' $m (median $r)
    end
    for p in "debug" "release" "release+debuginfo"
        set -l r
        for i in 1 2 3
            rm -rf $ct
            switch $p
                case debug
                    set -a r (secs env CARGO_TARGET_DIR=$ct cargo build -q)
                case release
                    set -a r (secs env CARGO_TARGET_DIR=$ct cargo build -q --release)
                case release+debuginfo
                    set -a r (secs env CARGO_TARGET_DIR=$ct CARGO_PROFILE_RELEASE_DEBUG=true cargo build -q --release)
            end
        end
        printf 'rust %-24s %s\n' $p (median $r)
    end
    popd
end

set -l all libc_diff malloc_oom api_break size noalias simd slice_ub debug_backend llvm_intrinsic safe_bench alloc_vtable thread_spawn debug_allocator dangling aliasing lazy race packed translate_c arena compile_time
set -l todo $argv
test (count $todo) -eq 0; and set todo $all
for t in $todo
    if not contains $t $all
        echo "unknown section: $t,known: $all"
        exit 1
    end
    run_$t
end
