# AI Technical Insights Log

> Append-only structured insights discovered during setup, auditing, and implementation.
> Format: `[INS-NNN]` | `date` | `area` | `impact` | `files` | `summary`

---

- **[INS-001]** | `2026-12-13` | `build` | `high` | `.github/workflows/euphoria.yml`, `source/build.mak`
  - **Summary:** Official CI builds OpenEuphoria using `source/build.mak` with `PLATFORM={linux-x64,windows-x64,windows-x86,...}` and bootstraps from `euphoria-4.1.0-Linux-x64-57179171dbed.tar.gz`. Using `WITH_EUBIN=1` first builds native host `eui`/`euc` in `source/build-eubin` to accelerate translating target platforms (including cross-compiling Windows).
  - **Note:** `WITH_EUDOC=0 WITH_CREOLE=0` skips cloning external doc repos during fast compiler iteration cycles.

- **[INS-002]** | `2026-12-13` | `build/threading` | `medium` | `source/Makefile.gnu` (lines 118, 166, 204)
  - **Summary:** On Linux (`EMINGW` unset), `Makefile.gnu` already sets `EPTHREAD=-pthread` and appends it to `LDLFLAG`. On MinGW (`EMINGW=1`), `EPTHREAD=` is empty and `LDLFLAG=-static`. When implementing native threads, Windows builds can either target Win32 native threads directly (`<windows.h>` / `_beginthreadex` / `CreateThread` / `SRWLOCK` / `CONDITION_VARIABLE`) to keep `-static` clean with zero winpthreads DLL dependency, or link static winpthreads. Native Win32 + POSIX `pthreads` thin abstraction is likely cleaner.

- **[INS-003]** | `2026-12-13` | `build/bootstrap` | `low` | `~/.local/opt/euphoria-4.1.0-Linux-x64/bin/eu.cfg`
  - **Summary:** The upstream `euphoria-4.1.0-Linux-x64` tarball hardcodes `/usr/local/euphoria-4.1.0-Linux-x64` inside `bin/eu.cfg`. Installing in user-space (`~/.local/opt/...`) requires rewriting those paths in `eu.cfg` so `include std/*.e` resolves cleanly without `sudo`.

- **[INS-004]** | `2026-12-13` | `environment` | `medium` | host WSL2
  - **Summary:** Because the development environment is WSL2 on Windows x64, Windows x64 cross-compiled `.exe` binaries can be smoke-tested directly via WSL2 Windows interop without needing Wine. Verified working for `eui.exe` (`t_tasks.e` 2/2, `t_regex.e` 116/116) and cross-translated `.exe` binaries (`platform=2`).

- **[INS-005]** | `2026-12-13` | `windows/cli` | `high` | `eui.exe`, `euc.exe`, `AGENTS.md`
  - **Summary:** Windows Euphoria executables pause at exit/errors with `"press any key and window will close ..."` unless invoked with **`-batch`** (also redirect `</dev/null` for safety). Furthermore, Windows Euphoria parses arguments starting with `/` as CLI switches, so WSL2 interop invocations must pass relative paths rather than `/home/...` or `/tmp/...`.

- **[INS-006]** | `2026-12-13` | `build/gcc14` | `high` | `source/be_pcre.c`, `source/be_rterror.c`, `source/compile.e`
  - **Summary:** GCC 14 promotes `-Wincompatible-pointer-types`, `-Wint-conversion`, `-Wimplicit-int`, and `-Wimplicit-function-declaration` to hard errors. Fixed in commit `0b9e2ea2`: (1) `be_pcre.c:140,143` cast `rcp->re` to `(pcre *)(uintptr_t)` instead of `(struct real_pcre *)`; (2) `be_rterror.c:1275` cast `*(pc+3)` to `(symtab_ptr)`; (3) `compile.e:7723,7760` emit `extern void init_literalN();` before calling chunked literal initializers and `void init_literalN()` on their definitions.

- **[INS-007]** | `2026-12-13` | `build/makefile` | `medium` | `source/build.mak`, `source/Makefile.gnu`
  - **Summary:** Passing multiple top-level targets simultaneously to `make -f build.mak -j$(nproc)` can race on `./config.gnu` (shared temp file before `mv`) and on `transobj/init-.c` (opened in append mode by `compile.e`). Running `config-<platform>.gnu` first and then iterating top-level targets (`library`, `backend`, `interpreter`, `translator`, `tools`) sequentially with `-j$(nproc)` per target completely eliminates the race.

