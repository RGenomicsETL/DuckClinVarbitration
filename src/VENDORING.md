# Native dependency boundary

`src/duckclinvarbitration_extension.c` implements the DuckDB C entrypoint and
streaming ClinVar/PubMed readers with libxml2 `xmlTextReader*` and zlib `gz*`,
including the scanner cores in `src/rclinvarbitration_clinvar_core.inc` and
`src/rclinvarbitration_pubmed_core.inc`.

`duckdb_capi/v1.5.6/` contains the pinned DuckDB `v1.5.6` stable C API headers
and their `duckdb_headers.json` checksums. DuckDB stabilized every function this
extension uses in `v1.5.6`, so the extension builds one portable `C_STRUCT`
artifact recording C API `v1.5.6`. DuckDB negotiates that artifact on `v1.5.6`
and every newer engine, including the `v2.0` line. `duckdb_capi/stable_capi.txt`
and `duckdb_capi/versions.txt` both pin `v1.5.6`.
`tools/fetch_duckdb_headers.R --ref v1.5.6` updates headers explicitly.

The standalone CMake build resolves static libxml2 and zlib through vcpkg.
The libxml2 port exposes optional `iconv` and `zlib` features; both are off
here. Its portfile has no HTTP, FTP, Python or LZMA feature toggles. In the
local libxml2 2.15.1 vcpkg build, the CMake cache reports HTTP and Python
OFF; FTP and LZMA are not CMake options in that port. The extension does not
call those interfaces. vcpkg's static PIC archives are required on ELF
platforms; a distribution's non-PIC `libxml2.a` cannot make a shared module.
Only `duckclinvarbitration_init_c_api` is exported on ELF; the symbol guard
checks the resulting shared object.

The R front end stages the native sources and pinned `v1.5.6` headers using
`r/Rduckclinvarbitration/bootstrap.R` and builds the stable `C_STRUCT` artifact
offline during package installation. Its `configure` and `configure.win` use
host `pkg-config` for libxml2 and zlib; Rtools supplies static builds on
Windows.
