# Stable C API v1.5.6 artifact (ABI type C_STRUCT) covers DuckDB v1.5.6 and
# every newer engine, including the DuckDB v2.0 line. Engines older than v1.5.6
# are unsupported.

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

expect_equal(floor, "v1.5.6")
expect_equal(supported, "v1.5.6")

root <- system.file("ext", "build", package = "Rduckclinvarbitration", mustWork = TRUE)
bundled <- Rduckclinvarbitration:::rclinvarbitration_bundled_duckdb_versions(root)
expect_equal(bundled, "v1.5.6")

# The stable floor release resolves to its own C_STRUCT artifact.
floor_path <- rclinvarbitration_extension_path(floor, platform)
expect_equal(basename(dirname(dirname(floor_path))), floor)

# Every newer engine, including DuckDB v2.0+, reuses the stable v1.5.6 artifact.
for (ver in c("v1.5.7", "v2.0.0", "v2.0.0-dev83386", "v2.0.1", "v2.7.3", "v9.9.9")) {
  expect_equal(rclinvarbitration_extension_path(ver, platform), floor_path)
}

# Engines older than v1.5.6 have no artifact.
expect_error(rclinvarbitration_extension_path("v1.5.5", platform), "no artifact")
expect_error(rclinvarbitration_extension_path("v1.0.0", platform), "no artifact")

# Non-release version strings are rejected outright.
expect_error(
  rclinvarbitration_extension_path("not-a-version", platform),
  "exact release"
)
