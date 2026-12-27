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

In the interactive browser, enter a number to open a folder. Use `i 3` for
details, `s 3` to request moving item 3 to Trash, `g` to go back, `n` or `p`
to change pages, and `q` to quit. Type `COP` to confirm a move.

The interface currently uses Turkish labels. **KORUMALI** means protected,
**DIKKAT** means personal or project data, and **ADAY** means a possible
cleanup candidate. Candidate labels are heuristics and do not guarantee that
an item is safe to remove.

See the [Turkish usage guide](docs/usage.tr.md) for details.

## Safety and measurement

DiskSift moves items to Trash using macOS APIs. It never permanently deletes
items or empties Trash. Protected paths, sensitive names, direct symlinks and
incompletely scanned folders are blocked. It rechecks an item's identity and
contents before moving it. Protection is based on names and locations and
cannot identify every important file.

Sizes use allocated blocks reported by the filesystem. APFS clones, hard links
and snapshots can make totals differ from the space actually reclaimed.
The scanner does not follow symlinks or cross filesystems in subdirectories.
Root scans skip device and volume mount trees to avoid duplicate counting.
Permission failures and depth limits are reported as incomplete. The largest
200 direct children are retained per listing.

## Development

```sh
make test
make clean
```

The project uses Objective-C, C/POSIX and Foundation. It has no third-party
runtime dependencies. See [CONTRIBUTING.md](CONTRIBUTING.md) for the workflow.

## License

[MIT](LICENSE)
