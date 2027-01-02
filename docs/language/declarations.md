# Declarations & Scope

## Reserved Words and Built-Ins

Identifiers may be of any length, are **case-sensitive**, and must start with a letter or underscore followed by letters, digits, or underscores. The following **reserved words** cannot be used as identifiers:

```euphoria
and             export           public
as              fallthru         retry
break           for              return
by              function         routine
case            global           switch
constant        goto             then
continue        if               to
do              ifdef            type
else            include          until
elsedef         label            while
elsif           loop             with
elsifdef        namespace        without
end             not              xor
entry           or
enum            override
exit            procedure
```

The built-in routines listed below are predefined in the reserved `eu:` namespace. Avoid shadowing them unless intentionally using `override`:

```euphoria
abort           getenv          peek4s          system
and_bits        gets            peek4u          system_exec
append          hash            peeks           tail
arctan          head            platform        tan
atom            include_paths   poke            task_clock_start
c_func          insert          poke2           task_clock_stop
c_proc          integer         poke4           task_create
call            length          position        task_list
call_func       log             power           task_schedule
call_proc       machine_func    prepend         task_self
clear_screen    machine_proc    print           task_status
close           match           printf          task_suspend
command_line    match_from      puts            task_yield
compare         mem_copy        rand            time
cos             mem_set         remainder       trace
date            not_bits        remove          xor_bits
delete          object          repeat          ?
delete_routine  open            replace         &
equal           option_switches routine_id      $
find            or_bits         sequence
find_from       peek            sin
floor           peek_string     splice
get_key         peek2s          sprintf
getc            peek2u          sqrt
```

Identifiers can name procedures, functions, types, variables, constants, enums, and namespaces.

## Routines

### Procedures

Procedures perform actions and do not return a value:

```euphoria
procedure plot(integer x, integer y)
    position(x, y)
    puts(1, '*')
end procedure
```

Arguments are passed by value with copy-on-write (COW) sharing: assigning `x = y` or passing a large sequence does **not** copy memory until the sequence is mutated.

### Functions and Return-Value Discard

Functions return any Euphoria object (return a sequence to yield multiple values):

```euphoria
function max(atom a, atom b)
    if a >= b then
        return a
    end if
    return b
end function
```

> [!TIP]
> **Direct return-value discard:** In Euphoria MT, you can call a function as a statement to discard its return value directly — no legacy `{} = func()` dummy assignment is needed:
> ```euphoria
> thread_join(tid)        -- preferred in Euphoria MT
> -- {} = thread_join(tid) -- unnecessary legacy idiom
> ```

### Default Parameters

Any parameter (not only trailing ones) can specify a default expression, which may reference earlier parameters. Omit trailing defaults or pass `?` as a placeholder:

```euphoria
procedure greet(sequence name = "World", integer count = 1)
    for i = 1 to count do
        puts(1, "Hello, " & name & "\n")
    end for
end procedure

greet()          -- Hello, World
greet(?, 2)      -- Hello, World (twice)
greet("MT", 3)   -- Hello, MT (three times)
```

### Types

A `type` is a special single-parameter function that returns non-zero (valid) or `0` (invalid) to guard variable assignments and parameter calls.

## Variables, Constants, and Enums

### Variables

Variables must be declared with a type. Reading a variable before assigning a value raises a clear runtime error. Combine declaration and initialization whenever practical:

```euphoria
integer count = 0
object anything = {}
```

To initialize a local variable using a module-level variable of the same name, declare a `namespace` for the file and qualify the module symbol:

```euphoria
namespace app
integer n = 5

procedure show()
    integer n = app:n + 2
    ? n -- 7
end procedure
```

### Constants

Constants are locked to their initial value and must be declared outside any routine. Initializers may be arbitrary expressions, including function calls:

```euphoria
constant MAX = 100
constant UPPER = MAX - 10, LOWER = 5
constant NAMES = {"Fred", "George", "Larry"}
```

### Enums and `enum type`

Enums define sequential numeric constants starting at `1` by default, with optional explicit values, `by DELTA` step expressions (`+`, `-`, `*`, `/`), and a trailing `$` sentinel:

```euphoria
enum ONE, TWO, THREE, ABC = 10, DEF, XYZ -- 1, 2, 3, 10, 11, 12
enum by 2 A, B, C = 6, D                 -- 1, 3, 6, 8
enum by * 2 BIT0, BIT1, BIT2, BIT3       -- 1, 2, 4, 8
enum by / 2 HALF0 = 5, HALF1, HALF2      -- 5, 2.5, 1.25
```

An `enum type` defines both the constants and a user-defined type restricting values to that set:

