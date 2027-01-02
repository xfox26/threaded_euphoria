# Indirect Routine Calling

Euphoria does not expose raw function pointers. Instead, it provides two safe
mechanisms for indirect calls:

1. **Euphoria routine IDs** (`routine_id()`, `call_func()`, `call_proc()`) for
   calling Euphoria code dynamically — including spawning threads and tasks.
2. **Machine interface calls** (`machine_func()`, `machine_proc()`) for
   low-level runtime internals used by the standard library.

---

## Indirectly Calling a Euphoria Routine

### Getting a Routine Identifier

Any Euphoria routine currently in scope can be looked up by name with the
built-in `routine_id()` function:

```euphoria
include std/get.e

constant value_id = routine_id("value")
```

`routine_id()` returns a non-negative integer on success, or `-1` if the
routine is not found or not visible in scope (`public`, `export`, or `global`
for routines in other files). Once obtained, the ID remains valid even if the
symbol later leaves scope.

> [!NOTE]
> `routine_id()` only applies to routines written in Euphoria — not built-in
> routines implemented directly in the C backend. To pass a built-in to
> `pool_map()`, `par_map()`, or `thread_create()`, wrap it in a small Euphoria
> function.

### Calling Functions with `call_func()`

```euphoria
include std/get.e

constant value_id = routine_id("value")
sequence result = call_func(value_id, {"Model 36A", 6, GET_LONG_ANSWER})
-- result is {GET_SUCCESS, 36, 4, 1}
```

### Calling Procedures with `call_proc()`

```euphoria
include std/pretty.e

constant pretty_id = routine_id("pretty_print")
call_proc(pretty_id, {1, some_object, some_options})
```

> [!WARNING]
> Unlike `c_proc()`, `call_proc()` can **only** invoke Euphoria procedures —
> not functions. And when calling any Euphoria routine via `call_func()` or
> `call_proc()`, you must supply the **full** parameter list, including any
> defaulted arguments.

### Why Call Indirectly?

Indirect calls power callbacks, plugin dispatch tables, cooperative tasks
(`task_create()`), worker threads (`thread_create()`), and parallel helpers
(`par_map()`, `pool_map()`):

```euphoria
integer foo_id

function foo_dev1(integer y)
    return y + 1
end function

function foo_dev2(integer y)
    return y - 1
end function

function foo_dev3(integer y)
    return y * y - 3
end function

function bar(integer x)
    return call_func(foo_id, {x})
end function

switch user_opt("dev") do
    case 1 then
        foo_id = routine_id("foo_dev1")
    case 2 then
        foo_id = routine_id("foo_dev2")
    case else
        foo_id = routine_id("foo_dev3")
end switch
```

> [!TIP]
> In **Euphoria MT**, you can also discard a function's return value directly
> when calling it normally (`my_func(x)` instead of legacy `{} = my_func(x)`).

---

## Calling Euphoria Internals (`machine_func` / `machine_proc`)

Standard library modules bridge to platform-specific C runtime internals via
`machine_func(id, argument)` and `machine_proc(id, argument)`. Application
code rarely needs to call these directly.

```euphoria
machine_proc(id, argument)
object result = machine_func(id, argument)
```

Known opcode IDs are defined in `source/execute.h` (for example,
`M_PARSE_SCINOT = 356`, `M_FENV = 357`, `M_ERR_OPTIONS = 360`).

## See Also

- [Native Multithreading](threading.md)
- [Cooperative Multitasking](tasking.md)
- [Runtime Internals](../language/internals.md)
