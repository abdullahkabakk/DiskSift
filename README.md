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
confirmed move-to-Trash commands. It does not provide session undo or a
private-space estimate. Restore items through Finder, Windows Recycle Bin, or
the Linux desktop Trash. The earlier Objective-C implementation remains
available on macOS as `make legacy-macos`; it has a richer browser with
additional measurement features.
See [platform details](docs/platform-support.md).

## Run

Run from the repository with Python:

```sh
python3 portable/disksift.py --help
python3 portable/disksift.py scan ~/Downloads
python3 portable/disksift.py scan ~/Downloads --json
python3 portable/disksift.py trash ~/Downloads/old-file.zip --confirm TRASH
```

On Windows, use `py -3 portable\disksift.py ...` if `python3` is not on PATH.
When run with no arguments in an interactive terminal, DiskSift opens the home
folder browser. Type commands at its prompt:

| Command | Action |
| --- | --- |
| `3` | Open item 3; show details if it is a file |
| `i 3` | Show classification, reason, and size details |
| `t 3` | Start a move to Trash; type `TRASH` when prompted to confirm |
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
relative size bars, a readable folder total, and free space on the volume.
Colors are disabled for redirected output and when `NO_COLOR` is set.
The `scan` command lists the largest direct children of a folder and measures
directory sizes recursively. Text output shows up to 200 entries; JSON returns
the full set of direct children. JSON includes each item's allocated and
logical byte counts, descendant count, classification, and incomplete-scan
status. This is a folder listing, not a flattened inventory of every file in
the entire tree.

`trash` requires the exact `--confirm TRASH` argument. Check the path before
running it. DiskSift moves the item to the OS Trash; it does not permanently
delete it or empty the Trash. On macOS and Windows, the native desktop may
provide its own confirmation or restore UI.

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
