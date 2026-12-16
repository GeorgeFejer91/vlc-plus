// Standalone Windows test against the same libvlc.dll shipped with VLC+.
mod decoder;

use decoder::Decoder;
use std::fs::File;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

// Exercise the real video output in a hidden native window, in addition to
// the silent preflight path. This test never activates the user's desktop.
#[test]
fn plays_in_a_native_video_window() {
    use std::{ffi::c_void, ptr};
    type Window = *mut c_void;
    #[link(name = "user32")]
    extern "system" {
        fn CreateWindowExW(
            ex: u32,
            class: *const u16,
            title: *const u16,
            style: u32,
            x: i32,
            y: i32,
            w: i32,
            h: i32,
            parent: Window,
            menu: Window,
            instance: Window,
            param: Window,
        ) -> Window;
        fn DestroyWindow(window: Window) -> i32;
        fn PeekMessageW(msg: *mut c_void, wnd: Window, first: u32, last: u32, remove: u32) -> i32;
        fn DispatchMessageW(msg: *const c_void) -> isize;
    }
    let class: Vec<u16> = "STATIC\0".encode_utf16().collect();
    let null = ptr::null_mut();
    // SAFETY: STATIC is registered by the system, with a live UTF-16 name.
    let window = unsafe {
        CreateWindowExW(
            0,
            class.as_ptr(),
            ptr::null(),
            0,
            0,
            0,
            320,
            240,
            null,
            null,
            null,
            null,
        )
    };
    assert!(!window.is_null());
    let file = File::open(std::env::var_os("VLC_TEST_VIDEO").unwrap()).unwrap();
    let mut player = Decoder::open(Arc::new(Mutex::new(file)), Some(window)).unwrap();
    let start = Instant::now();
    let mut played = false;
    loop {
        let mut msg = [0usize; 8];
        // SAFETY: aligned storage exceeds the win64 MSG size. Dispatch only
        // messages returned to the calling thread.
        unsafe {
            while PeekMessageW(msg.as_mut_ptr().cast(), null, 0, 0, 1) != 0 {
                DispatchMessageW(msg.as_ptr().cast());
            }
        }
        let (state, time) = player.observe();
        assert!(
            start.elapsed() < Duration::from_secs(15),
            "{state} at {time}"
        );
        match state {
            "playing" => played = true,
            "ended" => {
                assert!(played && time >= 1500, "ended at {time} ms");
                break;
            }
            "error" => panic!("VLC reported an error at {time} ms"),
            _ => {}
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    drop(player);
    // SAFETY: the decoder has released the HWND owned by our thread.
    unsafe {
        DestroyWindow(window);
    }
}

#[test]
fn decodes_locked_bytes_until_vlc_reports_end() {
    let path = std::env::var_os("VLC_TEST_VIDEO").unwrap();
    let file = Arc::new(Mutex::new(File::open(path).unwrap()));
    for _ in 0..2 {
        let mut player = Decoder::open(file.clone(), None).unwrap();
        let start = Instant::now();
        let mut played = false;
        let mut paused = false;
        loop {
            let (state, time) = player.observe();
            assert!(
                start.elapsed() < Duration::from_secs(12),
                "{state} at {time}"
            );
            match state {
                "playing" if !played => {
                    played = true;
                    player.pause(true);
                }
                "paused" if !paused => {
                    paused = true;
                    player.pause(false);
                }
                "ended" => {
                    assert!(played && paused && time >= 1500, "ended at {time} ms");
                    println!("End after {time} ms of media");
                    break;
                }
                "error" => panic!("VLC reported an error"),
                _ => std::thread::sleep(Duration::from_millis(10)),
            }
        }
    }
}

#[test]
fn malformed_media_cannot_be_reported_as_playing_or_complete() {
    // Deliberately truncated MP4, independent of the test executable's size.
    let path = std::env::temp_dir().join(format!("vlc-invalid-{}.mp4", std::process::id()));
    let mut data = File::create_new(&path).unwrap();
    std::io::Write::write_all(&mut data, b"\0\0\0\x18ftypisom").unwrap();
    drop(data);
    let file = Arc::new(Mutex::new(File::open(&path).unwrap()));
    let mut player = Decoder::open(file, None).unwrap();
    let start = Instant::now();
    let terminal = loop {
        match player.observe().0 {
            "opening" if start.elapsed() < Duration::from_secs(15) => {
                std::thread::sleep(Duration::from_millis(10))
            }
            state => break state,
        }
    };
    drop(player);
    std::fs::remove_file(path).unwrap();
    assert_eq!(terminal, "error");
}
