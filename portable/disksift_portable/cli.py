import argparse
import os
import sys

from . import __version__
from .scanner import scan


def format_size(n: int) -> str:
    value = float(n)
    for unit in ("B", "KiB", "MiB", "GiB", "TiB", "PiB"):
        if value < 1024 or unit == "PiB":
            return f"{value:.1f} {unit}" if unit != "B" else f"{n} B"
        value /= 1024
    raise AssertionError("unreachable")


def safe_text(value: str) -> str:
    return "".join(c if c.isprintable() else "�" for c in value)


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Read-only cross-platform disk usage explorer")
    parser.add_argument("--version", action="version", version=f"disksift-portable {__version__}")
    parser.add_argument("--limit", type=int, default=200, help="maximum results (1–1000)")
    parser.add_argument("path", nargs="?", default=os.path.expanduser("~"))
    args = parser.parse_args(argv)
    if not 1 <= args.limit <= 1000:
        parser.error("--limit must be between 1 and 1000")
    path = os.path.realpath(os.path.expanduser(args.path))
    try:
        report = scan(path, args.limit)
    except (OSError, ValueError) as exc:
        print(f"Scan failed: {safe_text(str(exc))}", file=sys.stderr)
        return 1
    print(safe_text(path))
    basis = "allocated blocks" if not report.total.fallback else "includes logical-size fallback"
    print(f"Measured {format_size(report.total.size)} ({basis}); {report.count} direct items")
    if report.total.skipped:
        print(f"Incomplete sections: {report.total.skipped}")
    for i, item in enumerate(report.items, 1):
        label = "PROTECTED" if item.protected else "CAUTION"
        suffix = "/" if item.directory else ""
        print(f"{i:>3}  {format_size(item.usage.size):>10}  {label:<9} {safe_text(item.name)}{suffix}")
    return 0
