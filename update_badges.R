#!/usr/bin/env Rscript

# clean out pkgsvgs dir
flist <- list.files ("pkgsvgs", full.names = TRUE, pattern = "\\.svg$")
if (length (flist) > 0L) {
    chk <- file.remove (flist)
}

library (jsonlite)
library (gh)

get_issues_qry <- function (org = "ropensci",
                            repo = "software-review",
                            end_cursor = NULL) {

    after_txt <- ""
    if (!is.null (end_cursor)) {
        after_txt <- paste0 (", after:\"", end_cursor, "\"")
    }

    q <- paste0 ("{
        repository(owner:\"", org, "\", name:\"", repo, "\") {
                   issues (first: 100", after_txt, ") {
                       pageInfo {
                           hasNextPage
                           endCursor
                       }
                       edges {
                           node {
                               ... on Issue {
                                   number
                                   author {
                                       login
                                   }
                                   state
                                   title
                                   labels (first: 100) {
                                       edges {
                                           node {
                                               name,
                                           }
                                       }
                                   }
                                   body
                                   url
                               }
                           }
                       }
                   }
                }
        }")

    return (q)
}

has_next_page <- TRUE
end_cursor <- NULL

number <- author <- state <- titles <- body <- NULL
labels <- event_labels <- event_dates <- event_actors <- comments <- list ()

while (has_next_page) {

    q <- get_issues_qry (
        org = "ropensci",
        repo = "software-review",
        end_cursor = end_cursor
    )
    dat <- gh::gh_gql (query = q)

    has_next_page <- dat$data$repository$issues$pageInfo$hasNextPage
    end_cursor <- dat$data$repository$issues$pageInfo$endCursor

    edges <- dat$data$repository$issues$edges

    number <- c (
        number,
        vapply (edges, function (i) i$node$number, integer (1L))
    )
    author <- c (
        author,
        vapply (edges, function (i) {
            aut <- i$node$author$login
            ifelse (is.null (aut), NA_character_, aut)
        }, character (1L))
    )
    state <- c (
        state,
        vapply (edges, function (i) i$node$state, character (1L))
    )
    titles <- c (
        titles,
        vapply (edges, function (i) i$node$title, character (1L))
    )
    labels <- c (
        labels,
        lapply (edges, function (i) unname (unlist (i$node$labels$edges)))
    )
    body <- c (
        body,
        vapply (edges, function (i) i$node$body, character (1L))
    )
}

# Stats grade and standards version come from HTML variables in the opening
# comment of the issue, not from labels:
#   Badge grade: <!--statsgrade-->gold<!--end-statsgrade-->
#   Standards version: <!--statsversion-->0.2<!--end-statsversion-->
get_html_var <- function (body, var) {
    ptn <- paste0 ("<!--", var, "-->[^<]*<!--end-", var, "-->")
    x <- regmatches (body, regexpr (ptn, body))
    x <- tolower (trimws (gsub ("<!--[^>]*-->", "", x)))
    ifelse (length (x) == 0L || !nzchar (x), NA_character_, x)
}
stats_grade <- cbind (
    grade = vapply (body, get_html_var, character (1L), var = "statsgrade", USE.NAMES = FALSE),
    version = vapply (body, get_html_var, character (1L), var = "statsversion", USE.NAMES = FALSE)
)
# Only keep issues that have both values:
stats_grade [!stats::complete.cases (stats_grade), ] <- NA_character_


# Reduce issues down to only those with one of these labels:
sr_labels <- c (
    "1/editor-checks",
    "2/seeking-reviewer\\(s\\)",
    "3/reviewer\\(s\\)-assigned",
    "4/review\\(s\\)-in-awaiting-changes",
    "5/awaiting-reviewer\\(s\\)-response",
    "6/approved" # in various versions; see below
)
index <- vapply (labels, function (i) any (grepl (paste0 (sr_labels, collapse = "|"), i)), logical (1L))
all_numbers <- number # used to deploy "unknown" badges
number <- number [index]
author <- author [index]
state <- state [index]
titles <- titles [index]
labels <- labels [index]
body <- body [index]
stats_grade <- stats_grade [index, , drop = FALSE]

# Reduce labels to one of 'sr_labels':
labels <- lapply (labels, function (i) i [which (i %in% gsub ("\\\\", "", sr_labels))])
# And then to the highest-valued one:
labels <- vapply (labels, function (i) {
    n <- regmatches (i, gregexpr ("^[0-9]", i))
    i [[which.max (as.integer (unlist (n)))]]
}, character (1L))
# Stats badges only for approved packages; before approval, 'statsgrade' is
# only the grade the authors are aiming for:
stats_grade [!grepl ("^6", labels), ] <- NA_character_

# Authors can edit their own issue, so read the stats values from the body as
# of the latest edit by someone else (the bot or an editor):
get_body_last_edited_by_non_author <- function (number, author) {
    q <- paste0 ("{
        repository(owner:\"ropensci\", name:\"software-review\") {
            issue (number: ", number, ") {
                userContentEdits (first: 100) {
                    nodes {
                        editor {
                            login
                        }
                        diff
                    }
                }
            }
        }
    }")
    dat <- gh::gh_gql (query = q)
    edits <- dat$data$repository$issue$userContentEdits$nodes # newest first
    for (edit in edits) {
        editor <- edit$editor$login
        if (!is.null (editor) && !identical (editor, author) && !is.null (edit$diff)) {
            return (edit$diff) # full body after this edit
        }
    }
    return ("")
}
for (i in which (!is.na (stats_grade [, 1]))) {
    trusted_body <- get_body_last_edited_by_non_author (number [i], author [i])
    stats_grade [i, ] <- c (
        get_html_var (trusted_body, "statsgrade"),
        get_html_var (trusted_body, "statsversion")
    )
}
stats_grade [!stats::complete.cases (stats_grade), ] <- NA_character_