- **[INS-008]** | `2026-12-13` | `build/threading` | `high` | Debian 13 `gcc-mingw-w64-{x86-64,i686}`
  - **Summary:** On Debian 13 (`trixie`), both `x86_64-w64-mingw32-gcc` and `i686-w64-mingw32-gcc` default to the **`14-win32`** thread model (not `posix`). Empirically verified on Linux x64, Windows x64 (`-static`), and Windows x86 (`-static`): `_Thread_local`, `<stdatomic.h>`, and Win32 `_beginthreadex` + `SRWLOCK` + `CONDITION_VARIABLE` (`-D_WIN32_WINNT=0x0600`) all compile and run cleanly with zero external DLL dependencies.

- **[INS-009]** | `2026-12-13` | `vm/symtab` | `critical` | `source/symtab.h:26-86`, `source/be_execute.c:1072,1845-1955,4034-4198`
  - **Summary:** In the interpreter (`eui`), `symtab_entry.obj` (offset 0) is the ONLY live slot for every private variable, parameter, and temporary; bytecode operands encode raw `&fe.st[idx]` pointers with no frame pointer. Cooperative tasks and recursion swap `private_block` snapshots in/out of `fe.st` via `resident_task`/`saved_privates`. Therefore, two OS threads cannot share a single `fe.st` without either rewriting all ~150 opcodes in `be_execute.c` OR giving each thread a cloned `fe.st` + rebased bytecode (recommended: zero opcode changes, zero slowdown).

- **[INS-010]** | `2026-12-13` | `vm/bytecode` | `high` | `source/be_execute.c:1557-1798,2234,2703,2810,3817-3831`
  - **Summary:** Interpreter bytecode arrays (`sub->u.subp.code`) are self-modifying at runtime in 5 places (`L_ASSIGN_OP_SUBS`, `L_ASSIGN_OP_SLICE`, `L_GLOBAL_INIT_CHECK`, `L_FOR`/`L_FOR_I`, `L_SWITCH_RT`). Per-thread bytecode cloning/rebasing makes all 5 safe automatically.

- **[INS-011]** | `2026-12-13` | `allocator` | `critical` | `source/be_alloc.c:95,104,424-610,973-1043`, `source/be_alloc.h:140-143`
  - **Summary:** Even on Linux (`ESIMPLE_MALLOC`), `NewDouble()`/`FreeD()` still use the unsynchronized global free-list `d_list` and `double_blocks` array. On Windows (`MANAGED_MEM=1` default), `EMalloc`/`EFree` additionally use 14 unsynchronized global free-lists (`freeblk_list[14]`, `cache_size`) atop `HeapAlloc`. Moving `d_list`, `double_blocks`, `freeblk_list`, and `cache_size` to `_Thread_local` makes allocation lock-free and thread-safe under isolated per-thread heaps.

- **[INS-012]** | `2026-12-13` | `cow/bug` | `critical` | `source/be_runtime.c:3466-3481`
  - **Summary:** `RHS_Slice()` temporarily mutates a shared read-only sequence (`ref > 1`) in place by writing `NOVALUE` at `olda->base + startval + length` as a loop sentinel and restoring it afterward. Must be fixed to loop by `length` counter before any multithreading work.

- **[INS-013]** | `2026-12-13` | `refcount/safety` | `critical` | `source/object.h`, `source/execute.h:180-202`, `include/euphoria.h:210-221`
  - **Summary:** In a refcounted language without stop-the-world GC, atomic `ref` counters alone do NOT prevent use-after-free when two threads concurrently read and overwrite a shared global variable (`DeRef(g); g = new_val` frees `g` while another thread is about to `Ref(g)`). Combined with the 10-30% single-thread slowdown of atomic `Ref`/`DeRef`, this strongly favors **per-thread isolated heaps/globals + Go-style Channels + explicit synchronized shared containers (`shared_var`/`mutex`/`atomic`)**.

- **[INS-014]** | `2026-12-13` | `translator` | `high` | `source/compile.e:7475-7509`, `source/c_decl.e:786-822,1622-1710`, `include/euphoria.h:354-361`
  - **Summary:** Unlike `eui`, translated C code (`euc`) ALREADY places privates, parameters, and per-routine temps on native C stack frames! Only module/global vars (`DeclareFileVars()`), 10 emitted scratch globals (`temp_d`, `temp_dbl`, `peek*_addr`, `poke*_addr`), and 5 runtime hidden-arg globals (`rhs_slice_target`, `assign_slice_seq`, `insert_pos`, `last_r_file_no/ptr`) are shared. Grouping module globals into `_Thread_local struct eu_globals *eu_g` and deep-copying from parent at `thread_create()` makes `euc` 100% consistent with `eui` and ensures all `std/*.e` top-level initialized tables work out-of-the-box in worker threads.

