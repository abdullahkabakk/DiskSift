#!/usr/bin/env python3
"""Portable DiskSift scan/report and guarded trash commands.

This stdlib implementation is the cross-platform entry point in transition.
It never follows symlinks while scanning. Trash operations validate the target
again immediately before handing it to the operating system.
"""
from __future__ import annotations

import argparse
import json
import os
import platform
import shutil
import stat
import subprocess
import sys
import time
import urllib.parse
import ctypes
import ctypes.util
from pathlib import Path

MAX_DEPTH = 64
MAX_ITEMS = 200
PROTECTED_NAMES = {".ssh", ".gnupg", ".aws", ".azure", ".kube", ".config", ".git", ".svn", ".hg", "library", "system", "windows", "program files"}
CANDIDATE_NAMES = {".cache", "caches", "node_modules", "__pycache__", "deriveddata", "build", "dist"}
ANSI = {"cyan": "\033[36m", "yellow": "\033[33m", "red": "\033[31m", "blue": "\033[34m", "reset": "\033[0m", "bold": "\033[1m"}
CATEGORY_COLORS = {"Development": "cyan", "Caches": "yellow", "Media": "blue", "Apps": "red", "Personal files": "cyan", "Other": "blue"}


def color_enabled(stream=sys.stdout) -> bool:
    return bool(getattr(stream, "isatty", lambda: False)()) and "NO_COLOR" not in os.environ and os.environ.get("TERM") != "dumb"


def paint(text: str, color: str, enabled: bool) -> str:
    if not enabled:
        return text
    return f"{ANSI[color]}{text}{ANSI['reset']}"


def human_bytes(value: int) -> str:
    units = ("B", "KB", "MB", "GB", "TB", "PB")
    amount = float(value)
    unit = units[0]
    for unit in units:
        if amount < 1024 or unit == units[-1]:
            break
        amount /= 1024
    return f"{amount:.1f} {unit}" if unit != "B" else f"{value} B"


def label_color(label: str) -> str:
    return {"PROTECTED": "red", "CAUTION": "yellow", "CANDIDATE": "cyan"}.get(label, "blue")


def size_bar(value: int, maximum: int, width: int = 12) -> str:
    if maximum <= 0 or value <= 0:
        filled = 0
    else:
        filled = max(1, min(width, round(width * value / maximum)))
    return "█" * filled + "░" * (width - filled)


def allocated(st: os.stat_result) -> int:
    blocks = getattr(st, "st_blocks", None)
    return blocks * 512 if blocks is not None else st.st_size


def measure(path: Path, depth: int = 0, root_device: int | None = None, *, excludes: frozenset[str] = frozenset(), progress=None) -> tuple[int, int, bool]:
    """Return allocated bytes, descendant count, incomplete; don't follow links."""
    if path.name.casefold() in excludes:
        return 0, 0, False
    if progress is not None:
        progress.tick()
    try:
        st = path.lstat()
    except OSError:
        return 0, 0, True
    if stat.S_ISLNK(st.st_mode):
        return allocated(st), 1, False
    if not stat.S_ISDIR(st.st_mode):
        return allocated(st), 1, False
    if depth >= MAX_DEPTH or (root_device is not None and st.st_dev != root_device):
        return allocated(st), 1, True
    device = st.st_dev if root_device is None else root_device
    size, count, incomplete = allocated(st), 1, False
    try:
        with os.scandir(path) as entries:
            for entry in entries:
                child_size, child_count, child_incomplete = measure(Path(entry.path), depth + 1, device, excludes=excludes, progress=progress)
                size += child_size
                count += child_count
                incomplete |= child_incomplete
    except OSError:
        incomplete = True
    return size, count, incomplete


class ScanProgress:
    def __init__(self):
        self.visited = 0
        self.last_print = time.monotonic()

    def tick(self) -> None:
        self.visited += 1
        now = time.monotonic()
        if now - self.last_print >= 0.4:
            print(f"\rScanning… {self.visited:,} filesystem items (Ctrl+C to cancel)", end="", file=sys.stderr, flush=True)
            self.last_print = now

    def finish(self) -> None:
        if self.visited and sys.stderr.isatty():
            print(f"\rScan complete · {self.visited:,} filesystem items" + " " * 20, file=sys.stderr)


