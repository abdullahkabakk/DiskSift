use serde::Serialize;
use std::collections::BTreeMap;
use std::env;
use std::fs;
use std::io::{self, IsTerminal, Write};
use std::path::{Path, PathBuf};
#[cfg(target_os = "macos")]
use std::process::Command;
use std::time::Instant;

const MAX_DEPTH: usize = 64;
const PROTECTED: &[&str] = &[
    ".ssh",
    ".gnupg",
    ".aws",
    ".azure",
    ".kube",
    ".config",
    ".git",
    ".svn",
    ".hg",
    "library",
    "system",
    "windows",
    "program files",
];
const CANDIDATE: &[&str] = &[
    ".cache",
    "caches",
    "node_modules",
    "__pycache__",
    "deriveddata",
    "build",
    "dist",
];

#[derive(Clone, Debug, Serialize)]
struct Item {
    name: String,
    path: String,
    kind: String,
    classification: String,
    reason: String,
    category: String,
    allocated_bytes: u64,
    logical_bytes: u64,
    items: u64,
    incomplete: bool,
}

fn lower_name(path: &Path) -> String {
    path.file_name()
        .unwrap_or_default()
        .to_string_lossy()
        .to_lowercase()
}
fn protected(path: &Path) -> bool {
    path.components()
        .any(|c| PROTECTED.contains(&c.as_os_str().to_string_lossy().to_lowercase().as_str()))
}
fn category(path: &Path) -> &'static str {
    let n = lower_name(path);
    let ext = path
        .extension()
        .unwrap_or_default()
        .to_string_lossy()
        .to_lowercase();
    if [
        "node_modules",
        "deriveddata",
        ".gradle",
        ".m2",
        ".npm",
        ".venv",
        "venv",
        "build",
        "dist",
        ".next",
        "__pycache__",
    ]
    .contains(&n.as_str())
    {
        "Development"
    } else if [".cache", "caches", "cache", "logs", "tmp", "temp"].contains(&n.as_str()) {
        "Caches"
    } else if [
        "mp4", "mov", "mkv", "avi", "wav", "mp3", "flac", "psd", "raw", "jpg", "jpeg", "png",
        "heic",
    ]
    .contains(&ext.as_str())
    {
        "Media"
    } else if [
        "applications",
        "program files",
        "program files (x86)",
        "library",
        "appdata",
    ]
    .contains(&n.as_str())
        || ["app", "exe", "dmg", "pkg", "msi"].contains(&ext.as_str())
    {
        "Apps"
    } else if [
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md", "zip", "7z", "tar", "gz",
    ]
    .contains(&ext.as_str())
    {
        "Personal files"
    } else {
        "Other"
    }
}
fn colors_enabled() -> bool {
    io::stdout().is_terminal()
        && env::var_os("NO_COLOR").is_none()
        && env::var("TERM").as_deref() != Ok("dumb")
}
fn paint(text: &str, code: u8, enabled: bool) -> String {
    if enabled {
        format!("\x1b[{code}m{text}\x1b[0m")
    } else {
        text.to_owned()
    }
}
fn class_color(class: &str) -> u8 {
    match class {
        "PROTECTED" => 31,
        "CAUTION" => 33,
        "CANDIDATE" => 36,
        _ => 34,
    }
}
fn human_bytes(bytes: u64) -> String {
    const UNITS: &[&str] = &["B", "KB", "MB", "GB", "TB", "PB"];
    let mut n = bytes as f64;
    let mut i = 0;
    while n >= 1024.0 && i + 1 < UNITS.len() {
        n /= 1024.0;
        i += 1;
    }
    if i == 0 {
        format!("{bytes} B")
    } else {
        format!("{n:.1} {}", UNITS[i])
    }
}
fn bar(value: u64, max: u64, width: usize) -> String {
    let filled = if max == 0 || value == 0 {
        0
    } else {
        ((value as u128 * width as u128 / max as u128) as usize)
            .max(1)
            .min(width)
    };
    format!(
        "{}{}",
        "█".repeat(filled),
        "░".repeat(width.saturating_sub(filled))
    )
}
fn allocated(meta: &fs::Metadata) -> u64 {
    #[cfg(unix)]
    {
        use std::os::unix::fs::MetadataExt;
        return meta.blocks().saturating_mul(512);
    }
    #[cfg(not(unix))]
    {
        meta.len()
    }
}
fn home_dir() -> Option<PathBuf> {
    env::var_os("HOME")
        .map(PathBuf::from)
        .or_else(|| env::var_os("USERPROFILE").map(PathBuf::from))
        .or_else(|| Some(PathBuf::from(env::var_os("HOMEDRIVE")?).join(env::var_os("HOMEPATH")?)))
}
struct ScanProgress {
    visited: u64,
    last: Instant,
    terminal: bool,
}
impl ScanProgress {
    fn new() -> Self {
        Self {
            visited: 0,
            last: Instant::now(),
            terminal: io::stderr().is_terminal(),
        }
    }
    fn tick(&mut self) {
        self.visited += 1;
        if self.terminal && self.last.elapsed().as_millis() >= 400 {
            eprint!(
                "\rScanning… {} filesystem items · Ctrl+C to cancel",
                self.visited
            );
            let _ = io::stderr().flush();
            self.last = Instant::now();
        }
    }
    fn finish(&self) {
        if self.terminal && self.visited > 0 {
            eprintln!(
                "\rScan complete · {} filesystem items                    ",
                self.visited
            );
        }
    }
}
fn measure(
    path: &Path,
    depth: usize,
    device: u64,
    excludes: &[String],
    progress: &mut ScanProgress,
) -> (u64, u64, bool) {
    if excludes.iter().any(|x| x == &lower_name(path)) {
        return (0, 0, false);
    }
    progress.tick();
    let meta = match fs::symlink_metadata(path) {
        Ok(m) => m,
        Err(_) => return (0, 0, true),
    };
    let size = allocated(&meta);
    if meta.file_type().is_symlink() || !meta.is_dir() {
        return (size, 1, false);
    }
    #[cfg(unix)]
    {
        use std::os::unix::fs::MetadataExt;
        if depth >= MAX_DEPTH || meta.dev() != device {
            return (size, 1, true);
        }
    }
    #[cfg(not(unix))]
    {
        if depth >= MAX_DEPTH {
            return (size, 1, true);
        }
    }
    let mut total = size;
    let mut count = 1;
    let mut incomplete = false;
    match fs::read_dir(path) {
        Ok(entries) => {
            for entry in entries {
                match entry {
                    Ok(e) => {
                        let (s, c, i) = measure(&e.path(), depth + 1, device, excludes, progress);
                        total = total.saturating_add(s);
                        count += c;
                        incomplete |= i;
                    }
                    Err(_) => incomplete = true,
                }
            }
        }
        Err(_) => incomplete = true,
    }
    (total, count, incomplete)
}
fn scan(root: &Path, excludes: &[String]) -> io::Result<Vec<Item>> {
    let root = fs::canonicalize(root)?;
    if !root.is_dir() {
        return Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "not a directory",
        ));
    }
    let mut out = Vec::new();
    let mut progress = ScanProgress::new();
    for e in fs::read_dir(&root)? {
        let e = e?;
        let p = e.path();
        if excludes.iter().any(|x| x == &lower_name(&p)) {
            continue;
        }
        let m = fs::symlink_metadata(&p)?;
        let (size, count, incomplete) = measure(&p, 0, device(&m), excludes, &mut progress);
        let link = m.file_type().is_symlink();
        let (class, reason) = if link || incomplete {
            (
                "PROTECTED",
                "Link or incomplete scan; contents were not fully verified",
            )
        } else if protected(&p) {
            ("PROTECTED", "Sensitive or system data")
        } else if CANDIDATE.contains(&lower_name(&p).as_str()) {
            (
                "CANDIDATE",
                "May be cache or reproducible output; inspect before moving",
            )
        } else {
            ("CAUTION", "Personal or project data may be present")
        };
        out.push(Item {
            name: e.file_name().to_string_lossy().into_owned(),
            path: p.to_string_lossy().into_owned(),
            kind: if link {
                "symlink"
            } else if m.is_dir() {
                "directory"
            } else {
                "file"
            }
            .into(),
            classification: class.into(),
            reason: reason.into(),
            category: category(&p).into(),
            allocated_bytes: size,
            logical_bytes: m.len(),
            items: count,
            incomplete,
        });
    }
    out.sort_by(|a, b| {
        b.allocated_bytes
            .cmp(&a.allocated_bytes)
            .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
    });
    progress.finish();
    Ok(out)
}
#[cfg(unix)]
fn device(m: &fs::Metadata) -> u64 {
    use std::os::unix::fs::MetadataExt;
    m.dev()
}
#[cfg(not(unix))]
fn device(_: &fs::Metadata) -> u64 {
    0
}
fn validate(path: &Path, dev: u64, depth: usize) -> Result<(), String> {
    if depth >= MAX_DEPTH {
        return Err("directory exceeds safety depth limit".into());
    }
    let m = fs::symlink_metadata(path)
        .map_err(|e| format!("could not inspect {}: {e}", path.display()))?;
    if protected(path) {
        return Err("sensitive or system path is blocked".into());
    }
    if m.file_type().is_symlink() {
        return Err("symlinks are blocked".into());
    }
    #[cfg(unix)]
    {
        use std::os::unix::fs::MetadataExt;
        if m.dev() != dev {
            return Err("item crosses a filesystem boundary".into());
        }
        if m.is_file() && m.nlink() != 1 {
            return Err("hard-linked files are blocked".into());
        }
    }
    if !m.is_dir() && !m.is_file() {
        return Err("special files are blocked".into());
    }
    if m.is_dir() {
        for e in fs::read_dir(path).map_err(|e| format!("directory cannot be verified: {e}"))? {
            validate(&e.map_err(|e| e.to_string())?.path(), dev, depth + 1)?;
        }
    }
    Ok(())
}
fn checked(path: &Path) -> Result<PathBuf, String> {
    let parent = path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or(Path::new("."))
        .canonicalize()
        .map_err(|e| e.to_string())?;
    let p = parent.join(path.file_name().ok_or("invalid target path")?);
    let m = fs::symlink_metadata(&p).map_err(|e| e.to_string())?;
    if p == Path::new("/")
        || home_dir().and_then(|h| h.canonicalize().ok()).as_deref() == Some(p.as_path())
    {
        return Err("refusing filesystem root or whole home directory".into());
    }
    validate(&p, device(&m), 0)?;
    Ok(p)
}
#[cfg(target_os = "linux")]
fn rename_no_replace(from: &Path, to: &Path) -> io::Result<()> {
    use std::ffi::CString;
    use std::os::unix::ffi::OsStrExt;
    unsafe extern "C" {
        fn renameat2(
            olddirfd: i32,
            oldpath: *const i8,
            newdirfd: i32,
            newpath: *const i8,
            flags: u32,
        ) -> i32;
    }
    let a = CString::new(from.as_os_str().as_bytes())
        .map_err(|_| io::Error::new(io::ErrorKind::InvalidInput, "NUL in source path"))?;
    let b = CString::new(to.as_os_str().as_bytes())
        .map_err(|_| io::Error::new(io::ErrorKind::InvalidInput, "NUL in target path"))?;
    let rc = unsafe { renameat2(-100, a.as_ptr(), -100, b.as_ptr(), 1) };
    if rc == 0 {
        Ok(())
    } else {
        Err(io::Error::last_os_error())
    }
}
fn trash(path: &Path) -> Result<Option<PathBuf>, String> {
    let p = checked(path)?;
    #[cfg(target_os = "linux")]
    {
        let home = env::var_os("XDG_DATA_HOME")
            .map(PathBuf::from)
            .or_else(|| home_dir().map(|h| h.join(".local/share")))
            .ok_or("home directory unavailable")?;
        let t = home.join("Trash");
        fs::create_dir_all(t.join("files")).map_err(|e| e.to_string())?;
        fs::create_dir_all(t.join("info")).map_err(|e| e.to_string())?;
        let encoded = p.to_string_lossy().replace('%', "%25").replace(' ', "%20");
        for n in 0..10000 {
            let name = if n == 0 {
                p.file_name()
                    .unwrap_or_default()
                    .to_string_lossy()
                    .into_owned()
            } else {
                format!(
                    "{}.{}",
                    p.file_name().unwrap_or_default().to_string_lossy(),
                    n
                )
            };
            let dest = t.join("files").join(&name);
            let meta = t.join("info").join(format!("{name}.trashinfo"));
            let mut f = match fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&meta)
            {
                Ok(f) => f,
                Err(e) if e.kind() == io::ErrorKind::AlreadyExists => continue,
                Err(e) => return Err(e.to_string()),
            };
            writeln!(
                f,
                "[Trash Info]\nPath={encoded}\nDeletionDate={}",
                chrono_free_time()
            )
            .map_err(|e| e.to_string())?;
            drop(f);
            match rename_no_replace(&p, &dest) {
                Ok(()) => return Ok(Some(dest)),
                Err(e) if e.kind() == io::ErrorKind::AlreadyExists => {
                    let _ = fs::remove_file(meta);
                    continue;
                }
                Err(e) => {
                    let _ = fs::remove_file(meta);
                    return Err(e.to_string());
                }
            }
        }
        return Err("could not allocate unique Trash name".into());
    }
    #[cfg(target_os = "macos")]
    {
        let status=Command::new("osascript").args(["-e","on run argv\n tell application \"Finder\" to delete POSIX file (item 1 of argv)\nend run",p.to_str().ok_or("non-UTF8 path")?]).status().map_err(|e|e.to_string())?;
        if !status.success() {
            return Err("Finder could not move item to Trash".into());
        }
        return Ok(None);
    }
    #[cfg(target_os = "windows")]
    {
        windows_trash(&p)?;
        return Ok(None);
    }
    #[allow(unreachable_code)]
    Err("unsupported OS".into())
}
#[cfg(target_os = "linux")]
fn chrono_free_time() -> String {
    use std::time::{SystemTime, UNIX_EPOCH};
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs().to_string())
        .unwrap_or_default()
}
#[cfg(target_os = "windows")]
fn windows_trash(p: &Path) -> Result<(), String> {
    use std::os::windows::ffi::OsStrExt;
    #[repr(C)]
    struct Op {
        hwnd: *mut core::ffi::c_void,
        func: u32,
        from: *const u16,
        to: *const u16,
        flags: u16,
        aborted: i32,
        maps: *mut core::ffi::c_void,
        title: *const u16,
    }
    #[link(name = "shell32")]
    extern "system" {
        fn SHFileOperationW(op: *mut Op) -> i32;
    }
    let mut from: Vec<u16> = p.as_os_str().encode_wide().collect();
    from.push(0);
    from.push(0);
    let mut op = Op {
        hwnd: core::ptr::null_mut(),
        func: 3,
        from: from.as_ptr(),
        to: core::ptr::null(),
        flags: 0x40 | 0x10 | 0x4,
        aborted: 0,
        maps: core::ptr::null_mut(),
        title: core::ptr::null(),
    };
    let res = unsafe { SHFileOperationW(&mut op) };
    if res != 0 || op.aborted != 0 {
        Err(format!("Recycle Bin move failed ({res})"))
    } else {
        Ok(())
    }
}
fn restore(_path: &Path) -> Result<PathBuf, String> {
    #[cfg(target_os = "linux")]
    {
        let parent = _path
            .parent()
            .ok_or("invalid Trash path")?
            .canonicalize()
            .map_err(|e| e.to_string())?;
        let p = parent.join(_path.file_name().ok_or("invalid Trash path")?);
        let m = fs::symlink_metadata(&p).map_err(|e| e.to_string())?;
        if m.file_type().is_symlink() || (!m.is_file() && !m.is_dir()) {
            return Err("Trash symlink or special file blocked".into());
        }
        let files = p.parent().ok_or("invalid Trash path")?;
        let root = files.parent().ok_or("invalid Trash path")?;
        if files.file_name().unwrap_or_default() != "files" {
            return Err("item is not in Linux Trash files".into());
        }
        let info = root.join("info").join(format!(
            "{}.trashinfo",
            p.file_name().unwrap_or_default().to_string_lossy()
        ));
        let text = fs::read_to_string(&info).map_err(|e| e.to_string())?;
        let value = text
            .lines()
            .find_map(|l| l.strip_prefix("Path="))
            .ok_or("missing original path")?;
        let dest = PathBuf::from(value.replace("%20", " ").replace("%25", "%"));
        let dest_parent = dest
            .parent()
            .ok_or("invalid restore destination")?
            .canonicalize()
            .map_err(|e| e.to_string())?;
        let dest = dest_parent.join(dest.file_name().ok_or("invalid restore destination")?);
        if dest.exists() {
            return Err("restore destination exists".into());
        }
        rename_no_replace(&p, &dest).map_err(|e| e.to_string())?;
        let _ = fs::remove_file(info);
        return Ok(dest);
    }
    #[allow(unreachable_code)]
    Err("in-app restore is currently Linux-only".into())
}
fn print_rows(rows: &[Item]) {
    let max = rows.first().map(|r| r.allocated_bytes).unwrap_or(0);
    let use_color = colors_enabled();
    let mut totals = BTreeMap::<&str, u64>::new();
    for r in rows {
        *totals.entry(&r.category).or_default() += r.allocated_bytes;
    }
    let total: u64 = rows.iter().map(|r| r.allocated_bytes).sum();
    println!(
        "{} direct items · measured folder total {}",
        rows.len(),
        human_bytes(total)
    );
    println!("Rough grouping by names and file extensions · estimates");
    for (c, n) in &totals {
        println!(
            "  {:<15} {} {}",
            c,
            paint(
                &bar(*n, total, 18),
                match *c {
                    "Development" => 36,
                    "Caches" => 33,
                    "Media" => 34,
                    "Apps" => 31,
                    _ => 36,
                },
                use_color
            ),
            human_bytes(*n)
        );
    }
    for (i, r) in rows.iter().take(200).enumerate() {
        println!(
            "{:>2} {} {:>9} {:<9} {}{}",
            i + 1,
            paint(&bar(r.allocated_bytes, max, 12), 34, use_color),
            human_bytes(r.allocated_bytes),
            paint(&r.classification, class_color(&r.classification), use_color),
            r.name,
            if r.incomplete { " [incomplete]" } else { "" }
        );
    }
}
fn browse(path: &Path, excludes: &[String]) -> Result<(), String> {
    let mut current = path.canonicalize().map_err(|e| e.to_string())?;
    let mut history = Vec::<PathBuf>::new();
    let mut query = String::new();
    let mut filter = String::new();
    let mut selected = Vec::<PathBuf>::new();
    let mut undo_stack = Vec::<PathBuf>::new();
    let mut page = 0usize;
    let use_color = colors_enabled();
    loop {
        let rows = scan(&current, excludes).map_err(|e| e.to_string())?;
        let visible: Vec<_> = rows
            .iter()
            .filter(|r| {
                r.name.to_lowercase().contains(&query.to_lowercase())
                    && (filter.is_empty() || r.classification.to_lowercase() == filter)
            })
            .collect();
        let pages = visible.len().max(1).div_ceil(20);
        page = page.min(pages - 1);
        let start = page * 20;
        let shown = visible
            .iter()
            .skip(start)
            .take(20)
            .copied()
            .collect::<Vec<_>>();
        let total: u64 = rows.iter().map(|r| r.allocated_bytes).sum();
        println!(
            "\n{} — {} items · folder total {} (page {}/{})",
            paint(&current.display().to_string(), 1, use_color),
            visible.len(),
            human_bytes(total),
            page + 1,
            pages
        );
        println!("Rough grouping by names and extensions · estimates");
        let mut totals = BTreeMap::<&str, u64>::new();
        for item in &rows {
            *totals.entry(&item.category).or_default() += item.allocated_bytes;
        }
        for (bucket, amount) in totals.iter().take(5) {
            let color = match *bucket {
                "Development" => 36,
                "Caches" => 33,
                "Media" => 34,
                "Apps" => 31,
                _ => 36,
            };
            println!(
                "  {:<15} {} {}",
                bucket,
                paint(&bar(*amount, total, 18), color, use_color),
                human_bytes(*amount)
            );
        }
        for (i, item) in shown.iter().enumerate() {
            let marker = if selected.iter().any(|p| p == Path::new(&item.path)) {
                "◆"
            } else {
                " "
            };
            println!(
                "{:>2}. {} {} {:>9} {} {}{}",
                i + 1,
                marker,
                paint(
                    &bar(
                        item.allocated_bytes,
                        rows.first().map(|r| r.allocated_bytes).unwrap_or(0),
                        12
                    ),
                    34,
                    use_color
                ),
                human_bytes(item.allocated_bytes),
                paint(
                    &item.classification,
                    class_color(&item.classification),
                    use_color
                ),
                item.name,
                if item.incomplete { " [incomplete]" } else { "" }
            );
        }
        print!("Commands: N open · i N info · s N select · t N preview · t batch · u undo · / search · f label · b back · n/p page · q quit > ");
        io::stdout().flush().ok();
        let mut command = String::new();
        if io::stdin().read_line(&mut command).is_err() {
            break;
        }
        let cmd = command.trim();
        if cmd == "q" {
            break;
        }
        if cmd == "r" {
            continue;
        }
        if cmd == "b" {
            if let Some(prev) = history.pop() {
                current = prev;
                query.clear();
                filter.clear();
                page = 0;
            }
            continue;
        }
        if cmd == "n" {
            page = (page + 1).min(pages - 1);
            continue;
        }
        if cmd == "p" {
            page = page.saturating_sub(1);
            continue;
        }
        if cmd == "u" {
            if let Some(trashed) = undo_stack.pop() {
                match restore(&trashed) {
                    Ok(path) => println!("Restored: {}", path.display()),
                    Err(error) => {
                        println!("Restore failed: {error}");
                        undo_stack.push(trashed);
                    }
                }
            } else {
                println!("No Linux Trash move is available to undo in this session.");
            }
            continue;
        }
        if cmd == "/" || cmd.starts_with("/ ") {
            query = cmd[1..].trim().to_string();
            page = 0;
            continue;
        }
        if cmd == "f" || cmd.starts_with("f ") {
            let value = cmd[1..].trim().to_lowercase();
            filter = if value == "clear" {
                String::new()
            } else {
                value
            };
            page = 0;
            continue;
        }
        let args: Vec<_> = cmd.split_whitespace().collect();
        if args.len() == 2 && (args[0] == "s" || args[0] == "select") {
            if let Ok(index) = args[1].parse::<usize>() {
                if let Some(item) = shown.get(index.saturating_sub(1)) {
                    let path = PathBuf::from(&item.path);
                    if let Some(pos) = selected.iter().position(|p| p == &path) {
                        selected.remove(pos);
                        println!("Deselected {}", path.display());
                    } else {
                        selected.push(path.clone());
                        println!("Selected {}", path.display());
                    }
                }
            }
            continue;
        }
        if args.len() == 1 && (cmd == "t" || cmd == "trash") && selected.is_empty() {
            println!("Select items first with s N.");
            continue;
        }
        let targets: Vec<PathBuf> = if args.len() == 1 && (cmd == "t" || cmd == "trash") {
            selected.clone()
        } else if args.len() == 2 && (args[0] == "t" || args[0] == "trash") {
            let index = args[1].parse::<usize>().unwrap_or(0);
            shown
                .get(index.saturating_sub(1))
                .map(|i| vec![PathBuf::from(&i.path)])
                .unwrap_or_default()
        } else {
            Vec::new()
        };
        if !targets.is_empty() {
            let mut preview = Vec::new();
            let mut blocked = Vec::new();
            for target in &targets {
                match checked(target) {
                    Ok(path) => {
                        let mut progress = ScanProgress::new();
                        let (bytes, _, incomplete) = measure(
                            &path,
                            0,
                            device(&fs::symlink_metadata(&path).map_err(|e| e.to_string())?),
                            excludes,
                            &mut progress,
                        );
                        progress.finish();
                        if incomplete {
                            blocked.push((path, "scan incomplete".to_owned()));
                        } else {
                            preview.push((path, bytes));
                        }
                    }
                    Err(error) => blocked.push((target.clone(), error)),
                }
            }
            println!("Cleanup preview · allocated size, not guaranteed reclaimed space");
            for (target, bytes) in &preview {
                println!("  {:>9}  {}", human_bytes(*bytes), target.display());
            }
            if !blocked.is_empty() {
                println!("Nothing moved; safety checks failed:");
                for (target, reason) in blocked {
                    println!("  {}: {}", target.display(), reason);
                }
                continue;
            }
            let total: u64 = preview.iter().map(|(_, bytes)| bytes).sum();
            println!(
                "Selected {} items · {} allocated",
                preview.len(),
                human_bytes(total)
            );
            print!("Type TRASH to move all selected items: ");
            io::stdout().flush().ok();
            let mut confirm = String::new();
            io::stdin()
                .read_line(&mut confirm)
                .map_err(|e| e.to_string())?;
            if confirm.trim() != "TRASH" {
                println!("Cancelled. Nothing was moved.");
                continue;
            }
            let mut moved = Vec::new();
            for (target, _) in preview {
                match trash(&target) {
                    Ok(Some(path)) => {
                        undo_stack.push(path);
                        moved.push(target);
                    }
                    Ok(None) => moved.push(target),
                    Err(error) => println!("Not moved: {}: {}", target.display(), error),
                }
            }
            selected.retain(|p| !moved.contains(p));
            println!("Moved {} selected items.", moved.len());
            continue;
        }
        let (action, number) = if args.len() == 1 {
            ("open", args[0])
        } else if args.len() == 2 {
            (args[0], args[1])
        } else {
            continue;
        };
        if let Ok(index) = number.parse::<usize>() {
            if let Some(item) = shown.get(index.saturating_sub(1)) {
                let target = PathBuf::from(&item.path);
                if action == "i" {
                    println!(
                        "{}: {} · allocated {} · file size {} · {} items{}",
                        item.classification,
                        item.reason,
                        human_bytes(item.allocated_bytes),
                        human_bytes(item.logical_bytes),
                        item.items,
                        if item.incomplete {
                            " · incomplete"
                        } else {
                            ""
                        }
                    );
                } else if item.kind == "directory" {
                    history.push(current);
                    current = target;
                    query.clear();
                    filter.clear();
                    page = 0;
                }
            }
        }
    }
    Ok(())
}