- **[INS-015]** | `2026-12-13` | `tasks` | `high` | `source/be_task.c:44-46,99-108,786-1040`
  - **Summary:** Translated cooperative tasks (`ERUNTIME`) on Linux ALREADY spawn 1 OS `pthread` per `task_create()`, serialized via `task_mutex`/`task_condition` (with an upstream UB where task 0 unlocks `task_mutex` without locking it first, and `release_task` leaks pthreads via `pthread_cancel` without join/detach). Windows uses Win32 Fibers. Making `be_task.c` state `_Thread_local` allows every native OS thread to run its own independent cooperative `task_*` scheduler (hybrid M:N concurrency for free).

- **[INS-016]** | `2026-12-13` | `io/ffi/sockets` | `high` | `source/be_w.c:73,296-301,834-987`, `source/be_machine.c:139-143,2069,2420`, `source/be_socket.c:656-996,1300-1486`
  - **Summary:** Critical process-global hazards outside the VM: (1) `be_w.c` global `collect` buffer causes immediate corruption/double-free on concurrent `sprintf()`, and `expanded_string` races on console output; (2) `be_machine.c` `TempBuff`, `open_dll_list`, `c_routine[]`, `CallBack()` RWX/RX JIT page, and `be_alloc.c` `call_back_arg1..9` are unprotected; (3) `be_socket.c` Win32 `eusock_wsastart()` sets `eusock_wsastarted` before populating 26 fn pointers, and POSIX uses non-reentrant `gethostbyname`/`getservbyname`/`inet_ntoa`; (4) `be_runtime.c` `hsieh_tempstr`, `print_*`, `user_file[]`, `seed1/2`, and `localtime()` are unsynchronized. `be_pcre.c` has zero own mutable globals.

- **[INS-017]** | `2026-12-13` | `architecture` | `high` | Go M:N goroutines evaluation
  - **Summary:** True Go-style M:N preemptive goroutines (relocatable growable stacks + work-stealing + netpoller) are NOT practically viable in OpenEuphoria because `euc` runs on GCC/MinGW native C stacks with arbitrary blocking C FFI calls (`be_callc.c`). However, Go's developer ergonomics (simple thread spawn + buffered/unbuffered Channels + select) combined with Euphoria's value semantics and per-thread cooperative `task_*` IS highly viable and delivers practical M:N hybrid concurrency cleanly.

- **[INS-018]** | `2026-12-13` | `stdlib/globals` | `high` | `include/std/*.e`
  - **Summary:** Euphoria's standard library (`std/filesys.e`, `std/text.e`, `std/math.e`, `std/regex.e`, etc.) relies heavily on top-level initialization of file-local constants and lookup tables. Therefore, isolated worker threads MUST clone initialized global/module slots (via fast C deep-copy `eu_clone_object`) from the spawning thread at `thread_create()` time rather than starting with uninitialized `NOVALUE` globals.

- **[INS-019]** | `2026-12-14` | `windows/console` | `high` | `source/be_w.c:556`, `source/be_machine.c:375`
  - **Summary:** On Windows, `show_console()` calls `NewConfig()` while holding non-recursive `SRWLOCK eu_console_init_mutex`, and `NewConfig(TRUE)` calls `show_console()` back — causing an immediate self-deadlock on the first console output of a translated `.exe`. Fixed in `1878b8a1` by passing `NewConfig(2)` from `show_console()` and guarding `if (raise_console == 1) show_console();` in `NewConfig()`.

- **[INS-020]** | `2026-12-14` | `build/makefile` | `high` | `source/Makefile.gnu:711-740`
  - **Summary:** Upstream `Makefile.gnu` had `backend : $(BUILDDIR)/$(EBACKENDC) $(BUILDDIR)/$(EBACKENDW)` with both targets sharing the same recipe that runs `backendsource`. Under `make -j$(nproc)` on MinGW, Make launched two concurrent `euc ... backend.ex` processes into `backobj/`, corrupting `backobj/init-.c`. Fixed in `1878b8a1` by making `backend` depend only on `$(BUILDDIR)/$(EBACKENDC)` (which already links `$(BUILDDIR)/$(EBACKENDW)` when `EMINGW=1`) and adding `$(BUILDDIR)/$(EBACKENDW) : $(BUILDDIR)/$(EBACKENDC)`. For fast incremental C rebuilds, invoke `make -f Makefile.gnu CONFIG_FILE=config-<platform>.gnu -j$(nproc) <target>`.

