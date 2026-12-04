//! On Windows prism is a GUI program, which starts without a console. The
//! subcommands (`prism check`, `prism api`, ...) still have to print to the
//! terminal they were typed into, so they attach to it here.
//!
//! The terminal does not wait for a GUI program, so their output can land
//! after the next prompt. `prism login` asks questions, so on Windows the
//! login page in the app is the way to log in.

use std::ffi::c_void;
use std::ptr::null_mut;

const ATTACH_PARENT_PROCESS: u32 = u32::MAX;
const STD_INPUT_HANDLE: u32 = -10i32 as u32;
const STD_OUTPUT_HANDLE: u32 = -11i32 as u32;
const STD_ERROR_HANDLE: u32 = -12i32 as u32;
const GENERIC_READ: u32 = 0x8000_0000;
const GENERIC_WRITE: u32 = 0x4000_0000;
const FILE_SHARE_READ: u32 = 0x1;
const FILE_SHARE_WRITE: u32 = 0x2;
const OPEN_EXISTING: u32 = 3;
const INVALID_HANDLE_VALUE: *mut c_void = -1isize as *mut c_void;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn AttachConsole(process: u32) -> i32;
    fn GetStdHandle(which: u32) -> *mut c_void;
    fn SetStdHandle(which: u32, handle: *mut c_void) -> i32;
    fn CreateFileW(
        name: *const u16,
        access: u32,
        share: u32,
        security: *mut c_void,
        disposition: u32,
        flags: u32,
        template: *mut c_void,
    ) -> *mut c_void;
}

/// Attaches to the console of the terminal prism was started from, if any.
/// Handles the terminal redirected (`prism api ... > out.json`) stay as they
/// are; only the missing ones are pointed at the console.
pub fn attach() {
    // SAFETY: plain Win32 calls on this process's own standard handles,
    // made before any other thread starts.
    unsafe {
        if AttachConsole(ATTACH_PARENT_PROCESS) == 0 {
            return;
        }
        for (which, device, access) in [
            (STD_INPUT_HANDLE, "CONIN$", GENERIC_READ | GENERIC_WRITE),
            (STD_OUTPUT_HANDLE, "CONOUT$", GENERIC_READ | GENERIC_WRITE),
            (STD_ERROR_HANDLE, "CONOUT$", GENERIC_READ | GENERIC_WRITE),
        ] {
            let current = GetStdHandle(which);
            if !current.is_null() && current != INVALID_HANDLE_VALUE {
                continue;
            }
            let name: Vec<u16> = device.encode_utf16().chain([0]).collect();
            let handle = CreateFileW(
                name.as_ptr(),
                access,
                FILE_SHARE_READ | FILE_SHARE_WRITE,
                null_mut(),
                OPEN_EXISTING,
                0,
                null_mut(),
            );
            if handle != INVALID_HANDLE_VALUE {
                SetStdHandle(which, handle);
            }
        }
    }
}