```euphoria
enum type RGBA RED, GREEN, BLUE, ALPHA end type

procedure set_channel(RGBA ch)
    -- accepts only RED, GREEN, BLUE, or ALPHA
end procedure
```

> [!IMPORTANT]
> When calling an `enum type` directly as a function, any **non-zero** return value means true — do not assume it equals `1`. Write `if color(x) then` or `if color(x) != 0 then`.

## Predefined and User-Defined Types

The four predefined types are `object`, `sequence`, `atom`, and `integer`:

| Type | Range / Allowed Values |
| :--- | :--- |
| `integer` (32-bit platforms) | **31-bit signed:** `-1,073,741,824` to `+1,073,741,823` (`-2^30` to `2^30 - 1`) |
| `integer` (64-bit platforms) | **63-bit signed:** `-4,611,686,018,427,387,904` to `+4,611,686,018,427,387,903` (`-2^62` to `2^62 - 1`) |
| `atom` | Any IEEE 754 double: exact integers up to `±2^53` (`~9e15`), floats up to `±1e308` |
| `sequence` | Ordered 1-based collection of zero or more objects |
| `object` | Any atom or sequence |

> [!WARNING]
> **Always use `atom` for pointers, handles, and large arithmetic.** On 32-bit platforms an `integer` cannot hold a full 32-bit memory address. On both 32-bit and 64-bit platforms, multiplying or summing large `integer` values can exceed the `integer` range and promote to an `atom`.

### User-Defined Types

```euphoria
type hour(integer x)
    return x >= 0 and x <= 23
end type

hour h = 10   -- ok
h = 25        -- runtime type-check failure
```

Types validate invariants on assignments and calls; they cannot modify the value being checked. Runtime type checking is enabled by default and can be toggled between routines with `with type_check` / `without type_check` (subscript and uninitialized-variable checks remain active even with `without type_check`).

## Scope & Visibility

Euphoria supports forward references (including mutual recursion) within a file and across scopes.

| Scope | Visibility |
| :--- | :--- |
| Block (`if`/`for`/`while`/`loop`/`switch`) | From declaration to end of that block (or `elsif`/`else`). |
| Private (inside a routine) | From declaration to `end procedure` / `end function` / `end type`. |
| Local (file-level, no modifier) | Current file only (module variables from declaration to EOF; routines anywhere in the file). |
| `export` | Current file and files that **directly** `include` it (not re-exported by `public include`). |
| `public` | Current file, files that `include` it, and files that include a module using `public include`. |
| `global` | Entire include tree across the application (use sparingly; prefer `public` or `export`). |

> [!TIP]
> Prefer the narrowest scope possible: `private` → local → `export` → `public`. Reserve `global` for rare cases to prevent symbol collisions.

Note that in Euphoria MT's [native multithreading model](../guides/threading.md), each spawned worker thread receives an isolated snapshot of initialized module globals — mutating a module variable inside a worker does **not** race with other threads.

### Namespaces

Namespaces disambiguate colliding symbols across files and make API calls explicit:

```euphoria
include johns_file.e as john
include bills_file.e as bill

john:x += 1
bill:x += 2
```

A library can declare a default namespace at the top of its file:

```euphoria
namespace mylib
```

The reserved namespace **`eu`** always refers to Euphoria's built-in routines (useful when a built-in has been overridden):

```euphoria
include custom_find.e as cf
integer a = cf:find(item)
integer b = eu:find(item, list)
```

Multi-file libraries use `public include` to expose submodules through a single namespace:

```euphoria
-- lib.e
namespace lib
public include sublib.e

public procedure main()
end procedure
```

### Shadowing and `override`

Declaring a local or private variable with the same name as a file-level or imported symbol *shadows* the outer symbol. Re-declaring a name inside the same block or routine is an error.

To intentionally replace an existing `global`, `public`, or `export` symbol (or a built-in), mark the declaration with `override`:

```euphoria
override procedure puts(integer fn, object text)
    eu:puts(log_file, text)
    eu:puts(fn, text)
end procedure
```

Without `override`, Euphoria chooses a built-in over a user routine of the same name and emits a warning.

## Deprecation

Prefix a routine declaration with `deprecate` (before the scope modifier) to emit a warning whenever callers use it:

```euphoria
deprecate public procedure say_hello(sequence name)
    printf(1, "Hello, %s\n", {name})
end procedure
```

## Conditional Compilation (`ifdef`)

Use `EUMT`, `EUMT_1`, `EUMT_1_0`, and `EUMT_1_0_0` (replacing legacy `EU4_2`) when writing version-gated declarations or compatibility shims. See [Branching Statements](branching.md#ifdef-statement).
