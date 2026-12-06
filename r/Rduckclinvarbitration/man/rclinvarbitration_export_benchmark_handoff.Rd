\name{rclinvarbitration_export_benchmark_handoff}
\alias{rclinvarbitration_export_benchmark_handoff}
\title{Export a receipt-bound ClinVar/PubMed temporal benchmark handoff}
\usage{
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
}
\arguments{
\item{con}{A DuckDB DBI connection initialized with \code{\link{rclinvarbitration_init}}.}

\item{out_dir}{Output directory to create or populate.}

\item{e0_clinvar_release_id}{Imported ClinVar release ID for epoch E0 (engine cutoff).}

\item{e1_clinvar_release_id}{Imported ClinVar release ID for epoch E1 (evaluation outcome).}

\item{e0_pubmed_source_id}{Imported PubMed source ID for epoch E0 (engine cutoff).}

\item{e1_pubmed_source_id}{Imported PubMed source ID for epoch E1 (evaluation outcome).}

\item{profile_id}{Configured ClinVarbitration policy profile, default \code{"default"}.}

\item{rights_notice}{Rights and redistribution metadata recorded in the manifest.}
}
\value{
Invisibly returns a list with \code{out_dir}, \code{receipt_path}, \code{manifest_path}, and the \code{manifest} data frame.
}
\description{
Writes a self-contained Parquet and receipt handoff directory for two declared temporal epochs (\code{e0} engine cutoff and \code{e1} evaluator outcome). The \code{engine/e0/} subtree contains only pre-cutoff ClinVar and PubMed relations so post-cutoff rows are structurally unavailable to downstream engines. The \code{evaluator/} subtree retains E0->E1 ClinVar disease transitions with source keys and the immutable PubMed event history (including deleted articles) for evaluator-only historical checks.
}
