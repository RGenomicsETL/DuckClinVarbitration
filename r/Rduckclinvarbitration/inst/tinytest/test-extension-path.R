# Stable C API v1 artifacts (ABI type C_STRUCT) cover every engine from the
# floor release upward, so one artifact serves engines with no exact bundle
# entry. For exact DuckDB v2.0.0 the package also bundles a dedicated C API v2
# host, while non-exact v2.0+ engines fall back to the portable stable C API v1
# floor because DuckDB requires an exact version match for V2 C API extensions.

if (!requireNamespace("duckdb", quietly = TRUE)) {
  exit_file("duckdb is not installed")
}

platform_con <- DBI::dbConnect(duckdb::duckdb())
platform <- DBI::dbGetQuery(platform_con, "PRAGMA platform")$platform
DBI::dbDisconnect(platform_con, shutdown = TRUE)

manifest <- system.file(
  "ext", "duckdb_capi", "versions.txt",
  package = "Rduckclinvarbitration", mustWork = TRUE
)
supported <- trimws(readLines(manifest, warn = FALSE))
supported <- supported[nzchar(supported) & !startsWith(supported, "#")]
floor <- Rduckclinvarbitration:::rclinvarbitration_stable_capi_version()

if (is.null(floor)) {
  exit_file("the bundled manifest declares no stable C API floor")
}

stable <- supported[
  Rduckclinvarbitration:::rclinvarbitration_release_version(supported) >=
    Rduckclinvarbitration:::rclinvarbitration_release_version(floor)
]
if (!length(stable)) exit_file("no stable C API artifact is bundled")

root <- system.file("ext", "build", package = "Rduckclinvarbitration", mustWork = TRUE)
bundled <- Rduckclinvarbitration:::rclinvarbitration_bundled_duckdb_versions(root)

# The stable floor release resolves to its own C_STRUCT artifact.
floor_path <- rclinvarbitration_extension_path(floor, platform)
expect_equal(basename(dirname(dirname(floor_path))), floor)

# Engines between the floor and the next bundle entry reuse the floor artifact.
expect_equal(
  rclinvarbitration_extension_path("v1.5.7", platform),
  floor_path
)

# A far-future engine falls back to the portable stable C API v1 floor artifact.
expect_equal(
  rclinvarbitration_extension_path("v9.9.9", platform),
  floor_path
)

if ("v2.0.0" %in% bundled) {
  # Exact v2.0.0 uses the dedicated C API v2 host; non-exact v2.0+ engines fall
  # back to the portable stable C API v1 floor because DuckDB requires an exact
  # version match for V2 C API extensions.
  v2_path <- normalizePath(
    file.path(root, "v2.0.0", platform, "duckclinvarbitration.duckdb_extension"),
    mustWork = TRUE
  )
  expect_equal(rclinvarbitration_extension_path("v2.0.0", platform), v2_path)
  expect_equal(rclinvarbitration_extension_path("v2.0.0-dev83386", platform), floor_path)
  expect_equal(rclinvarbitration_extension_path("v2.0.1", platform), floor_path)
  expect_equal(rclinvarbitration_extension_path("v2.7.3", platform), floor_path)
}

# An engine older than every bundled release has no artifact.
expect_error(rclinvarbitration_extension_path("v1.0.0", platform), "no artifact")
# Non-release version strings are rejected outright.
expect_error(
  rclinvarbitration_extension_path("not-a-version", platform),
  "exact release"
)
