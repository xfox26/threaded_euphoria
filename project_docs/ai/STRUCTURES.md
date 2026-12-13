# OpenEuphoria Codebase Structures Map

> Structured index of key directories, source files, and subsystems relevant to implementing native threads.
> Populated at high level in Phase 0; structs, globals, and opcodes will be detailed with exact line references in Phase 1.

## 1. Repository Layout
- `source/` — Compiler frontend (`.e`/`.ex`), C backend & runtime (`be_*.c`, `be_*.h`, `*.h`), PCRE (`pcre/`), build scripts (`configure`, `Makefile.gnu`, `build.mak`)
- `include/` — Standard library (`std/*.e`, `euphoria/*.e`) and C headers
- `tests/` — Unit test suite (`eutest`)
- `docs/` — Upstream OpenEuphoria language manual (do NOT mix fork dev docs here)
- `project_docs/` — Fork engineering documentation (`human/` and `ai/`)
- `AGENTS.md` (`GEMINI.md`, `CLAUDE.md` symlinks) — Permanent project agent rules

## 2. Critical Subsystems for Threading Analysis (Phase 1 Targets)

| Subsystem | Primary Files | Role | Threading Relevance |
| :--- | :--- | :--- | :--- |
| Cooperative Tasks | `source/be_task.c`, `source/be_task.h` | Task control blocks, scheduler, yield/kill/suspend | Reference API & current context-switching mechanism |
| Bytecode VM | `source/be_execute.c`, `source/be_execute.h`, `source/execute.h` | Interpreter dispatch loop, call stack, PC | Global VM registers, per-thread execution state |
| Core Runtime | `source/be_runtime.c`, `source/be_runtime.h` | Sequence/atom ops, COW mutation, slicing, slicing/append | Shared mutable globals, `Ref`/`DeRef`, COW safety |
| Memory & Objects | `source/object.h`, `source/be_alloc.c`, `source/be_alloc.h` | Object tagging, `s1`/`d` structs, refcounts, double cache, allocator | **Critical:** non-atomic refcounting, free-lists, double cache |
| Symbol Table | `source/be_symtab.c`, `source/be_symtab.h`, `source/symtab.h` | Runtime symbol entries (`SymTab`), private vars | **Critical:** private vars stored in `SymTab` entries! |
| Machine Primitives | `source/be_machine.c`, `source/be_machine.h` | `machine_func` / `machine_proc`, OS hooks | Entry point for new runtime primitives or builtins |
| C FFI | `source/be_callc.c`, `source/be_callc.h` | Dynamic C calls & callbacks | Thread-safety of FFI & callbacks from foreign threads |
| Error Handling | `source/be_rterror.c`, `source/be_rterror.h` | Runtime crash handler, stack trace, `ex.err` | Per-thread crash reporting & clean shutdown |
| Frontend / Parser | `source/parser.e`, `source/emit.e`, `source/keylist.e`, `source/reswords.e`, `source/opnames.e` | Syntax, builtins, IL opcodes | Adding new language primitives/keywords/opcodes |
| C Translator | `source/compile.e`, `source/c_out.e`, `source/buildsys.e` | Translates Euphoria IL to C linked with `eu.a` | Must emit thread-safe C code (`Ref`/`DeRef`, globals, thread entry) |
| Build System | `source/configure`, `source/Makefile.gnu`, `source/build.mak` | Multi-platform build & cross-compilation | Threading flags (`-pthread` / Win32) & cross-compile targets |
