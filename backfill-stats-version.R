# One-off: copy the stats standards version from each approved stats issue's
# grade label ("6/approved-<grade>-vX.Y") into its opening comment, as
#   Standards version: <!--statsversion-->X.Y<!--end-statsversion-->
# inserted right after the "Badge grade:" line.
#
# Dry run by default (prints what it would do). To edit the issues:
#   Rscript backfill-stats-version.R --apply

apply <- "--apply" %in% commandArgs(trailingOnly = TRUE)
repo <- "ropensci/software-review"

issues <- gh::gh(
  paste0("/repos/", repo, "/issues"),
  labels = "stats,6/approved",
  state = "all",
  .limit = Inf
)

for (i in issues) {
  url <- i$html_url
  body <- i$body
  labels <- vapply(i$labels, `[[`, character(1), "name")
  label <- grep("^6/approved-(bronze|silver|gold)-v[0-9]+\\.[0-9]+$", labels, value = TRUE)

  if (grepl("<!--statsversion-->", body, fixed = TRUE)) {
    cat("SKIP (already has statsversion)", url, "\n")
    next
  }
  if (length(label) != 1L) {
    cat("PROBLEM (no single grade label)", url, "\n")
    next
  }
  label_grade <- sub("^6/approved-([a-z]+)-v.*$", "\\1", label)
  version <- sub("^.*-v", "", label)

  body_grade <- regmatches(body, regexpr("<!--statsgrade-->[^<]*<!--end-statsgrade-->", body))
  body_grade <- tolower(trimws(gsub("<!--[^>]*-->", "", body_grade)))
  if (length(body_grade) == 0L) {
    cat("PROBLEM (no statsgrade in body)", url, "\n")
    next
  }
  if (body_grade != label_grade) {
    cat("PROBLEM (body grade", body_grade, "!= label grade", label_grade, ")", url, "\n")
    next
  }

  # Insert after the statsgrade line, keeping the body's line ending (\r\n or \n)
  new_body <- sub(
    "(<!--end-statsgrade-->[^\r\n]*)(\r?\n)",
    paste0("\\1\\2Standards version: <!--statsversion-->", version, "<!--end-statsversion-->\\2"),
    body
  )
  if (identical(new_body, body)) {
    cat("PROBLEM (could not insert line)", url, "\n")
    next
  }

  cat(if (apply) "EDIT" else "WOULD EDIT", url, "->", version, "\n")
  if (apply) {
    gh::gh(
      paste0("PATCH /repos/", repo, "/issues/", i$number),
      body = new_body
    )
  }
}
