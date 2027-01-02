# User-Defined Pre-Processor

Euphoria's user-defined **pre-processor** lets you transform source files
transparently when running `eui` or compiling with `euc` — for example,
embedding build metadata, compiling DSLs, or supporting custom syntax.

Any executable, script, or compiled Euphoria shared library can serve as a
pre-processor if it obeys this contract:

- Accept `-i <filename>` (input file to read and transform).
- Accept `-o <filename>` (output file to write).
- Exit with status `0` on success, or non-zero on failure.

---

## Quick Example (`datesub.ex`)

This pre-processor replaces every occurrence of `@DATE@` with the current date:

```euphoria
-- datesub.ex
include std/datetime.e -- now() and format()
include std/io.e       -- read_file() and write_file()
include std/search.e   -- match_replace()

sequence cmds = command_line()
sequence inFileName, outFileName

for i = 3 to length(cmds) do
    switch cmds[i] do
        case "-i" then
            inFileName = cmds[i + 1]
        case "-o" then
            outFileName = cmds[i + 1]
    end switch
end for

sequence content = read_file(inFileName)
content = match_replace("@DATE@", content, format(now()))
write_file(outFileName, content)
```

Given `thedate.eui`:

```euphoria
puts(1, "The date this was run is @DATE@\n")
```

Run it without and with the pre-processor:

```bash
# Without pre-processor
eui thedate.eui
# Output: The date this was run is @DATE@

# With pre-processor
eui -p eui:datesub.ex thedate.eui
# Output: The date this was run is 2027-01-02 04:00:00
```

The `-p` argument has two required sections and one optional section,
separated by colons (`:`):

- `e,ex` — comma-separated file extensions to pre-process.
- `datesub.ex` — pre-processor script, executable, or shared library.
- *optional* — extra arguments forwarded to the pre-processor.

---

## Caching & Command-Line Options

Euphoria tracks modification timestamps and caches pre-processed outputs so
unchanged files are not re-processed on every run.

| Option | Description |
| :--- | :--- |
| `-p <exts:cmd[:opts]>` | Register a pre-processor for comma-separated file extensions. Multiple `-p` switches may be specified. |
| `-pf` | Force re-running pre-processors even when source timestamps are unchanged (useful while developing the pre-processor itself). |

Examples:

```bash
# Pass optional flags to a shared-library pre-processor
eui -p "de,dex,dew:dot4.so:-verbose -no-dbc" app.ex

# Register multiple pre-processors simultaneously
eui -p e,ex:datesub.ex -p de,dex:dot4.so -p le,lex:literate.ex hello.ex
```

To avoid repeating `-p` on every invocation, store defaults inside `eu.cfg`:

```ini
-p le,lex:literate.ex
-p ei,eui:datesub.ex
```

---

## Shared Library Interface (`-dll` / `-so`)

Spawning a separate process for every included file adds startup overhead.
Compile your pre-processor into a shared library (`.so` on Linux, `.dll` on
Windows) exporting `public function preprocess(inFileName, outFileName, options = {})`:

```euphoria
include std/datetime.e
include std/io.e
include std/search.e

public function preprocess(sequence inFileName, sequence outFileName,
        sequence options = {})
    sequence content = read_file(inFileName)
    content = match_replace("@DATE@", content, format(now()))
    write_file(outFileName, content)
    return 0
end function

ifdef not EUC_DLL then
    sequence cmds = command_line()
    sequence inFileName, outFileName
    for i = 3 to length(cmds) do
        switch cmds[i] do
            case "-i" then
                inFileName = cmds[i + 1]
            case "-o" then
                outFileName = cmds[i + 1]
        end switch
    end for
    preprocess(inFileName, outFileName)
end ifdef
```

Build and run:

```bash
# Linux
euc -so datesub.ex
eui -p eui:datesub.so thedate.eui

# Windows
euc -dll datesub.ex
eui -p eui:datesub.dll thedate.eui
```

> [!TIP]
> See `demo/preproc/` for complete pre-processor examples including
> `datesub.ex`, `ETML`, and `literate`.

## See Also

- [Euphoria to C Translator](translator.md)
- [Using Euphoria MT](../intro/using.md)
