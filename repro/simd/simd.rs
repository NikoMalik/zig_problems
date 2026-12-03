use std::arch::x86_64::*;
#[no_mangle]
#[target_feature(enable = "ssse3")]
pub unsafe fn lookup(table: &[u8; 16], idx: &[u8; 16], out: &mut [u8; 16]) {
    let t = _mm_loadu_si128(table.as_ptr() as *const __m128i);
    let i = _mm_and_si128(_mm_loadu_si128(idx.as_ptr() as *const __m128i), _mm_set1_epi8(0x0f));
    _mm_storeu_si128(out.as_mut_ptr() as *mut __m128i, _mm_shuffle_epi8(t, i));
}
#[no_mangle]
pub unsafe fn sad(a: &[u8; 16], b: &[u8; 16]) -> u64 {
    let s = _mm_sad_epu8(_mm_loadu_si128(a.as_ptr() as *const __m128i), _mm_loadu_si128(b.as_ptr() as *const __m128i));
    (_mm_cvtsi128_si64(s) + _mm_extract_epi64::<1>(s)) as u64
}
#[no_mangle]
#[target_feature(enable = "ssse3")]
pub unsafe fn maddubs(a: &[u8; 16], b: &[i8; 16], out: &mut [i16; 8]) {
    let r = _mm_maddubs_epi16(_mm_loadu_si128(a.as_ptr() as *const __m128i), _mm_loadu_si128(b.as_ptr() as *const __m128i));
    _mm_storeu_si128(out.as_mut_ptr() as *mut __m128i, r);
}
