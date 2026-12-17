// A single Web Worker owns this instance and drops it at the end of a session.
#[allow(unsafe_code)]
mod web_host {
    use std::alloc::{alloc,dealloc,Layout};
    #[unsafe(no_mangle)]
    pub extern "C" fn reserve(n:usize) -> *mut u8 {
        unsafe { alloc(Layout::from_size_align(n,8).unwrap()) }
    }
    #[unsafe(no_mangle)]
    pub unsafe extern "C" fn release(p:*mut u8,n:usize) {
        unsafe { dealloc(p, Layout::from_size_align(n,8).unwrap()) }
    }
}