- **[INS-021]** | `2026-12-14` | `build/gcc14` | `medium` | `include/euphoria.h`
  - **Summary:** Translated Euphoria programs using `std/io.e` / `delete_routine` emit calls to `cleanup_sequence` and `cleanup_double`, which lacked prototypes in `include/euphoria.h` and failed GCC 14 `-Wimplicit-function-declaration` during `eutest` on `t_io.e`. Declared both prototypes in `include/euphoria.h` (`1878b8a1`).

- **[INS-022]** | `2026-12-14` | `machine/opcodes` | `high` | `source/be_machine.c:3176-3185`, `source/execute.h`, `include/std/thread.e`
  - **Summary:** Upstream `be_machine.c` already had undocumented numeric `case 200:` and `case 201:` inside `machine()`. Native threading opcodes (`M_THREAD_*`, `M_CHAN_*`, `M_MUTEX_*`, `M_SHARED_*`) were therefore placed in the clean range **`300..334`** (`b798b4c0`).

- **[INS-023]** | `2026-12-14` | `windows/heap` | `critical` | `source/global.h:240-242`, `source/be_thread.c`, `source/be_task.c`, `source/be_execute.c`, `source/be_machine.c`
  - **Summary:** On `_WIN32`, `global.h` redefines `malloc`/`free`/`realloc` to `HeapAlloc`/`HeapFree`/`HeapReAlloc` on `default_heap`, WITHOUT redefining `calloc` — and `HeapReAlloc(h, 0, NULL, n)` returns `NULL` (unlike C `realloc(NULL, n)`). Mixing `calloc` with `free` causes `STATUS_HEAP_CORRUPTION` (`0xC0000374` / exit 116), and `realloc(NULL, n)` fails immediately. Fixed in `b798b4c0` by `#undef malloc/free/realloc` in `be_thread.c` (pure CRT heap for `eu_msg_t` & registries) and replacing `calloc` with `malloc+memset` in `be_task.c`/`be_execute.c`/`be_machine.c`.

- **[INS-024]** | `2026-12-14` | `eui/cloning` | `critical` | `source/be_execute.c:1557-2060`
  - **Summary:** Interpreter worker cloning relies on keeping `fe.lit` alive (removing `EFree(fe.lit)` in `fe_set_pointers()`) so workers can decompress compile-time `M_CONSTANT` entries via `symtab_set_pointers()`. Also replaced `analyze_switch()`'s frontend `std/map` callbacks (`call_map_*`) with a pure-C duplicate check so `SWITCH_RT` works safely on worker threads without touching uninitialized frontend TLS.

- **[INS-025]** | `2026-12-14` | `tasks/linux` | `critical` | `source/be_task.h`, `source/be_task.c`
  - **Summary:** Upstream Linux `ERUNTIME` cooperative tasks spawned a separate OS `pthread` per `task_create()`, which broke `EU_TLS` module globals/literals shared by cooperative tasks. Migrated Linux `ERUNTIME` cooperative tasks to POSIX `<ucontext.h>` fibers (`getcontext`/`makecontext`/`swapcontext`/`setcontext`) running on their owning OS thread — mirroring Win32 Fibers, eliminating upstream `pthread_cancel` leaks, and passing `t_tasks.e` (interpreted + translated) 100%.

- **[INS-026]** | `2026-12-14` | `io/console` | `high` | `source/be_w.c`, `source/be_runtime.c`
  - **Summary:** `EPrintf()` called `buffer_screen()`/`flush_screen()` even for `DOING_SPRINTF`, and `flush_screen()` called `expand_tabs("")` without holding `eu_console_mutex`, causing worker `sprintf()` calls to flush another thread's `printf()` line mid-output. Fixed via `EU_TLS must_flush`, locking `flush_screen()`, and skipping `buffer_screen`/`flush_screen` for `DOING_SPRINTF`.

