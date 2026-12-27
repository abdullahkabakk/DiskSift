# Platform support

The cross-platform command is `portable/disksift.py`, which uses Python 3.10+
and the standard library. It currently provides a read-only folder report and
an explicit, confirmed move-to-trash command on Windows, Linux, and macOS.

```sh
python3 portable/disksift.py scan ~/Downloads
python3 portable/disksift.py scan ~/Downloads --json
python3 portable/disksift.py trash ~/Downloads/old-file.zip --confirm TRASH
```

On Windows, use `py -3 portable\disksift.py ...` if `python3` is not on PATH.
`make` selects the portable entry point and `make install` installs it as
`disksift`. The previous Objective-C implementation remains available on macOS
with `make legacy-macos`; it uses Foundation and is not the portable build.

## Implemented behavior and limits

- A report lists direct children and calculates each directory's size
  recursively. Symbolic links are never followed during measurement. The
  report identifies incomplete reads and caps text output at the largest 200
  entries. `--json` emits the full direct-child result set.
- A move requires an explicit `--confirm TRASH` argument and rejects the
  filesystem root, the whole home directory, symlinks, and special files.
- Linux uses the user's FreeDesktop home Trash when it is on the same
  filesystem; otherwise it uses the volume's `.Trash/$uid` or `.Trash-$uid`
  location and an atomic no-overwrite rename. If the volume does not permit a
  safe move, the operation fails without copying or overwriting.
- Windows asks the Shell to move items to the Recycle Bin. macOS asks Finder to
  move items to Trash. Those operating systems own restoration; the portable
  command does not yet provide session undo.
- The portable backend applies a conservative sensitive-name policy and
  recursively rejects symlinks, special files, hard links, mount crossings,
  unreadable trees, and depth-limited trees before a move. Its policy is not
  yet identical to the Objective-C implementation's full path rules.
- The target is rechecked immediately before the platform handoff. Windows
  Shell and macOS Finder accept paths rather than already-open directory
  handles, so a small race window remains between validation and the OS move.
- The portable backend has a typed interactive browser, but no arrow-key
  navigation, session undo, or private-space estimate. Restore moved items
  through the operating system's Trash/Recycle Bin.

The portable backend is the supported command path for Windows and Linux today
and is also available on macOS. The Objective-C implementation is retained for
macOS users who need its richer interactive browser while those features are
brought into the portable version.
