# Platform support

The primary implementation is the Rust CLI in `rust/`. It supports Linux,
Windows, and macOS and requires Rust/Cargo to build. `make` builds the release
binary; `make install` installs it as `disksift` (Unix-like `make` and
`install` environment required):

```sh
make
make install
```

Run it without Make with:

```sh
cargo run --manifest-path rust/Cargo.toml -- scan ~/Downloads
cargo run --manifest-path rust/Cargo.toml -- scan ~/Downloads --json
cargo run --manifest-path rust/Cargo.toml -- trash ~/Downloads/old.zip --confirm TRASH
```

The Python standard-library fallback is in `portable/disksift.py` and requires
Python 3.10+:

```sh
make python-fallback
python3 portable/disksift.py scan ~/Downloads
```

On Windows, run the fallback as `py -3 portable\disksift.py ...` when needed.
The Python and Rust implementations do not have identical feature sets.

## Native Trash backends

- Linux moves items to the user's FreeDesktop home Trash and stores metadata
  needed by `restore`. Per-volume Trash destinations for cross-volume moves are
  not implemented; moving an item from another filesystem can fail.
- Windows uses the Windows Shell Recycle Bin operation. Restore through the
  Windows Recycle Bin UI.
- macOS asks Finder to move an item to Trash. Restore through Finder.
- The Rust `restore` command currently supports Linux only. The Python fallback
  does not provide restore.

## Current feature limits

The Rust text browser supports open, info, single-item Trash with typed
confirmation, name search, classification filters, back, refresh, paging,
batch selection and preview, color labels, terminal scan progress, and Linux
Trash undo during the current session. It does not provide arrow-key
navigation or private-space estimates. The browser displays up to 20 matching
items per page. The `scan` text report displays up to 200 direct children;
JSON includes the full direct-child set. Directory sizes include recursively
measured descendants. `--exclude NAME` skips matching basenames from the
report and measurements.

## Safety boundaries

Scanning does not follow symbolic links. Move validation rejects the filesystem
root, the home directory, protected path components, symlinks, special files,
hard-linked files, incomplete or unreadable trees, filesystem-boundary
crossings, and trees beyond the depth limit. The target is checked again
immediately before the OS handoff. Windows Shell and macOS Finder accept paths
rather than an already-open directory handle, so a small race window remains
between validation and the native Trash operation.

Classifications are heuristic. `PROTECTED` blocks a move, `CAUTION` may contain
personal or project data, and `CANDIDATE` only guesses that an item may be
reproducible. They do not guarantee that moving an item is safe. Rust and
Python also use different policy details, and neither identifies every
important file.

On Unix, size uses allocated filesystem blocks; on Windows, it uses logical
size. Filesystem snapshots, clones, metadata, permission limits, and Trash
behavior can make the displayed size differ from space that becomes available.
Moving an item to Trash may not free space until the Trash is emptied.