def scan(path: Path, excludes: set[str] | None = None, *, show_progress: bool = False) -> list[dict]:
    root = path.resolve(strict=True)
    if not root.is_dir():
        raise ValueError(f"Not a directory: {root}")
    rows = []
    excluded_names = frozenset(name.casefold() for name in (excludes or set()))
    progress = ScanProgress() if show_progress and sys.stderr.isatty() else None
    with os.scandir(root) as entries:
        for entry in entries:
            if entry.name.casefold() in excluded_names:
                continue
            p = Path(entry.path)
            size, count, incomplete = measure(p, excludes=excluded_names, progress=progress)
            st = p.lstat()
            label, reason = classify(p, st, incomplete)
            rows.append({"name": entry.name, "path": str(p), "kind": "directory" if stat.S_ISDIR(st.st_mode) else "symlink" if stat.S_ISLNK(st.st_mode) else "file", "classification": label, "reason": reason, "category": category(p), "allocated_bytes": size, "logical_bytes": st.st_size, "items": count, "incomplete": incomplete})
    rows.sort(key=lambda row: (-row["allocated_bytes"], row["name"].casefold()))
    if progress is not None:
        progress.finish()
    return rows


def classify(path: Path, st: os.stat_result, incomplete: bool) -> tuple[str, str]:
    parts = {part.casefold() for part in path.parts}
    if stat.S_ISLNK(st.st_mode) or incomplete:
        return "PROTECTED", "Link or incomplete scan; contents were not fully verified"
    if parts & PROTECTED_NAMES:
        return "PROTECTED", "Sensitive or system data"
    if path.name.casefold() in CANDIDATE_NAMES:
        return "CANDIDATE", "May be cache or reproducible output; inspect before moving"
    return "CAUTION", "Personal or project data may be present"


def category(path: Path) -> str:
    """Return a rough, explainable grouping based on names and extensions."""
    parts = {part.casefold() for part in path.parts}
    name = path.name.casefold()
    extension = path.suffix.casefold()
    if parts & {"node_modules", "deriveddata", ".gradle", ".m2", ".npm", ".venv", "venv"} or name in {"build", "dist", ".next", "__pycache__"}:
        return "Development"
    if name in {".cache", "caches", "cache", "logs", "tmp", "temp"}:
        return "Caches"
    if extension in {".mp4", ".mov", ".mkv", ".avi", ".wav", ".mp3", ".flac", ".psd", ".raw", ".jpg", ".jpeg", ".png", ".heic"}:
        return "Media"
    if name in {"applications", "program files", "program files (x86)", "library", "appdata"} or extension in {".app", ".exe", ".dmg", ".pkg", ".msi"}:
        return "Apps"
    if extension in {".pdf", ".doc", ".docx", ".xls", ".xlsx", ".ppt", ".pptx", ".txt", ".md", ".zip", ".7z", ".tar", ".gz"}:
        return "Personal files"
    return "Other"


def category_totals(rows: list[dict]) -> list[tuple[str, int]]:
    totals: dict[str, int] = {}
    for row in rows:
        bucket = row.get("category") or category(Path(row["path"]))
        totals[bucket] = totals.get(bucket, 0) + row["allocated_bytes"]
    return sorted(totals.items(), key=lambda item: (-item[1], item[0]))


