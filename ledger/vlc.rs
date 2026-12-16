use crate::{
    decoder::Decoder,
    research_error::{CommandError, ResearchResult},
    research_runner_master::commands::authorize,
    research_workspace::WorkspaceService,
};
use serde::Deserialize;
use std::{
    cell::RefCell,
    ptr,
    sync::Arc,
    time::{Duration, Instant},
};
use tauri::{State, WebviewWindow};
use windows_sys::Win32::{
    Foundation::{HWND, RECT},
    UI::WindowsAndMessaging::*,
};

#[derive(Deserialize, PartialEq, Copy, Clone)]
#[serde(deny_unknown_fields)]
pub struct Rect {
    x: i32,
    y: i32,
    width: i32,
    height: i32,
}

#[derive(Deserialize)]
#[serde(
    tag = "action",
    rename_all = "camelCase",
    rename_all_fields = "camelCase",
    deny_unknown_fields
)]
pub enum Request {
    Open {
        workspace_id: String,
        grant: String,
        sha256: String,
        bytes: u64,
        rect: Rect,
    },
    Observe {
        grant: String,
        rect: Rect,
        covered: bool,
    },
    Pause {
        grant: String,
    },
    Resume {
        grant: String,
    },
    Stop {
        grant: String,
    },
}

struct Surface(HWND);
impl Surface {
    fn new(parent: HWND) -> ResearchResult<Self> {
        // SAFETY: STATIC is a system class. The calling window owns the child.
        let handle = unsafe {
            CreateWindowExW(
                0,
                windows_sys::w!("STATIC"),
                ptr::null(),
                WS_CHILD | WS_DISABLED | WS_CLIPCHILDREN | WS_CLIPSIBLINGS,
                0,
                0,
                0,
                0,
                parent,
                ptr::null_mut(),
                ptr::null_mut(),
                ptr::null(),
            )
        };
        if handle.is_null() {
            return Err(CommandError::forbidden(
                "VLC could not create the video surface.",
            ));
        }
        Ok(Self(handle))
    }

    fn place(&self, parent: HWND, r: Rect, covered: bool) -> ResearchResult<()> {
        let mut client = RECT::default();
        // SAFETY: the WebView supplies parent, and self owns the child.
        if unsafe { GetClientRect(parent, &mut client) } == 0
            || r.x < 0
            || r.y < 0
            || r.width <= 0
            || r.height <= 0
            || r.width > client.right - r.x
            || r.height > client.bottom - r.y
        {
            return Err(CommandError::forbidden(
                "The authored video does not fit the active window.",
            ));
        }
        let visible = if covered {
            SWP_HIDEWINDOW
        } else {
            SWP_SHOWWINDOW
        };
        // SAFETY: geometry is confined to the client rectangle.
        if unsafe {
            SetWindowPos(
                self.0,
                HWND_TOP,
                r.x,
                r.y,
                r.width,
                r.height,
                SWP_NOACTIVATE | visible,
            )
        } == 0
        {
            return Err(CommandError::forbidden("VLC could not place the video."));
        }
        Ok(())
    }
}
impl Drop for Surface {
    fn drop(&mut self) {
        // SAFETY: synchronous commands run on the window thread and this
        // child is destroyed only after VLC has released it.
        unsafe {
            DestroyWindow(self.0);
        }
    }
}

struct Playback {
    grant: String,
    decoder: Decoder,
    surface: Surface,
    placement: (Rect, bool),
}

thread_local! {
    static PLAYER: RefCell<Option<Playback>> = const { RefCell::new(None) };
}

pub fn close() {
    PLAYER.with_borrow_mut(|slot| drop(slot.take()));
}

#[tauri::command]
pub fn vlc_playback(
    window: WebviewWindow,
    workspace: State<'_, Arc<WorkspaceService>>,
    request: Request,
) -> ResearchResult<serde_json::Value> {
    authorize(&window)?;
    let parent = window.hwnd().map_err(CommandError::io)?.0;
    PLAYER.with_borrow_mut(|slot| {
        match request {
            Request::Open {
                workspace_id,
                grant,
                sha256,
                bytes,
                rect,
            } => {
                let file = workspace.vlc_file(&workspace_id, &grant, &sha256, bytes)?;
                if slot.is_some() {
                    return Err(CommandError::forbidden(
                        "Finish the previous VLC occurrence first.",
                    ));
                }
                let surface = Surface::new(parent)?;
                surface.place(parent, rect, false)?;
                let decoder =
                    Decoder::open(file, Some(surface.0)).map_err(CommandError::forbidden)?;
                *slot = Some(Playback {
                    grant,
                    decoder,
                    surface,
                    placement: (rect, false),
                });
            }
            Request::Stop { grant } => {
                if slot.as_ref().is_some_and(|p| p.grant == grant) {
                    slot.take();
                }
            }
            Request::Pause { ref grant } | Request::Resume { ref grant } => {
                let p = slot
                    .as_ref()
                    .filter(|p| p.grant == *grant)
                    .ok_or_else(CommandError::no_active_run)?;
                p.decoder.pause(matches!(request, Request::Pause { .. }));
            }
            Request::Observe {
                grant,
                rect,
                covered,
            } => {
                let p = slot
                    .as_mut()
                    .filter(|p| p.grant == grant)
                    .ok_or_else(CommandError::no_active_run)?;
                if p.placement != (rect, covered) {
                    p.surface.place(parent, rect, covered)?;
                    p.placement = (rect, covered);
                }
                let (state, position) = p.decoder.observe();
                return Ok(serde_json::json!({"state": state, "mediaTimeMs": position}));
            }
        }
        Ok(serde_json::Value::Null)
    })
}

#[tauri::command]
pub async fn vlc_probe(
    window: WebviewWindow,
    workspace: State<'_, Arc<WorkspaceService>>,
    workspace_id: String,
    grant: String,
    sha256: String,
    bytes: u64,
) -> ResearchResult<()> {
    authorize(&window)?;
    let file = workspace.vlc_file(&workspace_id, &grant, &sha256, bytes)?;
    tauri::async_runtime::spawn_blocking(move || {
        let mut probe = Decoder::open(file, None).map_err(CommandError::forbidden)?;
        let start = Instant::now();
        loop {
            match probe.observe().0 {
                "playing" => return Ok(()),
                "opening" if start.elapsed() < Duration::from_secs(15) => {
                    std::thread::sleep(Duration::from_millis(10))
                }
                _ => {
                    return Err(CommandError::forbidden(
                        "VLC could not decode a video frame during preflight.",
                    ))
                }
            }
        }
    })
    .await
    .map_err(CommandError::io)?
}
