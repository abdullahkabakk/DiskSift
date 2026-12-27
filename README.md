# DiskSift

DiskSift is a lightweight, native macOS CLI for finding what occupies disk space.
Browse folders, inspect likely causes, and move selected items to the macOS Trash.

## Install with Homebrew

```sh
brew tap abdullahkabakk/tap
brew trust --formula abdullahkabakk/tap/disksift
brew install abdullahkabakk/tap/disksift
```

Run `disksift --help` to get started. Upgrade with `brew upgrade disksift`.
The trust command applies only to this formula.

## Build from source

Install the Xcode Command Line Tools, then run

```sh
make
./build/disksift
```

To install the command for your user

```sh
make install
export PATH="$HOME/.local/bin:$PATH"
```

Add the export to your shell configuration to keep it across sessions.
The install prefix can be changed with `make install PREFIX=/your/prefix`.

## Usage

```sh
disksift                 # Browse your home directory
disksift ~/Downloads     # Browse a folder
disksift scan ~/Library  # Print a read-only report
disksift /               # Explore the Mac root, which can take a while
disksift --help
```

In the interactive browser, use the arrow keys and Enter to browse, or enter
an item number directly. Use `i 3` for details, `e 3` for an on-demand private
space estimate, `t 3` to preview and move item 3 to Trash, and `u` to restore
the last moved item in the current session. Use `/ name` to search, `f candidate`
to filter, `f clear` to reset the filter, `b` to go back, `r` to refresh,
`n` or `p` to change pages, and `q` to quit. Type `TRASH` to confirm.

English is the default. Set `DISKSIFT_LANG=tr` for Turkish labels. **PROTECTED**
items are blocked, **CAUTION** means personal or project data, and
**CANDIDATE** means possible cleanup data. Candidate labels are estimates.

See the [Turkish usage guide](docs/usage.tr.md) for details.

## Safety and measurement

DiskSift moves items to Trash using macOS APIs. It never permanently deletes
items or empties Trash. Protected paths, sensitive names, direct symlinks and
incompletely scanned folders are blocked. It rechecks an item's identity and
contents before moving it. Links, special files, and protected content anywhere
in a tree block the move. Protection is based on names and locations and
cannot identify every important file. The macOS Trash API takes a path, so a
small race window remains after validation. Undo is available only during the
current session when macOS returns a Trash location. It never overwrites an
existing destination.

Sizes use allocated blocks reported by the filesystem. The optional `e` estimate
uses filesystem private-size attributes for regular files and skips hard links.
It may be unavailable on some filesystems and excludes directory metadata. APFS clones, hard links
and snapshots can make totals differ from the space actually reclaimed.
The scanner does not follow symlinks or cross filesystems in subdirectories.
Root scans skip device and volume mount trees to avoid duplicate counting.
Permission failures and depth limits are reported as incomplete. The largest
200 direct children are retained per listing.

## Linux and Windows prototype

The native browser currently requires macOS. A separate
[portable scanner](portable/README.md) provides read-only reports using
Python 3.9+ on Linux, Windows and macOS. It has no deletion or restore support.
Windows may report logical sizes when allocated blocks are unavailable.

## Development

```sh
make test
make clean
```

The project uses Objective-C, C/POSIX and Foundation. It has no third-party
runtime dependencies. See [CONTRIBUTING.md](CONTRIBUTING.md) for the workflow.

## License

[MIT](LICENSE)