def validate_tree(path: Path, device: int, depth: int = 0) -> tuple[bool, str]:
    if depth >= MAX_DEPTH:
        return False, "Directory tree exceeds the safety depth limit"
    try:
        st = path.lstat()
    except OSError as error:
        return False, f"Could not inspect {path}: {error}"
    if st.st_dev != device:
        return False, "Item crosses a filesystem boundary"
    if path.name.casefold() in PROTECTED_NAMES:
        return False, f"Sensitive or system path is blocked: {path.name}"
    if stat.S_ISLNK(st.st_mode):
        return False, "Symlinks are blocked"
    if stat.S_ISREG(st.st_mode):
        if st.st_nlink != 1:
            return False, "Hard-linked files are blocked"
        return True, ""
    if not stat.S_ISDIR(st.st_mode):
        return False, "Special files are blocked"
    try:
        with os.scandir(path) as entries:
            for entry in entries:
                ok, reason = validate_tree(Path(entry.path), device, depth + 1)
                if not ok:
                    return False, reason
    except OSError as error:
        return False, f"Directory cannot be completely verified: {error}"
    return True, ""


def mount_top(path: Path, device: int) -> Path:
    top = path.parent
    while top.parent != top:
        try:
            if top.parent.stat().st_dev != device:
                break
        except OSError:
            break
        top = top.parent
    return top


def no_replace_rename(source: Path, target: Path) -> None:
    libc = ctypes.CDLL(ctypes.util.find_library("c") or None, use_errno=True)
    renameat2 = getattr(libc, "renameat2", None)
    if renameat2 is None:
        raise OSError("Atomic no-replace rename is unavailable; item was not moved")
    renameat2.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
    renameat2.restype = ctypes.c_int
    if renameat2(-100, os.fsencode(source), -100, os.fsencode(target), 1):  # RENAME_NOREPLACE
        code = ctypes.get_errno()
        raise OSError(code, os.strerror(code), str(source))


