fn foo(buf: &mut [u8], start: usize, n: usize) {
    let dst = &mut buf[start..][..n];
    for elem in dst.iter_mut() {
        *elem = 4;
    }
}

fn main() {
    let mut mem = [0u8; 16];
    let start = std::hint::black_box(usize::MAX - 2);
    foo(&mut mem[4..12], start, 5);
    println!("no panic, mem = {:?}", mem);
}