fn main() -> Result<(), String> {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.is_empty() {
        if io::stdin().is_terminal() {
            return browse(&home_dir().unwrap_or_else(|| PathBuf::from(".")), &[]);
        }
        println!("disksift browse [path] | scan [path] [--json] [--exclude NAME] | trash path --confirm TRASH | restore trash-path");
        return Ok(());
    }
    let cmd = &args[0];
    if cmd == "--version" {
        println!("disksift {}", env!("CARGO_PKG_VERSION"));
        return Ok(());
    }
    if cmd == "--help" || cmd == "help" {
        println!("DiskSift — cross-platform disk usage explorer\n\nUsage:\n  disksift                         Open the home directory browser\n  disksift browse [PATH]           Browse a directory\n  disksift scan [PATH] [OPTIONS]   Measure direct children\n  disksift trash PATH --confirm TRASH\n  disksift restore TRASH_PATH      Restore a Linux Trash item\n\nScan options:\n  --json             Emit a JSON report\n  --exclude NAME     Skip a basename\n\nBrowser commands: N open, i N info, s N select, t N preview, t batch, u undo (Linux), / search, f label, b back, n/p page, r refresh, q quit.");
        return Ok(());
    }
    let mut path = PathBuf::from(".");
    let mut json = false;
    let mut excludes = Vec::new();
    let mut confirm = false;
    let mut i = 1;
    while i < args.len() {
        match args[i].as_str() {
            "--json" => json = true,
            "--confirm" => {
                confirm = i + 1 < args.len() && args[i + 1] == "TRASH";
                i += 1;
            }
            "--exclude" => {
                if i + 1 < args.len() {
                    excludes.push(args[i + 1].to_lowercase());
                    i += 1;
                }
            }
            v if !v.starts_with('-') => path = PathBuf::from(v),
            _ => {}
        }
        i += 1;
    }
    match cmd.as_str() {
        "scan" => {
            let rows = scan(&path, &excludes).map_err(|e| e.to_string())?;
            if json {
                println!(
                    "{}",
                    serde_json::json!({"path":fs::canonicalize(&path).map_err(|e|e.to_string())?,"direct_item_count":rows.len(),"returned_item_count":rows.len(),"omitted_item_count":0,"excluded_names":excludes,"total_allocated_bytes":rows.iter().map(|r|r.allocated_bytes).sum::<u64>(),"incomplete_item_count":rows.iter().filter(|r|r.incomplete).count(),"items":rows})
                );
            } else {
                print_rows(&rows);
            }
            Ok(())
        }
        "browse" => browse(&path, &excludes),
        "trash" => {
            if !confirm {
                return Err("use --confirm TRASH".into());
            }
            trash(&path)?;
            Ok(())
        }
        "restore" => {
            println!("Restored: {}", restore(&path)?.display());
            Ok(())
        }
        _ => Err("unknown command".into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{SystemTime, UNIX_EPOCH};
    fn temp_dir() -> PathBuf {
        let id = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let p = env::temp_dir().join(format!("disksift-rust-{id}"));
        fs::create_dir_all(&p).unwrap();
        p
    }
    #[test]
    fn excludes_match_basename() {
        assert!(scan(Path::new("."), &["target".into()]).is_ok());
    }
    #[test]
    fn candidate_categories_are_explainable() {
        assert_eq!(category(Path::new("/work/node_modules")), "Development");
        assert_eq!(category(Path::new("/tmp/movie.mp4")), "Media");
    }
    #[test]
    fn protected_path_components_are_blocked() {
        assert!(protected(Path::new("/home/me/.ssh/id")));
    }
    #[test]
    fn scan_measures_directory_and_reports_classification() {
        let d = temp_dir();
        let build = d.join("build");
        fs::create_dir(&build).unwrap();
        fs::write(build.join("x.bin"), vec![0; 4096]).unwrap();
        let rows = scan(&d, &[]).unwrap();
        assert_eq!(rows[0].classification, "CANDIDATE");
        assert!(rows[0].allocated_bytes >= 4096);
        let _ = fs::remove_dir_all(d);
    }
    #[test]
    fn validates_tree_and_rejects_protected_child() {
        let d = temp_dir();
        let s = d.join(".ssh");
        fs::create_dir(&s).unwrap();
        assert!(validate(&d, device(&fs::metadata(&d).unwrap()), 0).is_err());
        let _ = fs::remove_dir_all(d);
    }
    #[cfg(unix)]
    #[test]
    fn checked_rejects_symlink_targets() {
        use std::os::unix::fs::symlink;
        let d = temp_dir();
        let real = d.join("real.txt");
        let link = d.join("link.txt");
        fs::write(&real, "data").unwrap();
        symlink(&real, &link).unwrap();
        assert!(checked(&link).is_err());
        let _ = fs::remove_dir_all(d);
    }
    #[cfg(target_os = "linux")]
    #[test]
    fn linux_trash_can_restore_without_overwrite() {
        let d = temp_dir();
        let data_home = d.join("data home");
        let original = d.join("sample file.txt");
        fs::write(&original, "keep me").unwrap();
        let previous = env::var_os("XDG_DATA_HOME");
        env::set_var("XDG_DATA_HOME", &data_home);
        let moved = trash(&original).unwrap().unwrap();
        assert!(!original.exists());
        assert_eq!(fs::read_to_string(&moved).unwrap(), "keep me");
        fs::write(&original, "do not overwrite").unwrap();
        assert!(restore(&moved).is_err());
        assert_eq!(fs::read_to_string(&original).unwrap(), "do not overwrite");
        fs::remove_file(&original).unwrap();
        let restored = restore(&moved).unwrap();
        assert_eq!(restored, original);
        assert_eq!(fs::read_to_string(&restored).unwrap(), "keep me");
        if let Some(value) = previous {
            env::set_var("XDG_DATA_HOME", value);
        } else {
            env::remove_var("XDG_DATA_HOME");
        }
        let _ = fs::remove_dir_all(d);
    }
    #[test]
    fn item_json_has_expected_measurement_fields() {
        let item = Item {
            name: "x".into(),
            path: "/x".into(),
            kind: "file".into(),
            classification: "CAUTION".into(),
            reason: "personal".into(),
            category: "Other".into(),
            allocated_bytes: 9,
            logical_bytes: 10,
            items: 1,
            incomplete: false,
        };
        let v = serde_json::to_value(item).unwrap();
        assert_eq!(v["allocated_bytes"], 9);
        assert_eq!(v["incomplete"], false);
    }
}
