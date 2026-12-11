# List approved stats submissions whose badge will lack the stats grade:
# issues labelled "stats" + "6/approved" whose opening comment is missing
# <!--statsgrade--> or <!--statsversion-->, or whose grade + version has no
# matching badge in svgs/.

issues <- gh::gh(
  "/repos/ropensci/software-review/issues",
  labels = "stats,6/approved", # both labels required
  state = "all",
  .limit = Inf
)

get_html_var <- function(body, var) {
  x <- regmatches(body, regexpr(paste0("<!--", var, "-->[^<]*<!--end-", var, "-->"), body))
  x <- tolower(trimws(gsub("<!--[^>]*-->", "", x)))
  if (length(x) == 0L || !nzchar(x)) NA_character_ else x
}

svgs <- list.files("svgs", pattern = "\\.svg$")

for (i in issues) {
  grade <- get_html_var(i$body, "statsgrade")
  version <- get_html_var(i$body, "statsversion")
  problem <- if (is.na(grade)) {
    "no statsgrade"
  } else if (is.na(version)) {
    "no statsversion"
  } else if (!paste0(grade, "-v", version, ".svg") %in% svgs) {
    paste0("no badge svgs/", grade, "-v", version, ".svg")
  }
  if (!is.null(problem)) cat(i$html_url, "-", problem, "\n")
}
