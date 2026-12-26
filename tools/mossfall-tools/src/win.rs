//! The Windows calls the program needs, declared here so no crate is added for them.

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

const PROCESS_QUERY_LIMITED_INFORMATION: u32 = 0x1000;
const STILL_ACTIVE: u32 = 259;

/// SYSTEMTIME from minwinbase.h.
#[repr(C)]
#[derive(Default)]
struct SystemTime {
    year: u16,
    month: u16,
    weekday: u16,
    day: u16,
    hour: u16,
    minute: u16,
    second: u16,
    milliseconds: u16,
}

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

#[link(name = "kernel32")]
unsafe extern "system" {
    fn OpenProcess(access: u32, inherit: i32, pid: u32) -> isize;
    fn CloseHandle(handle: isize) -> i32;
    fn GetExitCodeProcess(process: isize, code: *mut u32) -> i32;
    fn GetProcessTimes(process: isize, created: *mut u64, exited: *mut u64, kernel: *mut u64, user: *mut u64) -> i32;
    fn QueryFullProcessImageNameW(process: isize, flags: u32, name: *mut u16, size: *mut u32) -> i32;
    fn FileTimeToSystemTime(file: *const u64, system: *mut SystemTime) -> i32;
    fn SystemTimeToTzSpecificLocalTime(zone: isize, utc: *const SystemTime, local: *mut SystemTime) -> i32;
    fn GetLocalTime(time: *mut SystemTime);
}

#[link(name = "shell32")]
unsafe extern "system" {
    fn Shell_NotifyIconW(message: u32, data: *const NotifyIconData) -> i32;
}

/// A date and time on this PC's clock, written the way PowerShell's ToString('s') writes it.
fn stamp(t: &SystemTime) -> String {
    format!("{:04}-{:02}-{:02}T{:02}:{:02}:{:02}", t.year, t.month, t.day, t.hour, t.minute, t.second)
}

pub fn local_now() -> String {
    let mut now = SystemTime::default();
    // SAFETY: writes one SYSTEMTIME.
    unsafe { GetLocalTime(&mut now) };
    stamp(&now)
}

/// An open running process. While this is held Windows gives its id to no other process, so what was checked
/// on it still holds when it is stopped.
pub struct Process {
    handle: isize,
    /// When it started, as a FILETIME.
    pub created: u64,
    /// The same moment on this PC's clock.
    pub created_local: String,
    pub image: std::path::PathBuf,
}

impl Process {
    pub fn open(pid: u32) -> Option<Process> {
        // SAFETY: a failed open returns 0, checked below; the handle is closed by Drop.
        let handle = unsafe { OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid) };
        if handle == 0 {
            return None;
        }
        let mut process = Process { handle, created: 0, created_local: String::new(), image: Default::default() };
        let (mut code, mut exited, mut kernel, mut user) = (0, 0, 0, 0);
        let mut name = [0u16; 1024];
        let mut size = name.len() as u32;
        let (mut utc, mut local) = (SystemTime::default(), SystemTime::default());
        // SAFETY: every pointer is to a live value of the type the call writes, and `size` holds the buffer's.
        let ok = unsafe {
            GetExitCodeProcess(handle, &mut code) != 0
                && code == STILL_ACTIVE
                && GetProcessTimes(handle, &mut process.created, &mut exited, &mut kernel, &mut user) != 0
                && QueryFullProcessImageNameW(handle, 0, name.as_mut_ptr(), &mut size) != 0
                && FileTimeToSystemTime(&process.created, &mut utc) != 0
                && SystemTimeToTzSpecificLocalTime(0, &utc, &mut local) != 0
        };
        if !ok {
            return None;
        }
        process.image = String::from_utf16_lossy(&name[..size as usize]).into();
        process.created_local = stamp(&local);
        Some(process)
    }
}

impl Drop for Process {
    fn drop(&mut self) {
        // SAFETY: opened by open, closed once.
        unsafe { CloseHandle(self.handle) };
    }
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
    fn this_process_reads_back() {
        let own = Process::open(std::process::id()).unwrap();
        assert_eq!(own.image.file_name(), std::env::current_exe().unwrap().file_name());
        assert!(own.created_local <= local_now());
    }

    #[test]
    fn the_notification_struct_has_the_size_windows_expects() {
        assert_eq!(size_of::<NotifyIconData>(), if cfg!(target_pointer_width = "64") { 976 } else { 956 });
    }
}
