use allocator_api2::alloc::{AllocError, Allocator, Global};
use std::alloc::Layout;
use std::hint::black_box;
use std::ptr::NonNull;
use std::time::Instant;

unsafe extern "C" {
    fn malloc(n: usize) -> *mut u8;
    fn free(p: *mut u8);
}

struct Malloc;

unsafe impl Allocator for Malloc {
    fn allocate(&self, layout: Layout) -> Result<NonNull<[u8]>, AllocError> {
        let p = unsafe { malloc(layout.size()) };
        let p = NonNull::new(p).ok_or(AllocError)?;
        Ok(NonNull::slice_from_raw_parts(p, layout.size()))
    }
    unsafe fn deallocate(&self, ptr: NonNull<u8>, _layout: Layout) {
        unsafe { free(ptr.as_ptr()) }
    }
}

static MALLOC: Malloc = Malloc;

const ITERS: usize = 20_000_000;

#[inline(never)]
fn noop(n: usize) -> u8 {
    n as u8
}

#[inline(always)]
fn alloc_free<A: Allocator + ?Sized>(a: &A, n: usize) -> u8 {
    let layout = Layout::from_size_align(n, 1).unwrap();
    let p = a.allocate(layout).expect("oom").cast::<u8>();
    unsafe {
        p.as_ptr().write(1);
        let r = p.as_ptr().read();
        black_box(p.as_ptr());
        a.deallocate(p, layout);
        r
    }
}

#[inline(never)]
fn global_generic(n: usize) -> u8 {
    alloc_free(&Global, n)
}

#[inline(never)]
fn malloc_generic(n: usize) -> u8 {
    alloc_free(&MALLOC, n)
}

#[inline(never)]
fn malloc_dyn(a: &dyn Allocator, n: usize) -> u8 {
    alloc_free(a, n)
}

fn run(name: &str, size: usize, mut f: impl FnMut(usize) -> u8) {
    let mut best = f64::MAX;
    for _ in 0..3 {
        let t0 = Instant::now();
        let mut r: u8 = 0;
        for _ in 0..ITERS {
            r = r.wrapping_add(f(black_box(size)));
        }
        black_box(r);
        best = best.min(t0.elapsed().as_nanos() as f64 / ITERS as f64);
    }
    println!("{name}_{size} {best:.2}");
}

fn main() {
    for size in [64usize, 16384] {
        run("noop", size, noop);
        run("rust_global_generic", size, global_generic);
        run("rust_malloc_generic", size, malloc_generic);
        run("rust_malloc_dyn", size, |n| malloc_dyn(black_box(&MALLOC as &dyn Allocator), n));
    }
}
