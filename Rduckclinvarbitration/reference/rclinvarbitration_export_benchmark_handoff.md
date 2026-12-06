# Export a receipt-bound ClinVar/PubMed temporal benchmark handoff

Writes a self-contained Parquet and receipt handoff directory for two
declared temporal epochs (`e0` engine cutoff and `e1` evaluator
outcome). The `engine/e0/` subtree contains only pre-cutoff ClinVar and
PubMed relations so post-cutoff rows are structurally unavailable to
downstream engines. The `evaluator/` subtree retains E0-\>E1 ClinVar
disease transitions with source keys and the immutable PubMed event
history (including deleted articles) for evaluator-only historical
checks.

## Usage

``` r
rclinvarbitration_export_benchmark_handoff(
  con,
  out_dir,
  e0_clinvar_release_id,
  e1_clinvar_release_id,
  e0_pubmed_source_id,
  e1_pubmed_source_id,
  profile_id = "default",
  rights_notice = "NCBI ClinVar and PubMed bibliographic metadata (public domain); full-text supplements are not bundled"
)
```

## Arguments

- con:

  A DuckDB DBI connection initialized with
  [`rclinvarbitration_init`](https://rgenomicsetl.github.io/DuckClinVarbitration/Rduckclinvarbitration/reference/rclinvarbitration_init.md).

- out_dir:

  Output directory to create or populate.

- e0_clinvar_release_id:

  Imported ClinVar release ID for epoch E0 (engine cutoff).

- e1_clinvar_release_id:

  Imported ClinVar release ID for epoch E1 (evaluation outcome).

- e0_pubmed_source_id:

  Imported PubMed source ID for epoch E0 (engine cutoff).

- e1_pubmed_source_id:

  Imported PubMed source ID for epoch E1 (evaluation outcome).

- profile_id:

  Configured ClinVarbitration policy profile, default `"default"`.

- rights_notice:

  Rights and redistribution metadata recorded in the manifest.

## Value

Invisibly returns a list with `out_dir`, `receipt_path`,
`manifest_path`, and the `manifest` data frame.
