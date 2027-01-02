--****
-- # Keyword Data
--
-- Read-only lists of Euphoria language keywords, built-in routines, and
-- Euphoria MT standard library concurrency routines and constants for syntax
-- highlighters, editors, linters, and code-generation tools.
--
-- - **Namespace:** `keywords`
-- - **Include:** `include euphoria/keywords.e`
-- - **Thread-Safety:** Thread-safe (immutable constant sequences)
-- - **Platforms:** Linux, Windows, macOS, BSD
--
-- > [!TIP]
-- > In Euphoria MT 1.0.0, external tools and syntax highlighters can also run
-- > `eui --dump-builtins` to export a machine-readable JSON catalog (including
-- > `"product": "Euphoria MT"`, keywords, and built-in signatures) directly
-- > from the interpreter binary.
--
-- > [!NOTE]
-- > Used internally by `euphoria/tokenize.e` and `euphoria/syncolor.e`. For full
-- > IDE integration (hover docs, completion, diagnostics, semantic tokens), see
-- > **`eumt-lsp`**.

namespace keywords

--****
-- ## Constants

--**
-- Sequence of all Euphoria language keyword strings.
--
-- **See Also:**
-- `builtins`, `euphoria/tokenize.e`, `euphoria/syncolor.e`
public constant keywords = {
	"and",
	"as",
	"break",
	"by",
	"case",
	"constant",
	"continue",
    "deprecate",
	"do",
	"else",
	"elsedef",
	"elsif",
	"elsifdef",
	"end",
	"entry",
	"enum",
	"exit",
	"export",
	"fallthru",
	"for",
	"function",
	"global",
	"goto",
	"if",
	"ifdef",
	"include",
	"label",
	"loop",
	"namespace",
	"not",
	"or",
	"override",
	"procedure",
	"public",
	"retry",
	"return",
	"routine",
	"switch",
	"then",
	"to",
	"type",
	"until",
	"while",
	"with",
	"without",
	"xor"
}

--**
-- Sequence of Euphoria built-in routine and type names (mirrors
-- `source/keylist.e`).
--
-- > [!TIP]
-- > Prefer `eui --dump-builtins` when external tooling needs exact parameter
-- > signatures or machine-readable JSON metadata.
--
-- **See Also:**
-- `keywords`, `thread_routines`, `euphoria/tokenize.e`
public constant builtins = {
	"?",
	"abort",
	"and_bits",
	"append",
	"arctan",
	"atom",
	"c_func",
	"c_proc",
	"call",
	"call_func",
	"call_proc",
	"clear_screen",
	"close",
	"command_line",
	"compare",
	"cos",
	"date",
	"delete",
	"delete_routine",
	"equal",
	"find",
	"find_from",
	"floor",
	"get_key",
	"getc",
	"getenv",
	"gets",
	"hash",
	"head",
	"include_paths",
	"insert",
	"integer",
	"length",
	"log",
	"machine_func",
	"machine_proc",
	"match",
	"match_from",
	"mem_copy",
	"mem_set",
	"not_bits",
	"object",
	"open",
	"option_switches",
	"or_bits",
	"peek",
	"peek2s",
	"peek2u",
	"peek4s",
	"peek4u",
	"peek8s",
	"peek8u",
	"peek_longs",
	"peek_longu",
	"peek_pointer",
	"peeks",
	"peek_string",
	"pixel",
	"platform",
	"poke",
	"poke2",
	"poke4",
	"poke8",
	"poke_long",
	"poke_pointer",
	"position",
	"power",
	"prepend",
	"print",
	"printf",
	"profile",
	"puts",
	"rand",
	"remainder",
	"remove",
	"repeat",
	"replace",
	"routine_id",
	"sequence",
	"sin",
	"sizeof",
	"splice",
	"sprintf",
	"sqrt",
	"system",
	"system_exec",
	"tail",
	"tan",
	"task_clock_start",
	"task_clock_stop",
	"task_create",
	"task_list",
	"task_schedule",
	"task_self",
	"task_status",
	"task_suspend",
	"task_yield",
	"time",
	"trace",
	"warning",
	"xor_bits"
}

--**
-- Sequence of Euphoria MT standard library concurrency routine names (from
-- `std/thread.e`, `std/try.e`, `std/parallel.e`, and `std/process.e`).
--
-- **See Also:**
-- `thread_constants`, `std/thread.e`, `std/parallel.e`, `std/try.e`, `std/process.e`
public constant thread_routines = {
	"cancel_chan",
	"cancel_create",
	"cancel_destroy",
	"cancel_fire",
	"cancel_is_set",
	"cancel_wait",
	"chan_cap",
	"chan_close",
	"chan_create",
	"chan_destroy",
	"chan_is_closed",
	"chan_len",
	"chan_recv",
	"chan_select",
	"chan_send",
	"chan_try_recv",
	"chan_try_send",
	"cond_broadcast",
	"cond_create",
	"cond_destroy",
	"cond_signal",
	"cond_timedwait",
	"cond_wait",
	"frozen_at",
	"frozen_destroy",
	"frozen_get",
	"frozen_len",
	"frozen_slice",
	"mutex_create",
	"mutex_destroy",
	"mutex_lock",
	"mutex_trylock",
	"mutex_unlock",
	"par_filter",
	"par_map",
	"par_reduce",
	"par_sort",
	"par_walk_dir",
	"pool_await",
	"pool_create",
	"pool_map",
	"pool_shutdown",
	"pool_size",
	"pool_submit",
	"pool_submit_proc",
	"process_run",
	"shared_add",
	"shared_create",
	"shared_destroy",
	"shared_freeze",
	"shared_get",
	"shared_set",
	"thread_cpu_count",
	"thread_create",
	"thread_dump",
	"thread_error",
	"thread_get_crash_policy",
	"thread_join",
	"thread_join_all",
	"thread_list",
	"thread_recv",
	"thread_self",
	"thread_send",
	"thread_set_crash_policy",
	"thread_sleep",
	"thread_start",
	"thread_status",
	"thread_try_recv",
	"thread_yield",
	"try_call",
	"try_or",
	"try_proc"
}

--**
-- Sequence of Euphoria MT standard library concurrency constant names (from
-- `std/thread.e`, `std/try.e`, and `std/process.e`).
--
-- **See Also:**
-- `thread_routines`, `std/thread.e`, `std/try.e`, `std/process.e`
public constant thread_constants = {
	"CHAN_CLOSED",
	"CHAN_EMPTY",
	"CHAN_FULL",
	"CHAN_OK",
	"JOIN_ERROR",
	"JOIN_OK",
	"PROC_OK",
	"PROC_SPAWN_ERR",
	"PROC_TIMEOUT",
	"SELECT_CLOSED",
	"SELECT_RECV",
	"SELECT_SEND",
	"SELECT_TIMEOUT",
	"THREAD_CRASH_ABORT",
	"THREAD_CRASH_ISOLATE",
	"THREAD_ERROR",
	"THREAD_FINISHED",
	"THREAD_NOT_FOUND",
	"THREAD_RUNNING",
	"THREAD_SUSPENDED",
	"TRY_ERROR",
	"TRY_OK"
}
