# DiskSift

DiskSift is a command-line tool for finding large files and folders, then
moving a selected item to the operating system's Trash or Recycle Bin. The
default implementation is a portable Python CLI for Windows, Linux, and macOS.

## Requirements and platform support

- Python 3.10 or newer. The portable version uses only the Python standard
  library; it has no third-party runtime dependencies.
- Windows: the Windows Shell moves items to the Recycle Bin.
- Linux: the tool uses the FreeDesktop Trash layout. A safe move can fail when
  the volume does not support the required same-volume, no-overwrite rename.
- macOS: the tool asks Finder to move items to Trash.

The portable version provides an interactive text browser, scan reports, and
confirmed move-to-Trash commands. Linux supports in-session undo and a `restore`
command; Windows and macOS restore through their OS Trash interfaces. Private
space estimates are not available in the portable version. The earlier
Objective-C implementation remains available on macOS as `make legacy-macos`; it has a richer browser with
additional measurement features.
See [platform details](docs/platform-support.md).

## Run

Run from the repository with Python:

```sh
python3 portable/disksift.py --help
python3 portable/disksift.py scan ~/Downloads
python3 portable/disksift.py scan ~/Downloads --json
python3 portable/disksift.py scan ~/Downloads --exclude node_modules --exclude .cache
python3 portable/disksift.py browse ~/Downloads --exclude node_modules
python3 portable/disksift.py trash ~/Downloads/old-file.zip --confirm TRASH
python3 portable/disksift.py restore ~/.local/share/Trash/files/old-file.zip
```

On Windows, use `py -3 portable\disksift.py ...` if `python3` is not on PATH.
When run with no arguments in an interactive terminal, DiskSift opens the home
folder browser. Type commands at its prompt:

| Command | Action |
| --- | --- |
| `3` | Open item 3; show details if it is a file |
| `i 3` | Show classification, reason, and size details |
| `s 3` | Select or deselect item 3 for a cleanup batch |
| `t 3` | Preview one item, then type `TRASH` to confirm |
| `t` | Preview all selected items and move them after one `TRASH` confirmation |
| `u` | Restore the latest move in this session on Linux |
| `/ name` | Search visible items by name |
| `f candidate`, `f caution`, `f protected` | Filter by classification |
| `f clear` | Clear the filter |
| `b` | Go back to the previous folder |
| `r` | Refresh the current folder |
| `n` / `p` | Next / previous page |
| `q` | Quit |

The browser uses typed commands rather than arrow-key navigation. Without a
subcommand, a non-interactive run prints help instead.
In an interactive terminal, the browser colors classification labels and adds
relative size bars, a readable folder total, and free space on the volume. It
also groups the visible folder contents by names and common file extensions
(development, caches, media, apps, personal files, and other). These are
heuristics, not a content scan. Colors are disabled for redirected output and
when `NO_COLOR` is set.
The `scan` command lists the largest direct children of a folder and measures
directory sizes recursively. Text output shows up to 200 entries; JSON returns
the full set of direct children. JSON includes each item's allocated and
logical byte counts, descendant count, classification, and incomplete-scan
status. This is a folder listing, not a flattened inventory of every file in
the entire tree.
Repeat `--exclude NAME` to skip matching basenames at any depth. Interactive
scans show a progress count on a terminal; press Ctrl+C to cancel.

`trash` requires the exact `--confirm TRASH` argument. Check the path before
running it. DiskSift moves the item to the OS Trash; it does not permanently
delete it or empty the Trash. On macOS and Windows, the native desktop may
provide its own confirmation or restore UI.
On Linux, `restore PATH` reads the item's FreeDesktop Trash metadata and refuses
to overwrite an existing original path. Session undo is Linux-only because the
Windows/macOS shell interfaces do not return enough portable restore metadata.
Batch moves preflight every selected item; if an item changes or a platform
operation fails during the batch, earlier successful moves stay in Trash and
the browser reports which items moved.

## Install

On macOS or Linux, with `make` and Python 3.10+ installed:

```sh
make
make install
```

By default, this installs `disksift` into `~/.local/bin`. Add that directory to
your `PATH` if needed. Change the prefix with `make install PREFIX=/your/prefix`.
On Windows, run the Python script directly with `py -3`; the Makefile's install
target expects a Unix-like `make` and `install` environment.

## Safety and measurement

DiskSift never follows symbolic links while measuring a directory. A move is
blocked for the filesystem root, the whole home directory, sensitive path
components, symlinks, special files, hard-linked files, unreadable or
incompletely verified trees, filesystem-boundary crossings, and trees beyond
the depth limit. The item is checked again immediately before the OS handoff.
These checks reduce risk but cannot identify every important file, and an OS
Trash API may have different behavior from the scanner. Review the path and
contents before confirming.

**PROTECTED** means DiskSift blocks the move. **CAUTION** means personal or
project data may be present. **CANDIDATE** is a name-based guess that an item
may be cache or reproducible output. It is not a safety guarantee. The portable
version's policy is conservative but is not identical to the macOS Objective-C
version's full path rules.

Sizes use allocated filesystem blocks when the OS exposes them, otherwise the
logical file size. A folder's measured total includes readable descendants,
but filesystem snapshots, clones, metadata, permission restrictions, and OS
Trash behavior can make this differ from space that becomes available. A move
to Trash may not free space until the Trash is emptied. The portable version
does not calculate private or exclusive space.

## Legacy macOS build

The earlier Objective-C implementation can be built on macOS with Xcode Command
Line Tools:

```sh
make legacy-macos
./build/disksift
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for development notes.

## License

[MIT](LICENSE)
