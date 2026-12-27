# Portable scanner

A read-only Python prototype for Linux, Windows and macOS. The native macOS
browser remains in the parent project. This prototype does not move or delete
files and does not provide the native interactive browser.

From this directory with Python 3.9 or newer

```sh
python -m disksift_portable --help
python -m disksift_portable --limit 20 .
python -m unittest discover -s tests
```

For installation into an isolated environment, run `python -m pip install .`
and then `disksift-portable`. A Python build environment may need to download
setuptools. On Windows use `py` in place of `python` if appropriate.

The scanner uses allocated blocks where exposed by the OS and logical sizes
otherwise. It does not follow symlinks or Windows reparse points, and stops at
filesystem boundaries and depth limits. Labels are advisory. Shared blocks,
hard links and permissions can make totals differ from reclaimable space.
No deletion is implemented on any platform.
