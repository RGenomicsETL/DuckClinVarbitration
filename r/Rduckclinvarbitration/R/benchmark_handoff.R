rclinvarbitration_handoff_pubmed_source_ordinal <- function(con, source_id, argument) {
  if (!is.character(source_id) || length(source_id) != 1L ||
      is.na(source_id) || !nzchar(source_id)) {
    stop("`", argument, "` must be a non-empty character scalar.", call. = FALSE)
  }
  source_sql <- rclinvarbitration_sql_string(source_id)
  row <- DBI::dbGetQuery(
    con,
    paste0(
      "SELECT source_ordinal FROM pubmed_sources WHERE source_id = ",
      source_sql
    )
  )
  if (nrow(row) != 1L) {
    stop("`", argument, "` is not an imported PubMed source.", call. = FALSE)
  }
  list(source_sql = source_sql, source_ordinal = as.numeric(row$source_ordinal[[1L]]))
}

rclinvarbitration_handoff_copy_parquet <- function(con, query, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  norm_path <- normalizePath(path, winslash = "/", mustWork = FALSE)
  DBI::dbExecute(
    con,
    paste0(
      "COPY (", query, ") TO ",
      rclinvarbitration_sql_string(norm_path),
      " (FORMAT PARQUET, COMPRESSION ZSTD)"
    )
  )
  row_count <- DBI::dbGetQuery(
    con,
    paste0("SELECT count(*) AS n FROM read_parquet(", rclinvarbitration_sql_string(norm_path), ")")
  )$n[[1L]]
  bytes <- as.numeric(file.info(norm_path)$size)
  sha256 <- rclinvarbitration_file_sha256(norm_path)
  list(path = norm_path, row_count = as.numeric(row_count), bytes = bytes, sha256 = sha256)
}

rclinvarbitration_file_sha256 <- function(path) {
  if (requireNamespace("openssl", quietly = TRUE)) {
    con_f <- file(path, open = "rb")
    on.exit(close(con_f), add = TRUE)
    return(as.character(openssl::sha256(con_f)))
  }
  if (nzchar(Sys.which("sha256sum"))) {
    out <- system2("sha256sum", shQuote(path), stdout = TRUE)
    return(strsplit(trimws(out[[1L]]), "[[:space:]]+")[[1L]][[1L]])
  }
  if (nzchar(Sys.which("shasum"))) {
    out <- system2("shasum", c("-a", "256", shQuote(path)), stdout = TRUE)
    return(strsplit(trimws(out[[1L]]), "[[:space:]]+")[[1L]][[1L]])
  }
  stop("Cannot compute SHA-256: install `openssl` or provide `sha256sum`/`shasum`.", call. = FALSE)
}

rclinvarbitration_pubmed_sections_as_of_sql <- function(source_sql) {
  paste0(
    "SELECT 'pubmed' AS provider_id, a.pmid AS article_id, a.pmid, ",
    "a.source_id AS version_id, a.source_ordinal, 'title' AS section, ",
    "CAST(NULL AS VARCHAR) AS subsection, a.article_title AS text, ",
    "CAST(0 AS UBIGINT) AS source_entity_ordinal, ",
    "'pubmed:' || CAST(a.pmid AS VARCHAR) || ':' || a.source_id || ':title:0' AS section_locator, ",
    "CAST(1 AS INTEGER) AS char_start, CAST(length(a.article_title) AS INTEGER) AS char_end ",
    "FROM pubmed_articles_as_of(", source_sql, ") a ",
    "WHERE a.article_title IS NOT NULL AND trim(a.article_title) <> '' ",
    "UNION ALL ",
    "SELECT 'pubmed' AS provider_id, ab.pmid AS article_id, ab.pmid, ",
    "ab.source_id AS version_id, a.source_ordinal, 'abstract' AS section, ",
    "ab.section AS subsection, ab.text, ab.source_entity_ordinal, ",
    "'pubmed:' || CAST(ab.pmid AS VARCHAR) || ':' || ab.source_id || ':abstract:' || ",
    "CAST(ab.source_entity_ordinal AS VARCHAR) AS section_locator, ",
    "CAST(1 AS INTEGER) AS char_start, CAST(length(ab.text) AS INTEGER) AS char_end ",
    "FROM pubmed_abstracts_as_of(", source_sql, ") ab ",
    "JOIN pubmed_articles_as_of(", source_sql, ") a USING (source_id, pmid) ",
    "ORDER BY pmid, version_id, section, source_entity_ordinal"
  )
}

