# Euphoria Database System (EDS)

## Introduction

While Euphoria MT connects easily to external databases such as SQLite (via
`eu-sqlite`), PostgreSQL, or MySQL, many applications only need a compact,
zero-dependency embedded store. The **Euphoria Database System (EDS)**
(`std/eds.e`) stores arbitrary Euphoria objects directly on disk with no schema
boilerplate.

---

## EDS Database Structure

An EDS **database** is a single `.edb` file containing zero or more
**tables**. Each table has a **name** and zero or more **records**, where each
record pairs a unique **key** with a **data** value. Both key and data may be
*any* Euphoria object — atoms, strings, deeply nested sequences, or floating-point
values stored losslessly.

Records inside a table are kept sorted in ascending key order so lookups use
binary search. You can also access records directly by their 1-based **record
number** (from `1` to `db_table_size()`), though record numbers shift whenever
records are inserted or deleted.

```text
database: "mydata.edb"
    table: "passwords"
        record #1:  key: "jones"   data: "euphor123"
        record #2:  key: "smith"   data: "example456"

    table: "parts"
        record #1:  key: 134525    data: {"hammer", 15.95, 500}
        record #2:  key: 134526    data: {"saw", 25.95, 100}
        record #3:  key: 134530    data: {"screwdriver", 5.50, 1500}
```

*In keeping with the spirit of Euphoria, EDS imposes no fixed columns or
maximum lengths.* If records have no natural key, assign a unique integer key.

`std/eds.e` works identically across all supported Linux and Windows platforms,
and `.edb` files are portable across architectures when transferred in binary
mode.

---

## Accessing Data

To reduce argument repetition, EDS tracks a **current database** and a
**current table**:

- **Current Database:** Set by `db_open()`, `db_create()`, or `db_select()`.
  Closing or deleting the current database leaves it undefined.
- **Current Table:** Set by `db_create_table()`, `db_select_table()`, or
  `db_rename_table()`. Deleting the current table leaves it undefined.

Use `db_find_key()` to map a key to its record number via binary search, then
read or update records by number. Iterate all records sequentially from `1` to
`db_table_size()`.

---

## Storage Recycling & Compaction

Deleted space is placed on an internal free list and coalesced with adjacent
free blocks for reuse. Files do not shrink automatically on delete; call
`db_compress()` to rewrite the database and reclaim unused space.

---

## Multi-Process Locking & Thread Safety

EDS provides database-level locking (`LOCK_SHARED`, `LOCK_EXCLUSIVE`) to
coordinate separate processes accessing the same `.edb` file.

> [!WARNING]
> **`std/eds.e` has badge `serialized`:** Do not access the same open EDS
> database concurrently from multiple OS threads without external
> synchronization. Either dedicate a single owner thread (communicating over
> channels) or guard every EDS call sequence with a `mutex_*` lock from
> `std/thread.e`.

---

## Scalability

- Internal offsets are 4 bytes (theoretical 4 GiB limit; practical 2 GiB limit
  depending on C file offset limits).
- The index keeps 4 bytes of RAM per record in the current table (~4 MiB per
  million records).
- Binary search keeps lookups fast; inserts and deletes become slightly slower
  as a table grows very large.

> [!TIP]
> For multi-gigabyte datasets, SQL queries, WAL concurrency, or complex indexes,
> prefer the official **`eu-sqlite`** extension included in the Euphoria MT
> Bundle.

---

## Binary File Mode Warning

> [!CAUTION]
> **`.edb` files are binary files.** Always transfer them in binary mode (never
> ASCII/text mode) and never open/save them in a text editor. Translating LF
> (`10`) and CR (`13`) bytes corrupts the database. Back up important data
> regularly — Euphoria MT is provided without warranty against data loss.

## See Also

- [API Reference: `std/eds.e`](../std_eds.html)
- [Native Multithreading](threading.md)