# SET statistical software review colors and versions
## svg_map gets created below from these
## doing it this way assumes you always have all versions for each color
colors <- c ("gold", "silver", "bronze")
versions <- c ("0.1", "0.2", "0.3", "0.4", "0.5", "0.6", "0.7", "0.8", "0.9")

svg_names <- list.files ("./svgs", full.names = TRUE, pattern = "\\.svg$")
svg_name_map <- apply (stats_grade, 1, function (i) {
    out <- grep (paste0 (i, collapse = "-v"), svg_names)
    ifelse (length (out) == 0L, NA_integer_, out)
})
svg_name_map <- svg_names [svg_name_map] # That fills stats badges
# Then fill standard non-stats "peer-reviewed" badges:
index <- which (grepl ("^6", labels) & is.na (svg_name_map))
svg_name_map [index] <- grep ("peer\\-reviewed", svg_names, value = TRUE)
# Then "pending" for stages 3-5 inclusive:
index <- which (grepl ("^(3|4|5)", labels) & is.na (svg_name_map))
svg_name_map [index] <- grep ("pending", svg_names, value = TRUE)
# And finally, "unknown" for any others:
svg_name_map [which (is.na (svg_name_map))] <- grep ("unknown", svg_names, value = TRUE)

svg_copy <- data.frame (
    svg_from = svg_name_map,
    svg_to = file.path ("pkgsvgs", paste0 (number, "_status.svg"))
)

chk <- apply (svg_copy, 1, function (i) file.copy (i [1], i [2], overwrite = TRUE))

# copy CNAME file to gh-pages
file.copy ("CNAME", 'pkgsvgs/', overwrite = TRUE)

# ---------------------------------------
# Then create onboarded.json:
status <- gsub ("^.*svgs\\/|\\.svg$", "", svg_copy$svg_from)
json_input <- data.frame (
    number = number,
    author = author,
    status = gsub ("^peer\\-", "", status), # 'peer-reviewed' -> 'reviewed'
    stats_grade = stats_grade [, 1],
    stats_version = stats_grade [, 2]
)
json_input$status [which (!is.na (json_input$stats_grade))] <- "reviewed"

# Then get additional info from issue bodies:
pkg_data <- lapply (body, function (i) {
    issue_body <- strsplit (i, "\\n") [[1]]

    regex_ptns <- rbind (
        c ("^Package\\:", "^Package:(\\s?)|\\r$|https\\:\\/\\/github\\.com\\/.*\\/.*"),
        c ("^[Vv]ersion\\:", "^[Vv]ersion\\:(\\s)|\\r|")
    )
    regex_data <- apply (regex_ptns, 1, function (j) {
        dat <- grep (j [1], issue_body, value = TRUE) [1]
        if (!is.null (dat)) {
            dat <- gsub (j [2], "", dat)
        }
        return (dat)
    })

    c (
        pkg = regex_data [1],
        version = regex_data [2]
    )
})
pkg_data <- do.call (rbind, pkg_data)

json_data <- data.frame (
    pkgname = pkg_data [, 1],
    submitted = json_input$author,
    iss_no = json_input$number,
    status = json_input$status,
    version = pkg_data [, 2],
    stats_version = json_input$stats_version
)
# Put most recent at top of file:
json_data <- json_data [order (json_data$iss_no, decreasing = TRUE), ]

# ------------ START: ERROR message for any issues with no package name
na_index <- which (is.na (json_data$pkgname))
if (length (na_index) > 0L) {
    cli::cli_alert_info ("Issuing GH notification on issues with no package name.")
    jd_no_pkg <- json_data [na_index, ]
    hrefs <- paste0 (
        " - [ ] https://github.com/ropensci/software-review/issues/",
        jd_no_pkg$iss_no
    )
    iss_msg <- paste0 (
        "The following software review issue",
        ifelse (length (jd_no_pkg) > 1, "s", ""),
        " has no package name. This should appear as 'Package:' from the ",
        "package DESCRIPTION file in the initial comment.\\n"
    )
    iss_end_comment <- paste0 (
        "\nTo fix, update the initial comment to include 'Package:' and ",
        "the actual package name."
    )
    iss_msg <-
        paste0 (c (iss_msg, hrefs, iss_end_comment), collapse = "\n")

    cmd <- paste (
        "gh issue comment 24 ",
        "--repo ropensci-org/badges",
        paste0 ("--body '", iss_msg, "'")
    )
    system (cmd)

    json_data <- json_data [-na_index, ]
}
# ------------ END: ERROR message for any issues with no package name

jdir <- file.path ("pkgsvgs", "json")
if (!dir.exists (jdir)) {
    dir.create (jdir)
}
write_json (json_data, file.path (jdir, "onboarded.json"), pretty = TRUE, na = "null")