- **[INS-027]** | `2026-12-14` | `build/release-matrix` | `medium` | `source/build.mak:58-96`, `.github/workflows/euphoria.yml:28`
  - **Summary:** Upstream `build.mak` and CI already define the exact 6 target release platforms requested by the user: `linux-arm` (ARMv7 / `arm-linux-gnueabihf-`), `linux-arm64` (ARMv8 / `aarch64-linux-gnu-`), `linux-x86` (`i686-linux-gnu-`), `linux-x64` (`x86_64-linux-gnu-`), `windows-x86` (`i686-w64-mingw32-`), and `windows-x64` (`x86_64-w64-mingw32-`). For Phase 5 release validation, specifically verify `<ucontext.h>` fibers (`be_task.c`), `<stdatomic.h>` / `-latomic` linkage on 32-bit `linux-arm`, and `CallBack()` JIT templates on ARM/x86.

- **[INS-028]** | `2026-12-14` | `sanitizers/jit-callbacks` | `high` | `source/be_runtime.c:5492-5657`, `source/be_machine.c:2585-2635`
  - **Summary:** Building translated `ERUNTIME` tests under GCC TSan/ASan requires: (1) archiving only the 14 runtime `.c` files (`be_decompress.c`..`be_callc.c`, excluding interpreter-only `be_rterror.o`/`be_execute.o`/`be_debug.o`/`be_symtab.o`/`be_main.o` which sanitizer constructors force-link causing duplicate `MainScreen`), (2) launching TSan binaries under `setarch x86_64 -R` on Linux 6.6+/WSL2 to prevent ASLR mapping errors, and (3) marking the JIT callback template functions (`osx_cdecl_call_back`, `cdecl_call_back`, `call_back0..9`) with `EU_NO_SANITIZE` (`no_sanitize("thread")` / `no_sanitize("address")` guarded by `__SANITIZE_THREAD__`/`__SANITIZE_ADDRESS__`) so GCC does not emit PC-relative sanitizer calls that SIGSEGV after `CallBack()` copies raw bytes onto an `mmap` page (`595e5529`).

- **[INS-029]** | `2026-12-14` | `upstream-bug/asan` | `high` | `source/be_machine.c:123`, `source/be_runtime.c:125`
  - **Summary:** ASan caught a genuine upstream 64-bit `global-buffer-overflow` inside `eu_info()`: `be_runtime.c:125` defined `double eustart_time;` (8 bytes, matching `double current_time()`), while `be_machine.c:123` declared `extern eudouble eustart_time;` (16-byte `long double` on x86-64), causing a 16-byte read across the 8-byte global. Fixed in `595e5529` by changing `be_machine.c:123` to `extern double eustart_time;`.

- **[INS-030]** | `2026-12-14` | `wsl2/memory-limit` | `critical` | `AGENTS.md`
  - **Summary:** The WSL2 VM has ~3.8 GiB RAM + 1.0 GiB swap. Spawning unbounded background compiler jobs (`for f in *.c; do x86_64-w64-mingw32-gcc ... & done`, ~25 processes) exhausts RAM + swap and freezes the VM. Always bound cross-compilation parallelism to `xargs -P 2` / `-j2` (recorded permanently in `AGENTS.md`).

- **[INS-031]** | `2026-12-14` | `eui/routine-id-sync` | `high` | `source/be_symtab.c`, `source/be_execute.c`, `source/be_machine.c`, `source/be_task.c`, `tests/t_foreign_callback.e`
  - **Summary:** In `eui`, `e_routine[]` grows dynamically as `routine_id()` runs; if `pool_create()` spawns workers before the caller invokes `routine_id("my_job")`, workers would miss the new ID. Fixed in `844e3463` with a process-global mutex-protected `eu_g_routine_idx[]` table and lazy `eu_symtab_sync_routines()` so every thread resolves dynamic `routine_id()` identically to `euc`. Also, when testing `pthread_create` via FFI under TSan, resolve via `define_c_func(0, "pthread_create", ...)` (`RTLD_DEFAULT`) first so `libtsan`'s interceptor tracks the spawned foreign thread instead of bypassing it via `libc.so.6`.

- **[INS-032]** | `2026-12-14` | `euc/try-release` | `medium` | `include/std/try.e`, `tests/t_try.e`
  - **Summary:** `std/try.e` (`try_call`/`try_proc`/`try_or`) captures all `RTFatal` and `crash()` errors with natural global rollback. In `eui` (and `euc -debug`), dynamic divide-by-zero and bounds checks call `RTFatal`; in `euc` release builds, OpenEuphoria strips those checks into raw C `%`/`/` and pointer reads (hardware `SIGFPE` / OOB). Documented in `include/std/try.e`.

