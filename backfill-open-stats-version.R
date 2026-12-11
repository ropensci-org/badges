# One-off: add the stats standards version to open stats submissions that are
# not yet approved, as
#   Standards version: <!--statsversion-->X.Y<!--end-statsversion-->
# inserted right after the "Badge grade:" line. The version is the one that
# applied when the issue was opened (see `stats_versions` below).
#
# Dry run by default (prints what it would do). To edit the issues:
#   Rscript backfill-open-stats-version.R --apply

apply <- "--apply" %in% commandArgs(trailingOnly = TRUE)
repo <- "ropensci/software-review"

# Date from which each version of the standards applied
# (from the DESCRIPTION history of ropensci/statistical-software-review-book)
stats_versions <- data.frame(
  version = c("0.1", "0.2", "0.3"),
  from = as.Date(c("2021-10-08", "2022-11-25", "2026-10-20"))
)

get_html_var <- function(body, var) {
  x <- regmatches(body, regexpr(paste0("<!--", var, "-->[^<]*<!--end-", var, "-->"), body))
  x <- trimws(gsub("<!--[^>]*-->", "", x))
  if (length(x) == 0L || !nzchar(x)) NA_character_ else x
}

issues <- gh::gh(
  paste0("/repos/", repo, "/issues"),
  labels = "stats",
  state = "open",
  .limit = Inf
)

for (i in issues) {
  url <- i$html_url
  body <- i$body
  labels <- vapply(i$labels, `[[`, character(1), "name")

  if (!identical(get_html_var(body, "submission-type"), "Stats")) next # e.g. pre-submissions
  if ("6/approved" %in% labels) next # handled by backfill-stats-version.R
  if (grepl("<!--statsversion-->", body, fixed = TRUE)) {
    cat("SKIP (already has statsversion)", url, "\n")
    next
  }

  grade <- get_html_var(body, "statsgrade")
  if (is.na(grade)) {
    cat("PROBLEM (no statsgrade in body)", url, "\n")
    next
  }
  if (!tolower(grade) %in% c("bronze", "silver", "gold")) {
    cat("WARNING (invalid statsgrade '", grade, "', fix by hand) ", url, "\n", sep = "")
  }

  version <- stats_versions$version[findInterval(as.Date(substr(i$created_at, 1, 10)), stats_versions$from)]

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

  cat(if (apply) "EDIT" else "WOULD EDIT", url, "opened", substr(i$created_at, 1, 10), "->", version, "\n")
  if (apply) {
    gh::gh(
      paste0("PATCH /repos/", repo, "/issues/", i$number),
      body = new_body
    )
  }
}
