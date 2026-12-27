# Contributing

Bug reports and focused pull requests are welcome.

1. Build with `make` on macOS with the Xcode Command Line Tools installed.
2. Run `make test` before submitting changes.
3. Keep changes small and describe the behavior and safety implications in the PR.
4. Add a regression test for scanner or protection changes where practical.

Avoid committing generated binaries or private paths. The test suite creates
and removes its own temporary fixtures and never moves user files to Trash.