- **[INS-033]** | `2026-12-14` | `multiarch/linux-x86-pie-callback` | `critical` | `source/be_runtime.c:5565`, `source/be_machine.c:2598-2660`
  - **Summary:** Modern GCC 14 `i686-linux-gnu-gcc` defaults to `-fPIE` (even with `-no-pie` link flag), causing `(*general_ptr)` inside `cdecl_call_back()` to emit a PC-relative `call __x86.get_pc_thunk.ax` + GOT lookup that SIGSEGVs when `CallBack()` relocates the bytes onto an `mmap` page. Fixed in `45c0eb2d` by enabling `((cbfunc)general_ptr_magic)` + alignment-safe `memcmp`/`memcpy` patching on all 32-bit `__unix` targets (not `EUNIX`, which `Makefile.gnu` does not define!). Also added `__builtin___clear_cache()` for ARM/ARM64 icache coherence.

- **[INS-034]** | `2026-12-14` | `multiarch/arm64-callback-trampoline` | `critical` | `source/be_machine.c:2380,2590-2625`
  - **Summary:** Upstream OpenEuphoria's `CallBack()` byte-scanner always failed on `linux-arm64` (`missing magic (9)`) because AArch64 splits 64-bit constants across `movz`/`movk` instructions instead of emitting contiguous 8-byte literals. Fixed in `45c0eb2d` with a clean 88-byte native AArch64 trampoline (17 fixed instructions + 1 `nop` + two 8-byte-aligned PC-relative `ldr` literals for `cb_routine` and `general_ptr`). Verified on `qemu-aarch64` (`07_hybrid_tasks_and_ffi.ex`, `t_thread_ffi.e`, `t_foreign_callback.e`).

- **[INS-035]** | `2026-12-14` | `multiarch/armv7-glibc238` | `high` | `source/be_alloc.h:185`
  - **Summary:** Upstream `be_alloc.h:185` had `(!__GLIBC_PREREQ(2, 39) || defined(EARM))`, which redeclared obsolete non-`const` `strlcpy`/`strlcat` on ARMv7 even under glibc 2.38+ (`2.41`), breaking `linux-arm` compilation on GCC 14. Fixed in `45c0eb2d` to `(!__GLIBC_PREREQ(2, 38))`. Also, 32-bit Windows `msvcrt.dll` `qsort` requires explicit cdecl `'+'` prefix on both `define_c_proc(libc, "+qsort", ...)` and `call_back({'+', rid})` (`07_hybrid_tasks_and_ffi.ex`).

- **[INS-036]** | `2026-12-15` | `security/codeql` | `high` | `source/be_execute.c`, `source/be_runtime.c`, `source/be_machine.c`, `source/be_rterror.c`, `source/be_task.c`, `source/rbt.c`, `.github/workflows/euphoria.yml`
  - **Summary:** GitHub CodeQL scan found 29 legacy upstream alerts (0 in new threading code), including two genuine runtime bugs: (1) `be_execute.c:analyze_switch()` left `size_t debug_space` uninitialized and subtracted raw `snprintf` return values without clamping, risking stack overflow on `debug_buffer[500]`; (2) `be_execute.c:code_set_pointers()` omitted `MAX_OPCODE` from a 4-placeholder `RTFatal` format string. Fixed all 29 alerts using portable `<inttypes.h>` (`PRIdPTR`/`PRIuPTR`), `uintptr_t` overflow checks in `memcopy()`, `%p` in `rbt.c`, and `permissions: contents: read` + `workflow_dispatch`-only in `.github/workflows/euphoria.yml`.

- **[INS-037]** | `2026-12-16` | `windows/fpu-precision` | `high` | `source/be_thread.c`, `tests/t_threads.e`
  - **Summary:** On `windows-x64` (MinGW-w64), `eudouble` is 80-bit x87 `long double`. MinGW-w64's startup CRT sets the main thread's x87 FPU control word (`FCW`) to 64-bit extended precision (`0x037F`), while Win32 `_beginthreadex()` starts worker threads in MSVC's 53-bit default (`0x027F`), causing deterministic floating-point divergence between main and worker threads (e.g. Mandelbrot `840349` vs `835675`). Fixed by capturing the main thread's `FCW` via `fnstcw` in `eu_thread_runtime_init()` and restoring it via `fldcw` in `eu_worker_trampoline()` under `#if defined(__MINGW32__) && (defined(__x86_64__) || defined(__i386__))` (without touching foreign C threads). Do NOT rely on `msvcrt.dll` `_fpreset()`, which resets to 53-bit on many builds. Verified exact `840349` parity across seq, static, and pool workers.
