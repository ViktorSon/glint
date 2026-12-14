//! Desktop binary entry point for Glint. All application logic lives in `lib.rs` so the same
//! crate also builds as an Android `cdylib`.

#![cfg_attr(all(windows, not(debug_assertions)), windows_subsystem = "windows")]

fn main() {
    glint::start();
}
