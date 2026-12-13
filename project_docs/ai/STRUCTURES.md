# OpenEuphoria Codebase Structures Map (Phase 1 Audited)

> Verified source map with exact file paths, line numbers, structs, global mutable state, and threading constraints.

## 1. Core Data Structures & Memory Layout

### `source/object.h` & `source/execute.h` (mirrored in `include/euphoria.h`)
- `typedef intptr_t object;` (`object.h:6`) — tagged word (3-bit shift for 8-byte aligned heap pointers):
  - `IS_ATOM_INT(ob)` (`execute.h:75`): `(intptr_t)(ob) > NOVALUE`
  - `IS_DBL_OR_SEQUENCE(ob)` (`execute.h:95`): `(object)(ob) < NOVALUE`
  - `SEQ_MASK` (`0x8000...`), `DBL_MASK` (`0xA000...`), `NOVALUE` (`0xBFFF...`)
- `struct s1` (`object.h:22-36`): 64-bit `{ object_ptr base; cleanup_ptr cleanup; intptr_t ref; intptr_t length; intptr_t postfill; }` (40B, `ref` at offset 16). 32-bit `{ base, length, ref, cleanup, postfill }` (20B, `ref` at offset 8).
- `struct d` (`object.h:44-52`): 64-bit `{ long double dbl; intptr_t ref; cleanup_ptr cleanup; }` (32B, `ref` at offset 16). 32-bit `{ double dbl; int ref; cleanup_ptr cleanup; }` (16B, `ref` at offset 8).
- **Invariant (`execute.h:114-117`):** `ref` MUST sit at the same byte offset in `struct s1` and `struct d` because `RefDS`/`DeRefDS` cast both via `DBL_PTR`/`SEQ_PTR`.
- **Non-atomic refcount macros (`execute.h:180-202`, `include/euphoria.h:210-221`):** `RefDS`, `Ref`, `DeRefDS`, `DeRefSP`, `DeRef`, `UNIQUE(seq) -> ref == 1`. Pure value semantics (COW) => **no reference cycles possible**.

### `source/symtab.h` & `source/execute.h`
- `struct IL fe` (`execute.h:230-238`, `be_execute.c:1070`): `{ symtab_entry *st; sline *sl; intptr_t *misc; char *lit; unsigned char **includes; object switches; object argv; }`. Note: `*(int*)fe.st` holds symbol count (`be_symtab.c:354`).
- `struct symtab_entry` (`symtab.h:26-86`):
  - **Offset 0 (`object obj`, `L27`)**: Single global live value slot for globals, locals, constants, AND interpreter private variables/params/temps!
  - `u.subp` (`L65-76`): `intptr_t *code` (`code[-1]` = length word), `symtab_entry *temps`, `struct private_block *saved_privates`, `int resident_task`, `unsigned int stack_space`, `symtab_entry *block`.
- `struct private_block` (`execute.h:241-245`): `{ int task_number; struct private_block *next; object block[1]; }`.

### `source/be_task.h` & `source/be_task.c`
- `struct tcb` (`be_task.h:50-72`): Task Control Block (`rid`, `tid`, `type`, `status`, timing fields, `args`, `mode`, union `{ struct interpreted_task; struct translated_task; }`).
- Translated tasks (`ERUNTIME`):
  - **Linux (`!_WIN32`, `be_task.c:44-46, 104-107, 1003-1040`):** Spawns 1 `pthread_create()` per task, serialized via global `task_mutex` + `task_condition`. (Upstream UB: task 0 calls `pthread_mutex_unlock` without initial lock; `release_task` calls `pthread_cancel` without join/detach.)
  - **Windows (`_WIN32`, `be_task.c:101-102, 982-996`):** Win32 Fibers (`ConvertThreadToFiber`, `CreateFiber`, `SwitchToFiber`, `DeleteFiber`).
- Interpreted tasks (`!ERUNTIME`, `be_task.c:917-963`): Swaps `tpc`, `expr_stack`, `expr_max`, `expr_limit`, `expr_top`, `stack_size`, calls `restore_privates((symtab_ptr)expr_top[-1])`. Uses `static intptr_t **code[3]` (`L919`) as launch stub.

## 2. Subsystem Threading Hazard Inventory (Target Migration Map)