#' Export a receipt-bound ClinVar/PubMed temporal benchmark handoff
#'
#' Writes a self-contained Parquet + receipt handoff directory for two declared
#' temporal epochs (`e0` engine cutoff and `e1` evaluator outcome). The `engine/e0/`
#' subtree contains only pre-cutoff ClinVar (`e0_clinvar_release_id`) and PubMed
#' (`e0_pubmed_source_id`) relations so post-cutoff rows are structurally
#' unavailable to downstream engines such as DuckClinSemantics or
#' VariantStoryBench. The `evaluator/` subtree carries the E0->E1 ClinVar disease
#' transitions with retained variation, allele, RCV, SCV, citation, and source
#' keys alongside the immutable PubMed event history (including deleted articles)
#' for evaluator-only historical checks.
#'
#' @param con A DuckDB DBI connection initialized with [rclinvarbitration_init()].
#' @param out_dir Output directory to create or populate.
#' @param e0_clinvar_release_id Imported ClinVar release ID for epoch E0 (engine cutoff).
#' @param e1_clinvar_release_id Imported ClinVar release ID for epoch E1 (evaluation outcome).
#' @param e0_pubmed_source_id Imported PubMed source ID for epoch E0 (engine cutoff).
#' @param e1_pubmed_source_id Imported PubMed source ID for epoch E1 (evaluation outcome).
#' @param profile_id Configured ClinVarbitration policy profile, default `"default"`.
#' @param rights_notice Rights/redistribution metadata recorded in the manifest.
#' @return Invisibly returns a list with `out_dir`, `receipt_path`,
#'   `manifest_path`, and the `manifest` data frame.
#' @export
rclinvarbitration_export_benchmark_handoff <- function(
    con,
    out_dir,
    e0_clinvar_release_id,
    e1_clinvar_release_id,
    e0_pubmed_source_id,
    e1_pubmed_source_id,
    profile_id = "default",
    rights_notice = "NCBI ClinVar and PubMed bibliographic metadata (public domain); full-text supplements are not bundled") {
  rclinvarbitration_init(con)
  if (!is.character(out_dir) || length(out_dir) != 1L || is.na(out_dir) || !nzchar(out_dir)) {
    stop("`out_dir` must be a non-empty character scalar.", call. = FALSE)
  }
  e0_cv_sql <- rclinvarbitration_transition_release_sql(con, e0_clinvar_release_id, "e0_clinvar_release_id")
  e1_cv_sql <- rclinvarbitration_transition_release_sql(con, e1_clinvar_release_id, "e1_clinvar_release_id")
  if (identical(e0_clinvar_release_id, e1_clinvar_release_id)) {
    stop("`e0_clinvar_release_id` and `e1_clinvar_release_id` must differ.", call. = FALSE)
  }
  rclinvarbitration_validate_profile(con, profile_id)
  profile_sql <- rclinvarbitration_sql_string(profile_id)
  policy_ver <- rclinvarbitration_policy_version()
  policy_sql <- rclinvarbitration_sql_string(policy_ver)

  e0_pm <- rclinvarbitration_handoff_pubmed_source_ordinal(con, e0_pubmed_source_id, "e0_pubmed_source_id")
  e1_pm <- rclinvarbitration_handoff_pubmed_source_ordinal(con, e1_pubmed_source_id, "e1_pubmed_source_id")
  if (e0_pm$source_ordinal > e1_pm$source_ordinal) {
    stop("`e0_pubmed_source_id` must not have a later source_ordinal than `e1_pubmed_source_id`.", call. = FALSE)
  }

  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  root <- normalizePath(out_dir, winslash = "/", mustWork = TRUE)

  # Disease transitions enriched with retained RCV, SCV, citation, placement, and source keys
  transitions_sql <- paste0(
    "WITH old_decisions AS (SELECT * FROM clinvar_policy_decisions WHERE ",
    "policy_version = ", policy_sql, " AND profile_id = ", profile_sql,
    " AND release_id = ", e0_cv_sql, "), ",
    "new_decisions AS (SELECT * FROM clinvar_policy_decisions WHERE ",
    "policy_version = ", policy_sql, " AND profile_id = ", profile_sql,
    " AND release_id = ", e1_cv_sql, "), ",
    "rcv_keys AS (SELECT release_id, vcv_accession, ",
    "string_agg(DISTINCT rcv_accession, ';' ORDER BY rcv_accession) AS rcv_accessions ",
    "FROM clinvar_rcv_assertions WHERE release_id IN (", e0_cv_sql, ", ", e1_cv_sql, ") ",
    "GROUP BY release_id, vcv_accession), ",
    "scv_keys AS (SELECT release_id, vcv_accession, ",
    "string_agg(DISTINCT scv_accession, ';' ORDER BY scv_accession) AS scv_accessions ",
    "FROM clinvar_scv_assertions WHERE release_id IN (", e0_cv_sql, ", ", e1_cv_sql, ") ",
    "GROUP BY release_id, vcv_accession), ",
    "cit_keys AS (SELECT release_id, vcv_accession, ",
    "string_agg(DISTINCT citation_id, ';' ORDER BY citation_id) AS citation_ids ",
    "FROM clinvar_literature_links WHERE release_id IN (", e0_cv_sql, ", ", e1_cv_sql, ") ",
    "GROUP BY release_id, vcv_accession) ",
    "SELECT ", policy_sql, " AS policy_version, ", profile_sql, " AS profile_id, ",
    e0_cv_sql, " AS old_release_id, ", e1_cv_sql, " AS new_release_id, ",
    "coalesce(o.vcv_accession, n.vcv_accession) AS vcv_accession, ",
    "coalesce(o.variation_id, n.variation_id) AS variation_id, ",
    "coalesce(o.allele_id, n.allele_id) AS allele_id, ",
    "coalesce(o.disease_key, n.disease_key) AS disease_key, ",
    "o.disease_database AS old_disease_database, n.disease_database AS new_disease_database, ",
    "o.disease_identifier AS old_disease_identifier, n.disease_identifier AS new_disease_identifier, ",
    "o.disease_name AS old_disease_name, n.disease_name AS new_disease_name, ",
    "o.policy_classification AS old_classification, n.policy_classification AS new_classification, ",
    "o.release_id IS NOT NULL AND n.release_id IS NOT NULL AND ",
    "o.policy_classification IS DISTINCT FROM n.policy_classification AS classification_changed, ",
    "o.gold_stars AS old_gold_stars, n.gold_stars AS new_gold_stars, ",
    "o.latest_date_last_evaluated AS old_latest_date_last_evaluated, ",
    "n.latest_date_last_evaluated AS new_latest_date_last_evaluated, ",
    "ro.rcv_accessions AS old_rcv_accessions, rn.rcv_accessions AS new_rcv_accessions, ",
    "so.scv_accessions AS old_scv_accessions, sn.scv_accessions AS new_scv_accessions, ",
    "co.citation_ids AS old_citation_ids, cn.citation_ids AS new_citation_ids, ",
    "CASE WHEN o.release_id IS NULL THEN 'inserted' ",
    "WHEN n.release_id IS NULL THEN 'withdrawn' ",
    "WHEN o.policy_classification IS DISTINCT FROM n.policy_classification ",
    "OR o.gold_stars IS DISTINCT FROM n.gold_stars ",
    "OR o.latest_date_last_evaluated IS DISTINCT FROM n.latest_date_last_evaluated ",
    "THEN 'changed' ELSE 'unchanged' END AS transition_status ",
    "FROM old_decisions o FULL OUTER JOIN new_decisions n ON ",
    "o.vcv_accession IS NOT DISTINCT FROM n.vcv_accession AND ",
    "o.allele_id IS NOT DISTINCT FROM n.allele_id AND ",
    "o.disease_key IS NOT DISTINCT FROM n.disease_key ",
    "LEFT JOIN rcv_keys ro ON ro.release_id = ", e0_cv_sql, " AND ro.vcv_accession = o.vcv_accession ",
    "LEFT JOIN rcv_keys rn ON rn.release_id = ", e1_cv_sql, " AND rn.vcv_accession = n.vcv_accession ",
    "LEFT JOIN scv_keys so ON so.release_id = ", e0_cv_sql, " AND so.vcv_accession = o.vcv_accession ",
    "LEFT JOIN scv_keys sn ON sn.release_id = ", e1_cv_sql, " AND sn.vcv_accession = n.vcv_accession ",
    "LEFT JOIN cit_keys co ON co.release_id = ", e0_cv_sql, " AND co.vcv_accession = o.vcv_accession ",
    "LEFT JOIN cit_keys cn ON cn.release_id = ", e1_cv_sql, " AND cn.vcv_accession = n.vcv_accession ",
    "ORDER BY vcv_accession, allele_id, disease_key"
  )

  exports <- list(
    # Engine-visible pre-cutoff E0 relations (strictly <= E0; no E1 rows)
    list(rel = "engine/e0/clinvar_release.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM clinvar_releases WHERE release_id = ", e0_cv_sql)),
    list(rel = "engine/e0/clinvar_policy_decisions.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM clinvar_policy_decisions WHERE release_id = ", e0_cv_sql,
                      " AND policy_version = ", policy_sql, " AND profile_id = ", profile_sql,
                      " ORDER BY vcv_accession, allele_id, disease_key")),
    list(rel = "engine/e0/clinvar_raw_submissions.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM clinvar_scv_assertions WHERE release_id = ", e0_cv_sql,
                      " ORDER BY vcv_accession, scv_accession")),
    list(rel = "engine/e0/clinvar_alleles.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM clinvar_alleles WHERE release_id = ", e0_cv_sql,
                      " ORDER BY vcv_accession, allele_id")),
    list(rel = "engine/e0/clinvar_placements.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM clinvar_vcf WHERE release_id = ", e0_cv_sql,
                      " ORDER BY assembly, contig, position, allele_id")),
    list(rel = "engine/e0/clinvar_rcv_assertions.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM clinvar_rcv_assertions WHERE release_id = ", e0_cv_sql,
                      " ORDER BY vcv_accession, rcv_accession")),
    list(rel = "engine/e0/clinvar_citations.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM clinvar_literature_links WHERE release_id = ", e0_cv_sql,
                      " ORDER BY vcv_accession, citation_type, citation_id")),
    list(rel = "engine/e0/pubmed_sources.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM pubmed_sources WHERE source_ordinal <= ",
                      sprintf("%.0f", e0_pm$source_ordinal), " ORDER BY source_ordinal")),
    list(rel = "engine/e0/pubmed_articles.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM pubmed_articles_as_of(", e0_pm$source_sql, ") ORDER BY pmid")),
    list(rel = "engine/e0/pubmed_sections.parquet", scope = "engine_e0",
         sql = rclinvarbitration_pubmed_sections_as_of_sql(e0_pm$source_sql)),
    list(rel = "engine/e0/pubmed_identifiers.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM pubmed_article_identifiers_as_of(", e0_pm$source_sql,
                      ") ORDER BY pmid, source_entity_ordinal")),
    list(rel = "engine/e0/pubmed_mesh_terms.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM pubmed_mesh_terms_as_of(", e0_pm$source_sql,
                      ") ORDER BY pmid, source_entity_ordinal")),
    list(rel = "engine/e0/pubmed_keywords.parquet", scope = "engine_e0",
         sql = paste0("SELECT * FROM pubmed_keywords_as_of(", e0_pm$source_sql,
                      ") ORDER BY pmid, source_entity_ordinal")),

    # Evaluator-only ground truth & immutable historical audit relations
    list(rel = "evaluator/clinvar_releases.parquet", scope = "evaluator",
         sql = paste0("SELECT * FROM clinvar_releases WHERE release_id IN (",
                      e0_cv_sql, ", ", e1_cv_sql, ") ORDER BY release_id")),
    list(rel = "evaluator/clinvar_disease_transitions.parquet", scope = "evaluator",
         sql = transitions_sql),
    list(rel = "evaluator/clinvar_e1_policy_decisions.parquet", scope = "evaluator",
         sql = paste0("SELECT * FROM clinvar_policy_decisions WHERE release_id = ", e1_cv_sql,
                      " AND policy_version = ", policy_sql, " AND profile_id = ", profile_sql,
                      " ORDER BY vcv_accession, allele_id, disease_key")),
    list(rel = "evaluator/clinvar_e1_raw_submissions.parquet", scope = "evaluator",
         sql = paste0("SELECT * FROM clinvar_scv_assertions WHERE release_id = ", e1_cv_sql,
                      " ORDER BY vcv_accession, scv_accession")),
    list(rel = "evaluator/pubmed_sources_history.parquet", scope = "evaluator",
         sql = paste0("SELECT * FROM pubmed_sources WHERE source_ordinal <= ",
                      sprintf("%.0f", e1_pm$source_ordinal), " ORDER BY source_ordinal")),
    list(rel = "evaluator/pubmed_article_events_history.parquet", scope = "evaluator",
         sql = paste0("SELECT * FROM pubmed_article_events WHERE source_ordinal <= ",
                      sprintf("%.0f", e1_pm$source_ordinal),
                      " ORDER BY source_ordinal, pmid")),
    list(rel = "evaluator/pubmed_e1_articles.parquet", scope = "evaluator",
         sql = paste0("SELECT * FROM pubmed_articles_as_of(", e1_pm$source_sql, ") ORDER BY pmid")),
    list(rel = "evaluator/pubmed_e1_sections.parquet", scope = "evaluator",
         sql = rclinvarbitration_pubmed_sections_as_of_sql(e1_pm$source_sql))
  )

  manifest_rows <- lapply(exports, function(item) {
    full_path <- file.path(root, item$rel)
    res <- rclinvarbitration_handoff_copy_parquet(con, item$sql, full_path)
    data.frame(
      relative_path = item$rel,
      scope = item$scope,
      row_count = res$row_count,
      bytes = res$bytes,
      sha256 = res$sha256,
      rights_notice = rights_notice,
      stringsAsFactors = FALSE
    )
  })
  manifest <- do.call(rbind, manifest_rows)

  manifest_path <- file.path(root, "manifest.tsv")
  utils::write.table(
    manifest,
    file = manifest_path,
    sep = "\t",
    row.names = FALSE,
    quote = FALSE
  )

  receipt_path <- file.path(root, "handoff_receipt.dcf")
  receipt_df <- data.frame(
    schema_version = "1",
    policy_version = policy_ver,
    profile_id = profile_id,
    e0_clinvar_release_id = e0_clinvar_release_id,
    e1_clinvar_release_id = e1_clinvar_release_id,
    e0_pubmed_source_id = e0_pubmed_source_id,
    e0_pubmed_source_ordinal = sprintf("%.0f", e0_pm$source_ordinal),
    e1_pubmed_source_id = e1_pubmed_source_id,
    e1_pubmed_source_ordinal = sprintf("%.0f", e1_pm$source_ordinal),
    manifest_sha256 = rclinvarbitration_file_sha256(manifest_path),
    rights_notice = rights_notice,
    stringsAsFactors = FALSE
  )
  write.dcf(receipt_df, file = receipt_path)

  invisible(list(
    out_dir = root,
    receipt_path = receipt_path,
    manifest_path = manifest_path,
    manifest = manifest
  ))
}
