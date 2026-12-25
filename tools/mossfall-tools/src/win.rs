//! The two Windows calls the window needs, declared here so no crate is added for them.

const MB_YESNO: u32 = 0x4;
const MB_ICONWARNING: u32 = 0x30;
const MB_DEFBUTTON2: u32 = 0x100;
const IDYES: i32 = 6;
const NIM_ADD: u32 = 0;
const NIM_MODIFY: u32 = 1;
const NIM_DELETE: u32 = 2;
const NIF_ICON: u32 = 0x2;
const NIF_TIP: u32 = 0x4;
const NIF_INFO: u32 = 0x10;
const NIIF_INFO: u32 = 1;
const NIIF_ERROR: u32 = 3;
const WM_GETICON: u32 = 0x7F;
const IDI_APPLICATION: usize = 32512;

/// NOTIFYICONDATAW from shellapi.h.
#[repr(C)]
struct NotifyIconData {
    size: u32,
    window: isize,
    id: u32,
    flags: u32,
    callback_message: u32,
    icon: isize,
    tip: [u16; 128],
    state: u32,
    state_mask: u32,
    info: [u16; 256],
    version: u32,
    info_title: [u16; 64],
    info_flags: u32,
    guid: [u32; 4],
    balloon_icon: isize,
}

#[link(name = "user32")]
unsafe extern "system" {
    fn MessageBoxW(window: isize, text: *const u16, title: *const u16, kind: u32) -> i32;
    fn SendMessageW(window: isize, message: u32, wparam: usize, lparam: isize) -> isize;
    fn LoadIconW(instance: isize, name: *const u16) -> isize;
}

#[link(name = "shell32")]
unsafe extern "system" {
    fn Shell_NotifyIconW(message: u32, data: *const NotifyIconData) -> i32;
}

/// Fills a fixed Windows string, cutting what does not fit and keeping the closing zero.
fn fill(target: &mut [u16], text: &str) {
    let room = target.len() - 1;
    for (slot, unit) in target.iter_mut().zip(text.encode_utf16().take(room)) {
        *slot = unit;
    }
}

/// Asks before a running release is stopped. "No" is the default.
pub fn confirm_stop(window: isize) -> bool {
    let wide = |text: &str| text.encode_utf16().chain([0]).collect::<Vec<u16>>();
    let text = wide("A release is running. Stop it and close?\n\nWhat GitHub already started carries on there.");
    let title = wide("Mossfall Tools");
    // SAFETY: both strings end in zero and outlive the call.
    unsafe { MessageBoxW(window, text.as_ptr(), title.as_ptr(), MB_YESNO | MB_ICONWARNING | MB_DEFBUTTON2) == IDYES }
}

/// Windows notifications, shown from a tray icon that appears with the first one.
pub struct Notifier {
    window: isize,
    added: bool,
}

impl Notifier {
    pub fn new(window: isize) -> Notifier {
        Notifier { window, added: false }
    }

    fn data(&self) -> NotifyIconData {
        // SAFETY: the struct holds only integers, for which all zeroes is a value.
        let mut data: NotifyIconData = unsafe { std::mem::zeroed() };
        data.size = size_of::<NotifyIconData>() as u32;
        data.window = self.window;
        data.id = 1;
        data
    }

    pub fn show(&mut self, title: &str, text: &str, bad: bool) {
        let mut data = self.data();
        data.flags = NIF_ICON | NIF_TIP;
        // SAFETY: asks our own window for its small icon, else loads the stock one.
        data.icon = unsafe {
            match SendMessageW(self.window, WM_GETICON, 0, 0) {
                0 => LoadIconW(0, IDI_APPLICATION as *const u16),
                icon => icon,
            }
        };
        fill(&mut data.tip, "Mossfall Tools");
        // SAFETY: data is a complete NOTIFYICONDATAW with its size set, here and below.
        if !self.added {
            self.added = unsafe { Shell_NotifyIconW(NIM_ADD, &data) } != 0;
        }
        data.flags |= NIF_INFO;
        data.info_flags = if bad { NIIF_ERROR } else { NIIF_INFO };
        fill(&mut data.info_title, title);
        fill(&mut data.info, text);
        unsafe { Shell_NotifyIconW(NIM_MODIFY, &data) };
    }

    /// Takes the tray icon away, or Windows keeps a dead one until the mouse passes over it.
    pub fn remove(&mut self) {
        if std::mem::take(&mut self.added) {
            // SAFETY: as in show.
            unsafe { Shell_NotifyIconW(NIM_DELETE, &self.data()) };
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_notification_struct_has_the_size_windows_expects() {
        assert_eq!(size_of::<NotifyIconData>(), if cfg!(target_pointer_width = "64") { 976 } else { 956 });
    }
}