def linux_trash(path: Path, device: int) -> Path:
    home = Path.home()
    data_home = Path(os.environ.get("XDG_DATA_HOME", home / ".local/share"))
    data_home.mkdir(parents=True, exist_ok=True)
    trash = data_home / "Trash"
    try:
        same_volume = trash.parent.stat().st_dev == device
    except OSError:
        same_volume = False
    if not same_volume:
        top = mount_top(path, device)
        shared = top / ".Trash"
        try:
            shared_st = shared.lstat()
            if stat.S_ISDIR(shared_st.st_mode) and shared_st.st_mode & stat.S_ISVTX:
                trash = shared / str(os.getuid())
            else:
                trash = top / f".Trash-{os.getuid()}"
        except OSError:
            trash = top / f".Trash-{os.getuid()}"
    if trash.is_symlink():
        raise OSError("Trash directory is a symbolic link; refusing to use it")
    trash.mkdir(mode=0o700, parents=True, exist_ok=True)
    if trash.is_symlink() or not trash.is_dir() or trash.stat().st_uid != os.getuid():
        raise OSError("Trash directory is not a private directory owned by the current user")
    files, info = trash / "files", trash / "info"
    for directory in (files, info):
        if directory.is_symlink():
            raise OSError(f"Trash subdirectory is a symbolic link: {directory}")
        directory.mkdir(mode=0o700, exist_ok=True)
        if directory.is_symlink() or not directory.is_dir() or directory.stat().st_uid != os.getuid():
            raise OSError(f"Trash subdirectory is not owned by the current user: {directory}")
    name = path.name
    for suffix in range(10000):
        dest = files / (name if suffix == 0 else f"{name}.{suffix}")
        info_path = info / f"{dest.name}.trashinfo"
        encoded = urllib.parse.quote(str(path), safe="/")
        content = f"[Trash Info]\nPath={encoded}\nDeletionDate={time.strftime('%Y-%m-%dT%H:%M:%S')}\n"
        try:
            fd = os.open(info_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        except FileExistsError:
            continue
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as stream:
                stream.write(content)
            no_replace_rename(path, dest)
            return dest
        except FileExistsError:
            info_path.unlink(missing_ok=True)
            continue
        except Exception:
            info_path.unlink(missing_ok=True)
            raise
    raise OSError("Could not allocate a unique Trash name")


def linux_restore(trashed_path: Path) -> Path:
    unresolved = trashed_path.expanduser().absolute()
    trashed = unresolved.parent.resolve(strict=True) / unresolved.name
    trashed_stat = trashed.lstat()
    if stat.S_ISLNK(trashed_stat.st_mode) or not (stat.S_ISREG(trashed_stat.st_mode) or stat.S_ISDIR(trashed_stat.st_mode)):
        raise ValueError("Refusing a symbolic link or special Trash item")
    files = trashed.parent
    trash_root = files.parent
    recognized_root = trash_root.name == "Trash" or trash_root.name.startswith(".Trash-") or (trash_root.parent.name == ".Trash" and trash_root.name == str(os.getuid()))
    if files.name != "files" or not recognized_root:
        raise ValueError("Path is not inside a recognized Linux Trash directory")
    info_path = trash_root / "info" / f"{trashed.name}.trashinfo"
    if info_path.is_symlink() or not info_path.is_file():
        raise ValueError("Trash metadata is missing or unsafe; item was not restored")
    encoded_path = next((line[5:] for line in info_path.read_text(encoding="utf-8").splitlines() if line.startswith("Path=")), None)
    if not encoded_path:
        raise ValueError("Original path is missing from Trash metadata")
    original = Path(urllib.parse.unquote(encoded_path))
    if not original.is_absolute():
        raise ValueError("Original path in Trash metadata is not absolute")
    parent = original.parent.resolve(strict=True)
    destination = parent / original.name
    if destination.exists() or destination.is_symlink():
        raise FileExistsError(f"Restore destination already exists: {destination}")
    no_replace_rename(trashed, destination)
    info_path.unlink(missing_ok=True)
    return destination


def windows_trash(path: Path) -> None:
    import ctypes
    from ctypes import wintypes
    class SHFILEOPSTRUCTW(ctypes.Structure):
        _fields_ = [("hwnd", wintypes.HWND), ("wFunc", wintypes.UINT), ("pFrom", wintypes.LPCWSTR), ("pTo", wintypes.LPCWSTR), ("fFlags", wintypes.WORD), ("fAnyOperationsAborted", wintypes.BOOL), ("hNameMappings", wintypes.LPVOID), ("lpszProgressTitle", wintypes.LPCWSTR)]
    # FO_DELETE + FOF_ALLOWUNDO; double NUL terminates the source list.
    source_buffer = ctypes.create_unicode_buffer(str(path) + "\0")
    op = SHFILEOPSTRUCTW(None, 3, ctypes.cast(source_buffer, wintypes.LPCWSTR), None, 0x0040 | 0x0010 | 0x0004, False, None, None)
    result = ctypes.windll.shell32.SHFileOperationW(ctypes.byref(op))
    if result or op.fAnyOperationsAborted:
        raise OSError(result or "operation aborted", "Windows Recycle Bin operation failed")


def mac_trash(path: Path) -> None:
    script = 'on run argv\n tell application "Finder" to delete POSIX file (item 1 of argv)\nend run'
    subprocess.run(["/usr/bin/osascript", "-e", script, str(path)], check=True, capture_output=True, text=True)


def checked_target(path: Path) -> tuple[Path, os.stat_result]:
    unresolved = path.expanduser().absolute()
    parent = unresolved.parent.resolve(strict=True)
    absolute = parent / unresolved.name
    st = absolute.lstat()
    if stat.S_ISLNK(st.st_mode) or not (stat.S_ISREG(st.st_mode) or stat.S_ISDIR(st.st_mode)):
        raise ValueError("Refusing symlinks and special files")
    if absolute == Path(absolute.anchor) or absolute == Path.home().resolve():
        raise ValueError("Refusing a filesystem root or the whole home directory")
    label, reason = classify(absolute, st, False)
    if label == "PROTECTED":
        raise ValueError(f"Blocked: {reason}")
    ok, reason = validate_tree(absolute, st.st_dev)
    if not ok:
        raise ValueError(f"Blocked: {reason}")
    return absolute, st


def trash(path: Path, confirmation: str) -> Path | None:
    absolute, st = checked_target(path)
    if confirmation != "TRASH":
        raise ValueError("Confirmation did not match. No item was moved.")
    # Recheck identity before platform handoff.
    now = absolute.lstat()
    if (st.st_dev, st.st_ino, stat.S_IFMT(st.st_mode)) != (now.st_dev, now.st_ino, stat.S_IFMT(now.st_mode)):
        raise ValueError("Item changed; scan again")
    ok, reason = validate_tree(absolute, st.st_dev)
    if not ok:
        raise ValueError(f"Blocked after recheck: {reason}")
    system = platform.system()
    if system == "Linux":
        result = linux_trash(absolute, st.st_dev)
        print(f"Moved to Trash: {result}")
        return result
    elif system == "Windows":
        windows_trash(absolute)
        print("Moved to the Recycle Bin. Restore it from Windows Recycle Bin.")
    elif system == "Darwin":
        mac_trash(absolute)
        print("Moved to Trash. Restore it from Finder's Trash.")
    else:
        raise OSError(f"Trash is unsupported on {system}")
    return None


def browse(start: Path, excludes: set[str] | None = None) -> int:
    current = start.expanduser().resolve(strict=True)
    history: list[Path] = []
    query = ""
    filter_name = ""
    page = 0
    page_size = 20
    use_color = color_enabled()
    selected_paths: set[str] = set()
    undo_stack: list[Path] = []
    while True:
        try:
            rows = scan(current, excludes, show_progress=True)
        except KeyboardInterrupt:
            print("\nScan cancelled.", file=sys.stderr)
            return 130
        visible = [row for row in rows if query.casefold() in row["name"].casefold() and (not filter_name or row["classification"].casefold() == filter_name)]
        pages = max(1, (len(visible) + page_size - 1) // page_size)
        page = min(page, pages - 1)
        start_at = page * page_size
        shown = visible[start_at:start_at + page_size]
        total = sum(row["allocated_bytes"] for row in rows)
        try:
            free = shutil.disk_usage(current).free
        except OSError:
            free = None
        headline = paint(f"\n{current}", "bold", use_color)
        summary = f"{len(visible)} items · folder total {human_bytes(total)}"
        if free is not None:
            summary += f" · volume free {human_bytes(free)}"
        print(f"{headline} — {summary} (page {page + 1}/{pages})")
        if rows:
            print(paint("Rough grouping by names · estimates", "bold", use_color))
            for bucket, amount in category_totals(rows)[:5]:
                bar = paint(size_bar(amount, total, 18), CATEGORY_COLORS.get(bucket, "blue"), use_color)
                print(f"  {bucket:<15} {bar} {human_bytes(amount):>9}")
        for number, row in enumerate(shown, 1):
            suffix = "/" if row["kind"] == "directory" else ""
            marker = " [incomplete]" if row["incomplete"] else ""
            klass = paint(f"{row['classification']:<9}", label_color(row["classification"]), use_color)
            bar = paint(size_bar(row["allocated_bytes"], rows[0]["allocated_bytes"] if rows else 0), "blue", use_color)
            selected = "◆ " if row["path"] in selected_paths else "  "
            print(f"{number:>2}. {selected}{bar} {human_bytes(row['allocated_bytes']):>9}  {klass} {row['name']}{suffix}{marker}")
        if not shown:
            print("No matching items.")
        print("Commands: number=open | i N=info | s N=select | t N=preview/move | t=move selected | u=undo Linux move | / text=search | f label | b/r/n/p | q")
        try:
            command = input("> ").strip()
        except (EOFError, KeyboardInterrupt):
            print()
            return 0
        if command == "q":
            return 0
        if command in {"u", "undo"}:
            if not undo_stack:
                print("No Linux Trash move is available to undo in this session.")
                continue
            try:
                restored = linux_restore(undo_stack[-1])
                undo_stack.pop()
                print(f"Restored: {restored}")
            except (OSError, ValueError) as error:
                print(f"Restore failed: {error}")
            continue
        if command == "b":
            if history:
                current = history.pop()
                query = filter_name = ""
                page = 0
            continue
        if command == "r":
            continue
        if command == "n":
            page = min(page + 1, pages - 1)
            continue
        if command == "p":
            page = max(page - 1, 0)
            continue
        if command == "/" or command.startswith("/ "):
            query = command[1:].strip()
            page = 0
            continue
        if command == "f" or command.startswith("f "):
            value = command[1:].strip().casefold()
            if value in {"", "clear"}:
                filter_name = ""
            elif value in {"candidate", "caution", "protected"}:
                filter_name = value
            else:
                print("Filter must be candidate, caution, protected, or clear.")
            page = 0
            continue
        pieces = command.split()
        action, number_text = ("open", pieces[0]) if len(pieces) == 1 and pieces[0].isdigit() else (pieces[0].casefold(), pieces[1]) if len(pieces) == 2 else (pieces[0].casefold(), "") if len(pieces) == 1 else ("", "")
        if action in {"t", "trash"} and not number_text:
            if not selected_paths:
                print("Select items first with s N.")
                continue
            targets = [Path(value) for value in sorted(selected_paths)]
            previews = []
            blocked = []
            for target in targets:
                try:
                    absolute, st = checked_target(target)
                    bytes_used, _, incomplete = measure(absolute)
                    if incomplete:
                        raise ValueError("scan is incomplete")
                    previews.append((absolute, bytes_used, category(absolute)))
                except (OSError, ValueError) as error:
                    blocked.append((target, str(error)))
            print("Cleanup preview · space is allocated size, not a guarantee of reclaimed space")
            for target, amount, bucket in previews:
                print(f"  {human_bytes(amount):>9}  {bucket:<15} {target}")
            if blocked:
                print("Nothing moved; some selected items failed safety checks:")
                for target, reason in blocked:
                    print(f"  {target}: {reason}")
                continue
            if not previews:
                print("No selected items remain.")
                selected_paths.clear()
                continue
            total_preview = sum(amount for _, amount, _ in previews)
            print(f"Selected {len(previews)} items · {human_bytes(total_preview)} allocated")
            try:
                confirmation = input("Type TRASH to move all selected items to the OS Trash: ")
                if confirmation != "TRASH":
                    print("Cancelled. Nothing was moved.")
                    continue
                moved = []
                failed = []
                for target, _, _ in previews:
                    try:
                        moved_path = trash(target, "TRASH")
                        if moved_path is not None:
                            undo_stack.append(moved_path)
                        moved.append(str(target))
                    except (OSError, ValueError, subprocess.SubprocessError) as error:
                        failed.append((target, str(error)))
                selected_paths.difference_update(moved)
                print(f"Moved {len(moved)} of {len(previews)} selected items.")
                for target, reason in failed:
                    print(f"  Not moved: {target}: {reason}")
            except (EOFError, KeyboardInterrupt):
                print("Cancelled. Nothing was moved.")
            continue
        if not number_text.isdigit() or not (1 <= int(number_text) <= len(shown)):
            if action in {"s", "select"} and not number_text:
                print("Use s followed by a visible item number.")
                continue
            print("Enter a number from the visible list.")
            continue
        row = shown[int(number_text) - 1]
        selected = Path(row["path"])
        if action in {"s", "select"}:
            if row["path"] in selected_paths:
                selected_paths.remove(row["path"])
                print(f"Deselected {selected}")
            else:
                selected_paths.add(row["path"])
                print(f"Selected {selected}")
            continue
        if action in {"i", "info"}:
                klass = paint(row["classification"], label_color(row["classification"]), use_color)
                print(f"{klass}: {row['reason']}\nOn disk: {human_bytes(row['allocated_bytes'])}; file size: {human_bytes(row['logical_bytes'])}; items: {row['items']}; incomplete: {row['incomplete']}")
        elif action in {"t", "trash"}:
            print(f"Cleanup preview · allocated size {human_bytes(row['allocated_bytes'])}; file size {human_bytes(row['logical_bytes'])}")
            print(f"Classification: {row['classification']} · {row['reason']}")
            print(f"Target: {selected}\nSpace is not guaranteed to be reclaimed until the OS Trash is emptied.")
            try:
                confirmation = input("Type TRASH to move to the OS Trash: ")
                moved_path = trash(selected, confirmation)
                if moved_path is not None:
                    undo_stack.append(moved_path)
            except (OSError, ValueError, subprocess.SubprocessError) as error:
                print(f"Blocked or failed: {error}")
        elif action == "open" and row["kind"] == "directory":
            history.append(current)
            current = selected.resolve(strict=True)
            query = filter_name = ""
            page = 0
        elif action == "open":
            print(f"{row['classification']}: {row['reason']} ({row['allocated_bytes']:,} allocated bytes)")
        else:
            print("Use a number, i N, or t N.")


def main() -> int:
    parser = argparse.ArgumentParser(prog="disksift", description="Cross-platform disk usage explorer")
    parser.add_argument("--version", action="version", version="disksift 0.3.0")
    sub = parser.add_subparsers(dest="command")
    browse_parser = sub.add_parser("browse", help="open the interactive browser")
    browse_parser.add_argument("path", nargs="?", default=str(Path.home()))
    browse_parser.add_argument("--exclude", action="append", default=[], metavar="NAME", help="exclude a basename at any depth; repeat to add more")
    scan_parser = sub.add_parser("scan", help="list direct children with recursively measured sizes")
    scan_parser.add_argument("path", nargs="?", default=str(Path.home()))
    scan_parser.add_argument("--json", action="store_true", help="emit machine-readable JSON")
    scan_parser.add_argument("--exclude", action="append", default=[], metavar="NAME", help="exclude a basename at any depth; repeat to add more")
    trash_parser = sub.add_parser("trash", help="move one item to the OS trash/recycle bin")
    trash_parser.add_argument("path")
    trash_parser.add_argument("--confirm", required=True, help="must be exactly TRASH")
    restore_parser = sub.add_parser("restore", help="restore an item from the Linux Trash")
    restore_parser.add_argument("path", help="path to item in the Linux Trash files directory")
    args = parser.parse_args()
    if args.command is None:
        if sys.stdin.isatty() and sys.stdout.isatty():
            return browse(Path.home())
        parser.print_help()
        return 0
    try:
        if args.command == "browse":
            return browse(Path(args.path), set(args.exclude))
        if args.command == "scan":
            root = Path(args.path).expanduser()
            rows = scan(root, set(args.exclude), show_progress=True)
            if args.json:
                print(json.dumps({"path": str(root.resolve()), "direct_item_count": len(rows), "returned_item_count": len(rows), "omitted_item_count": 0, "excluded_names": sorted(set(args.exclude)), "total_allocated_bytes": sum(row["allocated_bytes"] for row in rows), "incomplete_item_count": sum(bool(row["incomplete"]) for row in rows), "category_totals": dict(category_totals(rows)), "category_basis": "heuristic name and file extension grouping", "items": rows}, ensure_ascii=False, indent=2))
            else:
                print(f"{root.resolve()} — {len(rows)} direct items")
                for row in rows[:MAX_ITEMS]:
                    marker = " [incomplete]" if row["incomplete"] else ""
                    print(f"{row['allocated_bytes']:>12,} B  {row['classification']:<9} {row['kind']:<9} {row['name']}{marker}")
                if len(rows) > MAX_ITEMS:
                    print(f"Showing largest {MAX_ITEMS} of {len(rows)} items")
            return 0
        if args.command == "restore":
            if platform.system() != "Linux":
                raise OSError("In-app restore is currently supported on Linux; use the OS Trash UI on Windows/macOS")
            print(f"Restored: {linux_restore(Path(args.path))}")
            return 0
        trash(Path(args.path).expanduser(), args.confirm)
        return 0
    except KeyboardInterrupt:
        print("\nScan cancelled.", file=sys.stderr)
        return 130
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"disksift: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
