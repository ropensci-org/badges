# List approved stats submissions whose badge lacks the stats grade,
# i.e. issues labelled "stats" + "6/approved" but no "6/approved-<grade>-vX.Y".

issues <- gh::gh(
  "/repos/ropensci/software-review/issues",
  labels = "stats,6/approved", # both labels required
  state = "all",
  .limit = Inf
)

has_grade <- vapply(issues, function(i) {
  labels <- vapply(i$labels, `[[`, character(1), "name")
  any(grepl("^6/approved-(bronze|silver|gold)-v", labels))
}, logical(1))

missing <- issues[!has_grade]
for (i in missing) cat(i$html_url, i$title, "\n")
