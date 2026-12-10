# Locate the bundled Rduckclinvarbitration DuckDB extension

The package bundles one portable `C_STRUCT` artifact built against
DuckDB's stable `v1.5.6` C API. DuckDB negotiates that artifact on
`v1.5.6` and every newer engine, including the DuckDB `v2.0` line.
Engines older than `v1.5.6` are unsupported and raise an error.

## Usage

``` r
rclinvarbitration_extension_path(duckdb_version = NULL, duckdb_platform = NULL)
```

## Arguments

- duckdb_version:

  Exact DuckDB version, with or without a `v` prefix. `NULL` selects the
  version reported by the installed `duckdb` package.

- duckdb_platform:

  Exact platform reported by `PRAGMA platform`. `NULL` queries a
  temporary connection to the installed `duckdb` package. DuckDB
  distinguishes `windows_amd64` from R-devel's `windows_amd64_mingw`
  even though both artifacts contain the same MinGW-built machine code.

## Value

An absolute extension path.
