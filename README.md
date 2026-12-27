# DiskSift

DiskSift is a command-line disk usage explorer for Windows, Linux, and macOS.
It lists large files and folders, lets you browse and inspect items, and can
move selected items to the operating system's Trash or Recycle Bin.

## Requirements and platform support

The primary implementation is Rust. Install a Rust toolchain with Cargo to
build from source. The Rust CLI has no third-party runtime requirement after
building; Cargo downloads its build dependencies. A Python standard-library
fallback is also available and requires Python 3.10 or newer.

- Linux: move items to the user's FreeDesktop home Trash. Cross-volume Trash
  destinations are not implemented yet, so a move can fail when the target
  filesystem differs from the home Trash filesystem.
- Windows: ask the Windows Shell to move items to the Recycle Bin.
- macOS: ask Finder to move items to Trash.
- `restore` is currently available only for items in the Linux Trash. On
  Windows and macOS, restore items through the OS Recycle Bin or Trash UI.

## Build and install

With Rust and Cargo installed:

```sh
cargo build --release --manifest-path rust/Cargo.toml
cargo install --path rust
```

The first command builds the release binary. The second installs `disksift`
under Cargo's binary directory, which should be on `PATH`. On Linux and macOS,
`make` and `make install` are also available; the Makefile installs to
`~/.local/bin` by default.

You can also run the Rust implementation directly without Make:

```sh
cargo run --manifest-path rust/Cargo.toml -- --version
cargo run --manifest-path rust/Cargo.toml -- scan ~/Downloads
```

To use the Python fallback:

```sh
make python-fallback
python3 portable/disksift.py scan ~/Downloads
```

On Windows, use `py -3 portable\disksift.py ...` if `python3` is not on PATH.
The Python fallback is not the primary implementation and its supported
features differ from Rust.

## Usage

In an interactive terminal, running `disksift` with no arguments opens the
home directory browser. Type commands at its prompt:

| Command | Action |
| --- | --- |
| `3` | Open item 3; show details if it is a file |
| `i 3` | Show classification, reason, and size details |
| `s 3` | Select or deselect item 3 for a cleanup batch |
| `t 3` | Preview one target and ask for `TRASH` confirmation |
| `/ name` | Search visible items by name |
| `f candidate`, `f caution`, `f protected` | Filter by classification |
| `f clear` | Clear the filter |
| `b` | Go back to the previous folder |
| `r` | Refresh the current folder |
| `q` | Quit |

The browser is text-based and does not use arrow keys. It supports page
navigation (`n`/`p`), batch selection (`s N`) with one preview and confirmation
(`t`), and Linux Trash undo (`u`) during the current session. Scans show
progress in interactive terminals. The list shows up to 20 matching items per
page.

For reports and direct single-item operations, use:

```sh
disksift browse [folder]
disksift scan [folder] [--json] [--exclude NAME]
disksift trash path --confirm TRASH
disksift restore trash-path
```

For example:

```sh
disksift scan ~/Downloads
disksift scan ~/Downloads --json --exclude node_modules
disksift trash ~/Downloads/old-file.zip --confirm TRASH
```

`scan` lists direct children and recursively measures directory sizes. Text
output shows up to the largest 200 direct children; JSON includes all direct
children. `--exclude NAME` skips matching basenames during recursive measuring
and from the top-level list. The report includes allocated and logical bytes,
classification, item counts, and incomplete-scan status. It is not a flattened
inventory of every descendant.

The `trash` command requires the exact `--confirm TRASH` argument. Check the
path before confirming. DiskSift moves the item to the OS Trash; it does not
permanently delete items or empty the Trash. The Linux `restore` command takes
the item path under the user's Trash `files` directory, for example:

```sh
disksift restore "$HOME/.local/share/Trash/files/old-file.zip"
```

## Safety and measurement

DiskSift does not follow symbolic links while measuring. A move is blocked for
the filesystem root, the whole home directory, sensitive path components,
symlinks, special files, hard-linked files, unreadable or incompletely verified
trees, filesystem-boundary crossings, and trees beyond the depth limit. The
target is checked again immediately before the operating system handoff.
Native OS Trash APIs accept paths, so a small race window remains on Windows
and macOS between validation and the OS move.

**PROTECTED** means DiskSift blocks the move. **CAUTION** means personal or
project data may be present. **CANDIDATE** is a name-based guess that an item
may be cache or reproducible output; it is not a safety guarantee. Review the
contents and path before moving an item.

Sizes use allocated filesystem blocks on Unix systems and logical size on
Windows. Directory totals include readable descendants, but snapshots, clones,
metadata, permission limits, and Trash behavior can make totals differ from
space that becomes available. A move to Trash may not free space until Trash is
emptied. The Rust CLI does not provide a private or exclusive space estimate.

## Python fallback

`portable/disksift.py` remains available as a standard-library fallback. Use
`python3 portable/disksift.py --help` (or `py -3` on Windows). It supports scan
and confirmed Trash commands plus a typed browser, but its feature set is not
identical to the Rust CLI; it does not provide Linux restore or `--exclude`.

## License

[MIT](LICENSE)
