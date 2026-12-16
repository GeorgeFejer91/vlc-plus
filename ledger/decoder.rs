//! VLC 3.0.20, win64. libvlc reads the exact file already locked by the
//! workspace. It never interprets a recipe field as a filename, URL or option.
use std::{
    ffi::{c_char, c_void, CString},
    fs::File,
    os::windows::io::AsRawHandle,
    ptr,
    sync::{Arc, Mutex},
};

type Handle = *mut c_void;
type Source = Mutex<File>;

#[link(name = "libvlc", kind = "raw-dylib")]
extern "C" {
    fn libvlc_new(argc: i32, argv: *const *const c_char) -> Handle;
    fn libvlc_release(instance: Handle);
    fn libvlc_media_new_path(instance: Handle, path: *const c_char) -> Handle;
    fn libvlc_media_release(media: Handle);
    fn libvlc_media_add_option(media: Handle, option: *const c_char);
    fn libvlc_media_player_new_from_media(media: Handle) -> Handle;
    fn libvlc_media_player_release(player: Handle);
    fn libvlc_media_player_set_hwnd(player: Handle, window: Handle);
    fn libvlc_video_set_key_input(player: Handle, enabled: u32);
    fn libvlc_video_set_mouse_input(player: Handle, enabled: u32);
    fn libvlc_media_player_play(player: Handle) -> i32;
    fn libvlc_media_player_set_pause(player: Handle, paused: i32);
    fn libvlc_media_player_stop(player: Handle);
    fn libvlc_media_player_get_state(player: Handle) -> i32;
    fn libvlc_media_player_get_time(player: Handle) -> i64;
    fn libvlc_media_player_has_vout(player: Handle) -> u32;
    fn libvlc_audio_set_volume(player: Handle, percent: i32) -> i32;
    fn libvlc_audio_set_mute(player: Handle, muted: i32);
    fn libvlc_media_get_stats(media: Handle, stats: *mut Stats) -> i32;
}

// Layout of libvlc_media_stats_t in include/vlc/libvlc_media.h.
#[derive(Default)]
#[repr(C)]
struct Stats {
    input_and_demux: [u32; 6],
    decoded_video: i32,
    decoded_audio: i32,
    displayed_pictures: i32,
    remaining: [u32; 6],
}

#[link(name = "kernel32")]
extern "system" {
    fn GetFinalPathNameByHandleW(file: Handle, path: *mut u16, len: u32, flags: u32) -> u32;
}

// VLC's imem input cannot fast-seek and can leave the clock stuck on short
// MP4 files. Resolve the real local path of the live FILE_SHARE_READ grant.
// The handle remains open until the decoder is released, denying replacement.
fn locked_path(file: &Source) -> Option<CString> {
    let source = file.lock().ok()?;
    let mut buffer = vec![0u16; 32768];
    // SAFETY: the live file and writable UTF-16 buffer span this call.
    let len = unsafe {
        GetFinalPathNameByHandleW(
            source.as_raw_handle(),
            buffer.as_mut_ptr(),
            buffer.len() as u32,
            0,
        )
    } as usize;
    if len == 0 || len >= buffer.len() {
        return None;
    }
    let path = String::from_utf16(&buffer[..len]).ok()?;
    let path = path.strip_prefix(r"\\?\")?;
    if !path.as_bytes().first().is_some_and(u8::is_ascii_alphabetic)
        || !path[1..].starts_with(":\\")
    {
        return None;
    }
    CString::new(path).ok()
}

pub struct Decoder {
    instance: Handle,
    media: Handle,
    player: Handle,
    _file: Arc<Source>,
    observed: bool,
    position: i64,
    probe: bool,
}

impl Decoder {
    pub fn open(file: Arc<Source>, window: Option<Handle>) -> Result<Self, &'static str> {
        let path = locked_path(&file).ok_or("VLC needs a verified local video.")?;
        let mut args = vec![
            c"--ignore-config",
            c"--no-video-title-show",
            c"--no-osd",
            c"--no-sub-autodetect-file",
            c"--no-spu",
            c"--stats",
            c"--avcodec-hw=none",
            c"--quiet",
        ];
        if window.is_none() {
            args.extend([c"--vout=dummy", c"--no-audio"]);
        }
        let argv = args.iter().map(|arg| arg.as_ptr()).collect::<Vec<_>>();
        let mut d = Self {
            instance: ptr::null_mut(),
            media: ptr::null_mut(),
            player: ptr::null_mut(),
            _file: file,
            observed: false,
            position: 0,
            probe: window.is_none(),
        };
        // SAFETY: all handles are checked before use. The file stays pinned in
        // an Arc until synchronous libvlc 3 stop. The caller owns the child HWND
        // and destroys it only after dropping the decoder.
        unsafe {
            d.instance = libvlc_new(argv.len() as i32, argv.as_ptr());
            if d.instance.is_null() {
                return Err("VLC could not initialize.");
            }
            d.media = libvlc_media_new_path(d.instance, path.as_ptr());
            if d.media.is_null() {
                return Err("VLC could not open this video.");
            }
            // VLC 3's D3D11VA plugin can fault on decoder shutdown, including
            // when switching between two occurrences of the same file.
            libvlc_media_add_option(d.media, c":avcodec-hw=none".as_ptr());
            d.player = libvlc_media_player_new_from_media(d.media);
            if d.player.is_null() {
                return Err("VLC could not create a player.");
            }
            if let Some(hwnd) = window {
                libvlc_media_player_set_hwnd(d.player, hwnd);
                libvlc_video_set_key_input(d.player, 0);
                libvlc_video_set_mouse_input(d.player, 0);
            }
            if libvlc_media_player_play(d.player) < 0 {
                return Err("VLC could not start playback.");
            }
            // The upstream policy reader accepts only complete-video-v1,
            // including 1x, unmuted unity volume and no seek or loop.
            if window.is_some() {
                libvlc_audio_set_mute(d.player, 0);
                if libvlc_audio_set_volume(d.player, 100) != 0 {
                    return Err("VLC could not set the authored volume.");
                }
            }
        }
        Ok(d)
    }

    pub fn pause(&self, paused: bool) {
        // SAFETY: constructed players are live until drop.
        unsafe { libvlc_media_player_set_pause(self.player, i32::from(paused)) }
    }

    pub fn observe(&mut self) -> (&'static str, i64) {
        // SAFETY: both handles are live and Stats has the pinned VLC 3 layout.
        let state = unsafe {
            let code = libvlc_media_player_get_state(self.player);
            self.position = self.position.max(libvlc_media_player_get_time(self.player));
            if code == 3 && !self.observed {
                let mut stats = Stats::default();
                self.observed = libvlc_media_player_has_vout(self.player) != 0
                    && libvlc_media_get_stats(self.media, &mut stats) != 0
                    && stats.decoded_video > 0
                    && (self.probe || stats.displayed_pictures > 0);
            }
            match code {
                0..=3 if !self.observed => "opening",
                3 => "playing",
                4 if self.observed => "paused",
                6 if self.observed => "ended",
                _ => "error",
            }
        };
        (state, self.position)
    }
}

impl Drop for Decoder {
    fn drop(&mut self) {
        // SAFETY: each handle is uniquely owned here, including partial setup.
        unsafe {
            if !self.player.is_null() {
                libvlc_media_player_stop(self.player);
                libvlc_media_player_release(self.player);
            }
            if !self.media.is_null() {
                libvlc_media_release(self.media);
            }
            if !self.instance.is_null() {
                libvlc_release(self.instance);
            }
        }
    }
}
