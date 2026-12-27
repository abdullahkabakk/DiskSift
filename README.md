# DiskSift

A lightweight macOS CLI for exploring disk usage.

## Build and run

```sh
make
./build/disksift
./build/disksift scan ~/Downloads
```

The scanner reports allocated blocks, does not follow symlinks, and limits
its in-memory list to the 200 largest direct children. Results may be
incomplete when macOS denies access.

Released under the MIT license.
