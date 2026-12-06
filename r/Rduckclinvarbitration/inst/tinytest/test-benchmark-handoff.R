con <- DBI::dbConnect(duckdb::duckdb())
rclinvarbitration_init(con)

# Seed E0 and E1 ClinVar releases
DBI::dbExecute(con, "
  INSERT INTO clinvar_releases (release_id, source_path) VALUES
    ('bench-e0', 'e0-fixture'),
    ('bench-e1', 'e1-fixture')
")

add_epoch_variant <- function(release_id, vcv, var_id, allele_id, disease_id,
                              disease_name, classification, evaluated,
                              chrom = "17", pos = 43094464L, ref = "C", alt = "T",
                              pmid = "12345678") {
  p <- paste(release_id, vcv, disease_id, sep = "|")
  DBI::dbAppendTable(con, "clinvar", data.frame(
    release_id = release_id,
    record_kind = c("variation", "allele", "location", "rcv_assertion", "scv_assertion", "condition", "citation"),
    record_key = paste(p, c("var", "allele", "loc", "rcv", "scv", "cond", "cit"), sep = "|"),
    record_ordinal = 1,
    source_ordinal = c(NA, NA, 1, 1, 1, NA, 1),
    vcv_accession = vcv,
    scv_entity_id = c(NA, NA, NA, NA, paste0(p, "|scv"), paste0(p, "|scv"), paste0(p, "|scv")),
    entity_id = c(
      paste0(p, "|var"), paste0(p, "|allele"), paste0(p, "|loc"),
      paste0(p, "|rcv"), paste0(p, "|scv"), paste0(p, "|cond"), paste0(p, "|cit")
    ),
    parent_type = c(NA, NA, "allele", NA, NA, "scv_assertion", "scv_assertion"),
    parent_id = c(NA, NA, paste0(p, "|allele"), NA, NA, paste0(p, "|scv"), paste0(p, "|scv")),
    variation_id = c(var_id, NA, NA, NA, NA, NA, NA),
    allele_id = c(NA, allele_id, NA, NA, NA, NA, NA),
    accession = c(NA, NA, NA, paste0("RCV", var_id), paste0("SCV", var_id), NA, NA),
    version = c(NA, NA, NA, 1, 1, NA, NA),
    classification = c(NA, NA, NA, classification, classification, NA, NA),
    review_status = c(NA, NA, NA, "criteria provided, single submitter",
                      "criteria provided, single submitter", NA, NA),
    date_last_evaluated = as.Date(c(NA, NA, NA, evaluated, evaluated, NA, NA)),
    assembly = c(NA, NA, "GRCh38", NA, NA, NA, NA),
    chromosome = c(NA, NA, chrom, NA, NA, NA, NA),
    sequence_accession = c(NA, NA, "NC_000017.11", NA, NA, NA, NA),
    position_vcf = c(NA, NA, pos, NA, NA, NA, NA),
    reference_allele_vcf = c(NA, NA, ref, NA, NA, NA, NA),
    alternate_allele_vcf = c(NA, NA, alt, NA, NA, NA, NA),
    context_type = c(NA, NA, NA, NA, NA, "scv_assertion", "scv_assertion"),
    context_id = c(NA, NA, NA, NA, NA, paste0(p, "|scv"), paste0(p, "|scv")),
    database_name = c(NA, NA, NA, NA, NA, "OMIM", "PubMed"),
    database_id = c(NA, NA, NA, NA, NA, disease_id, pmid),
    preferred_name = c(NA, NA, NA, NA, NA, disease_name, NA)
  ))
}

# E0 -> E1: changed (1001), withdrawn (1002), inserted (1003), unchanged (1004)
add_epoch_variant("bench-e0", "VCV000001001", 1001, 2001, "1", "Hereditary cancer", "Uncertain significance", "2020-01-01", pmid = "111111")
add_epoch_variant("bench-e1", "VCV000001001", 1001, 2001, "1", "Hereditary cancer", "Pathogenic", "2025-02-01", pmid = "222222")
add_epoch_variant("bench-e0", "VCV000001002", 1002, 2002, "2", "Withdrawn syndrome", "Pathogenic", "2020-01-01", pmid = "111111")
add_epoch_variant("bench-e1", "VCV000001003", 1003, 2003, "3", "Inserted syndrome", "Likely pathogenic", "2025-03-01", pmid = "333333")
add_epoch_variant("bench-e0", "VCV000001004", 1004, 2004, "4", "Stable syndrome", "Benign", "2020-01-01", pmid = "111111")
add_epoch_variant("bench-e1", "VCV000001004", 1004, 2004, "4", "Stable syndrome", "Benign", "2020-01-01", pmid = "111111")

# Seed PubMed baseline (E0) and update (E1) with explicit deletion + post-cutoff article
DBI::dbExecute(con, "
  INSERT INTO pubmed_sources (source_id, source_ordinal, source_provider, source_path, source_kind, source_bytes) VALUES
    ('pm-e0', 1, 'pubmed', 'pm-e0.xml.gz', 'baseline', 1000),
    ('pm-e1', 2, 'pubmed', 'pm-e1.xml.gz', 'update', 500)
")
DBI::dbExecute(con, "
  INSERT INTO pubmed_articles (source_id, pmid, source_kind, source_record_ordinal, article_title, publication_date, source_date, is_deleted) VALUES
    ('pm-e0', 111111, 'baseline', 1, 'Baseline retained paper', DATE '2020-01-01', DATE '2020-01-02', FALSE),
    ('pm-e0', 222222, 'baseline', 2, 'Paper later deleted in E1', DATE '2020-02-01', DATE '2020-02-02', FALSE),
    ('pm-e1', 222222, 'update',   1, NULL, NULL, DATE '2025-02-01', TRUE),
    ('pm-e1', 333333, 'update',   2, 'Post-cutoff E1 paper', DATE '2025-03-01', DATE '2025-03-02', FALSE)
")
DBI::dbExecute(con, "
  INSERT INTO pubmed_abstracts (source_id, pmid, source_record_ordinal, source_entity_ordinal, section, text) VALUES
    ('pm-e0', 111111, 1, 1, 'RESULTS', 'Functional assay confirmed loss of function.'),
    ('pm-e0', 222222, 2, 1, 'BACKGROUND', 'Initial report prior to retraction.'),
    ('pm-e1', 333333, 2, 1, 'RESULTS', 'New post-cutoff cohort evidence.')
")

out_dir <- tempfile("clinvar-bench-handoff-")

res <- rclinvarbitration_export_benchmark_handoff(
  con = con,
  out_dir = out_dir,
  e0_clinvar_release_id = "bench-e0",
  e1_clinvar_release_id = "bench-e1",
  e0_pubmed_source_id = "pm-e0",
  e1_pubmed_source_id = "pm-e1"
)

expect_true(file.exists(res$receipt_path))
expect_true(file.exists(res$manifest_path))
expect_true(all(nzchar(res$manifest$sha256)))
expect_true(all(grepl("public domain", res$manifest$rights_notice, fixed = TRUE)))

# Verify standalone consumption in a fresh DuckDB connection (no Rduckclinvarbitration init needed)
reader <- DBI::dbConnect(duckdb::duckdb())

# 1. Engine E0 contains ZERO post-cutoff ClinVar E1 rows and ZERO post-cutoff PubMed E1 rows
e0_cv <- DBI::dbGetQuery(reader, sprintf(
  "SELECT * FROM read_parquet('%s/engine/e0/clinvar_policy_decisions.parquet')", out_dir
))
expect_true(all(e0_cv$release_id == "bench-e0"))
expect_false("VCV000001003" %in% e0_cv$vcv_accession)

e0_pm <- DBI::dbGetQuery(reader, sprintf(
  "SELECT * FROM read_parquet('%s/engine/e0/pubmed_articles.parquet')", out_dir
))
expect_equal(sort(e0_pm$pmid), c("111111", "222222"))
expect_false("333333" %in% e0_pm$pmid)

# 2. Stable section locators and exact character spans in E0 PubMed sections
e0_sec <- DBI::dbGetQuery(reader, sprintf(
  "SELECT * FROM read_parquet('%s/engine/e0/pubmed_sections.parquet')", out_dir
))
expect_true(all(startsWith(e0_sec$section_locator, "pubmed:")))
expect_true(all(e0_sec$char_start == 1L))
expect_equal(e0_sec$char_end, nchar(e0_sec$text))

# 3. PubMed deletion fixture: visible in E0, absent in E1 active view, recovered in historical events
e1_pm <- DBI::dbGetQuery(reader, sprintf(
  "SELECT * FROM read_parquet('%s/evaluator/pubmed_e1_articles.parquet')", out_dir
))
expect_equal(sort(e1_pm$pmid), c("111111", "333333"))
expect_false("222222" %in% e1_pm$pmid)

hist_pm <- DBI::dbGetQuery(reader, sprintf(
  "SELECT * FROM read_parquet('%s/evaluator/pubmed_article_events_history.parquet') WHERE pmid = 222222 ORDER BY source_ordinal",
  out_dir
))
expect_equal(nrow(hist_pm), 2L)
expect_equal(hist_pm$is_deleted, c(FALSE, TRUE))

# 4. ClinVar E0 -> E1 disease transitions preserve all four states + retained source keys
tr <- DBI::dbGetQuery(reader, sprintf(
  "SELECT * FROM read_parquet('%s/evaluator/clinvar_disease_transitions.parquet')", out_dir
))
expect_equal(tr$transition_status, c("changed", "withdrawn", "inserted", "unchanged"))
expect_equal(tr$old_rcv_accessions[1], "RCV1001")
expect_equal(tr$new_scv_accessions[1], "SCV1001")
expect_true(tr$classification_changed[1])

# 5. REF/ALT placements and raw submissions remain separately queryable in engine E0
placements <- DBI::dbGetQuery(reader, sprintf(
  "SELECT * FROM read_parquet('%s/engine/e0/clinvar_placements.parquet')", out_dir
))
raw_scv <- DBI::dbGetQuery(reader, sprintf(
  "SELECT * FROM read_parquet('%s/engine/e0/clinvar_raw_submissions.parquet')", out_dir
))
expect_equal(nrow(placements), 3L)
expect_equal(nrow(raw_scv), 3L)

DBI::dbDisconnect(reader, shutdown = TRUE)
DBI::dbDisconnect(con, shutdown = TRUE)
unlink(out_dir, recursive = TRUE)
