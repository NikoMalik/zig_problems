#[no_mangle]
pub fn twice(a: &mut u32, b: &u32) { *a += *b; *a += *b; }
#[no_mangle]
pub fn addv(a: &mut [u32], b: &u32) { for x in a.iter_mut() { *x += *b; } }
