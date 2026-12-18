# Contributing to Threaded Euphoria

Thank you for helping improve Threaded Euphoria!

## Development Setup

- Install bootstrap Euphoria `4.1.0+`, `gcc` (14+ tested), `make`, `ccache`, `zip`, `wget`.
- For Windows cross-compilation on Linux, install `mingw-w64` (`x86_64-w64-mingw32-gcc` and `i686-w64-mingw32-gcc`).
- Read [docs/THREADING.md](./docs/THREADING.md) for the memory and FFI concurrency contract.

## Build & Verification

Before opening a pull request, run:

```bash
make linux
make test-threads
make test-tsan
make test-asan
make windows
```

### Requirements for Runtime / Threading Changes
1. **Zero data races and zero memory errors** under both ThreadSanitizer (`make test-tsan`) and AddressSanitizer (`make test-asan`).
2. **Both `eui` and `euc`** must remain green on Linux and Windows (`eui.exe -batch` / `euc.exe -batch` on Windows).
3. Keep public APIs clean, simple, and idiomatic in the Euphoria style.
4. Do not commit generated artifacts (`source/build-*`, `*.o`, `ex.err`, `*.tar.gz`, `*.zip`).

## Pull Requests

- Use Conventional Commit prefixes (`feat:`, `fix:`, `perf:`, `refactor:`, `test:`, `docs:`, `build:`, `chore:`).
- Keep changes focused and atomic.
- Include tests for any bug fix or new primitive.