### A. Convert to `_Thread_local` (Per-Thread State, Zero Lock Contention)
| File | Symbols / Lines | Notes |
|---|---|---|
| `be_alloc.c` | `d_list` (`L95`), `double_blocks` (`L973`), `double_blocks_allocated` (`L974`), `freeblk_list[14]` (`L104`, Win), `cache_size` (`L76`, Win), `low_on_space` (`L75`) | Note: `d_list` is used on BOTH Linux (`ESIMPLE_MALLOC`) and Windows (`MANAGED_MEM`)! |
| `be_execute.c` | `fe` (`L1070`), `expr_stack/max/limit/top` (`L246-250`), `stack_size` (`L249`), `tpc` (`L259`), `SymTabLen` (`L251`), `Executing` (`L255`) | Clone `fe.st` + rebase `code` & `e_routine[]` on interpreter thread spawn |
| `be_symtab.c` | `TopLevelSub` (`L33`), `e_routine` (`L36`), `e_cleanup` (`L37`), `e_routine_next` (`L38`), `e_routine_size` (`L43`), `last_s/start/end` (`L119-121`) | Per-thread `e_routine[]` preserves 1:1 `routine_id` numbering across threads |
| `be_task.c` | `tcb` (`L52`), `tcb_size` (`L53`), `current_task` (`L54`), `rt_first/ts_first` (`L61`), `clock_stopped` (`L62`), `id_wrap` (`L63`), `next_task_id` (`L64`), `save_clock` (`L635`), `stale_task` (`L786`), `earliest_task` (`L915`), `code[3]` (`L919`), `task_mutex`/`task_condition` (`L44-45`) | Gives every OS thread its own independent cooperative `task_*` scheduler! |
| `be_runtime.c` | `rhs_slice_target` (`L348`), `assign_slice_seq` (`L349`), `insert_pos` (`L118`), `hsieh_tempstr/size` (`L2727-2728`), `print_chars/lines/width/start/pretty/level/file/show_ascii` (`L3956-3963`), `seed1/seed2/rand_was_set` (`L355-356`), `setran::src` (`L2211`) | Eliminates all hot-path runtime races |
| `be_w.c` | `collect` (`L73`), `collect_next`, `collect_free` (`L300-301`) | Makes `sprintf()`/`sprint()` lock-free and 100% thread-safe |
| `be_machine.c` | `TempBuff[1040]` (`L139`) | Used heavily across `be_runtime.c`, `be_machine.c`, `be_callc.c`, `be_symtab.c`, `be_rterror.c` |
| `be_alloc.c` | `call_back_arg1..9`, `call_back_result` (`L77-79`) | Move to stack-local or TLS in `general_call_back`/`internal_general_call_back` |
| `compile.e` / `c_decl.e` | Module/global vars (`c_decl.e:786-822`) -> `_Thread_local struct eu_globals *eu_g`; scratch vars `temp_d`, `temp_dbl`, `peek*_addr`, `poke*_addr` (`compile.e:7475-7509`) -> stack-local or `_Thread_local` | Gives `euc` identical isolated-heap + parent-snapshot semantics as `eui` |

### B. Protect with OS Mutex / Fix Non-Reentrant Calls (Shared Process Resources)
| File | Symbols / Lines | Fix Required |
|---|---|---|
| `be_runtime.c` | `RHS_Slice` (`L3466-3481`) | **Bug fix:** stop overwriting `*(olda->base + startval + length) = NOVALUE` on `ref > 1`; copy by length counter |
| `be_runtime.c` | `user_file[40]` (`L354`), `last_r/w_file_no/ptr` (`L350-353`, `compile.e:6107-6147`) | Protect `user_file[]` table with mutex; disable/invalidate unsynced `last_*_file_*` cache |
| `be_runtime.c`, `be_machine.c` | `localtime()` (`be_runtime.c:2214,3563`, `be_machine.c:1268`) | Replace with `localtime_r` (POSIX) / `localtime_s` (Win32) |
| `be_w.c` | `expanded_string/ptr/end`, console handles/cursor/screen buffers (`L68-85, 286-308, 485-551, 685-952`) | Serialize console output & `show_console()` init with dedicated console mutex |
| `be_machine.c`, `be_callc.c` | `open_dll_list` (`L2069`), `c_routine[]` (`L141-143, 2266-2323`), `CallBack()` JIT page (`L2383-2423`), `crash_list` (`L2728`) | Protect registries and JIT page allocation with mutex (avoid toggling RWX on live pages) |
| `be_socket.c` | Win32 `eusock_wsastarted` + 26 fn ptrs (`L656-996, 1072`); POSIX `gethostbyname`/`gethostbyaddr`/`getservbyname`/`getservbyport`/`inet_ntoa` (`L1300-1486, 1920, 2043`) | One-time mutex/InitOnce for Winsock init; migrate POSIX calls to `getaddrinfo`/`getnameinfo`/`getservby*_r`/`inet_ntop` |
| `be_rterror.c` | `TPTempBuff`, `TempErrFile`, `TraceBack()`, `CleanUpError_va()` | Serialize fatal error dumping with crash mutex (or per-thread error capture) |
| `be_runtime.c` | `rt00[i].cleanup` (`DeleteRoutine` `L6408`) | Protect lazy `cleanup_ptr` caching with mutex |

### C. Self-Modifying Bytecode Sites in `be_execute.c`
1. `L_ASSIGN_OP_SUBS` (`L2234`): `pc[9] = pc[1]`
2. `L_ASSIGN_OP_SLICE` (`L2703`): `pc[10] = pc[1]`
3. `L_GLOBAL_INIT_CHECK` (`L2810`): `*(pc - 2) = opcode(NOP2)`
4. `L_FOR` / `L_FOR_I` (`L3817-3831`): patches `ENDFOR` opcode
5. `L_SWITCH_RT` / `analyze_switch()` (`L1557-1798`): rewrites `*tpc` and switch jump table
*(Note: With per-thread cloned `fe.st` + cloned/rebased `code`, all 5 remain safely thread-private without touching `do_exec`'s dispatch loop!)*
