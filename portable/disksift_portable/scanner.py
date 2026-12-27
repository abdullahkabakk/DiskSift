"""Streaming metadata scanner. Never follows links or modifies files."""
from dataclasses import dataclass
import heapq
import os
import stat
from typing import List, Tuple

MAX_DEPTH = 96
REPARSE_POINT = getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0x400)


@dataclass
class Usage:
    size: int = 0
    logical: int = 0
    skipped: int = 0
    fallback: int = 0

    def add(self, other: "Usage") -> None:
        self.size += other.size
        self.logical += other.logical
        self.skipped += other.skipped
        self.fallback += other.fallback


@dataclass
class Item:
    name: str
    usage: Usage
    directory: bool
    protected: bool


@dataclass
class Report:
    items: List[Item]
    total: Usage
    count: int


def is_link(st: os.stat_result) -> bool:
    return stat.S_ISLNK(st.st_mode) or bool(getattr(st, "st_file_attributes", 0) & REPARSE_POINT)


def protected_name(name: str) -> bool:
    lower = name.casefold()
    return (lower in {".git", ".ssh", ".aws", ".gnupg", ".config", ".env",
                      "windows", "program files", "program files (x86)", "programdata",
                      "system volume information", "$recycle.bin", "system", "library",
                      "usr", "etc", "boot", "proc", "sys", "dev",
                      "credentials.json", "auth.json", "keychains", "cookies"}
            or lower.startswith(".env.")
            or lower.endswith((".app", ".key", ".pem", ".p12", ".kdbx", ".sqlite", ".db")))


def own_usage(st: os.stat_result) -> Usage:
    logical = max(0, st.st_size) if stat.S_ISREG(st.st_mode) else 0
    blocks = getattr(st, "st_blocks", None)
    if blocks is None:
        return Usage(size=logical, logical=logical, fallback=1)
    return Usage(size=max(0, blocks) * 512, logical=logical)


def measure(path: str, st: os.stat_result, device: int, depth: int = 0) -> Tuple[Usage, bool]:
    usage = own_usage(st)
    protected = protected_name(os.path.basename(path)) or is_link(st)
    if is_link(st):
        return usage, True
    if not stat.S_ISDIR(st.st_mode):
        return usage, protected or not stat.S_ISREG(st.st_mode)
    if depth >= MAX_DEPTH or st.st_dev != device:
        usage.skipped += 1
        return usage, True
    try:
        with os.scandir(path) as entries:
            for entry in entries:
                try:
                    child = entry.stat(follow_symlinks=False)
                    child_usage, child_protected = measure(entry.path, child, device, depth + 1)
                    usage.add(child_usage)
                    protected = protected or child_protected
                except OSError:
                    usage.skipped += 1
                    protected = True
    except OSError:
        usage.skipped += 1
        protected = True
    return usage, protected


def scan(path: str, limit: int = 200) -> Report:
    if not 1 <= limit <= 1000:
        raise ValueError("limit must be between 1 and 1000")
    root = os.stat(path, follow_symlinks=False)
    if is_link(root) or not stat.S_ISDIR(root.st_mode):
        raise NotADirectoryError(path)
    heap = []
    total = Usage()
    count = 0
    with os.scandir(path) as entries:
        for entry in entries:
            try:
                st = entry.stat(follow_symlinks=False)
                usage, protected = measure(entry.path, st, root.st_dev)
                item = Item(entry.name, usage, stat.S_ISDIR(st.st_mode) and not is_link(st), protected)
            except OSError:
                total.skipped += 1
                continue
            total.add(usage)
            count += 1
            # Unique names within a directory make the tuple order deterministic.
            row = (usage.size, entry.name, item)
            if len(heap) < limit:
                heapq.heappush(heap, row)
            elif row[:2] > heap[0][:2]:
                heapq.heapreplace(heap, row)
    return Report([row[2] for row in sorted(heap, reverse=True)], total, count)
