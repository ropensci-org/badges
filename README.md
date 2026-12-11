# Badges for software peer-review

This repository builds the status badges of packages submitted to [rOpenSci's
software peer review](https://github.com/ropensci/software-review/issues), and
serves them from [badges.ropensci.org](https://badges.ropensci.org).

Each badge is identified by the issue number of the submission in
`ropensci/software-review`. For example, [{epubr}](https://github.com/ropensci/epubr)
was reviewed in [issue 222](https://github.com/ropensci/software-review/issues/222),
so its badge is at `https://badges.ropensci.org/222_status.svg`:

![](https://badges.ropensci.org/222_status.svg)

The package reviewed in issue XYZ can then show its badge by linking to
`https://badges.ropensci.org/XYZ_status.svg`.

## How it works

The [`update-badges` workflow](.github/workflows/badges.yml) runs every 6 hours,
on every push to `main`, and on demand. It:

1. runs [`update_badges.R`](update_badges.R), which reads the labels of all
   issues in `ropensci/software-review` and copies the right badge from the
   [`svgs`](svgs) directory to `pkgsvgs/<issue-number>_status.svg`:
   - a statistical software badge for issues labelled `6/approved` whose
     opening comment has both `<!--statsgrade-->` and `<!--statsversion-->`
     values (see [below](#statistical-software-badges));
   - `peer-reviewed` for other issues labelled `6/approved`;
   - `pending` for issues at stages 3 to 5;
   - `unknown` for anything else.

   It also writes `pkgsvgs/json/onboarded.json`, a list of packages with their
   review status, read from the issue labels and from the `Package:` and
   `Version:` fields of each opening comment. Issues without a `Package:` field
   are reported in [issue 24](https://github.com/ropensci-org/badges/issues/24);
2. runs [`check-registry.R`](check-registry.R), which checks the package names
   in `onboarded.json` against the [rOpenSci
   r-universe](https://ropensci.r-universe.dev);
3. deploys the `pkgsvgs` directory to the `gh-pages` branch, which serves
   badges.ropensci.org.

Failures are reported in [issue 18](https://github.com/ropensci-org/badges/issues/18).

## Source badges

The source SVG files for all badges are in the [`svgs`](svgs) directory. Edit
them in a code (text) editor, not in an image editor. New badges are generally
created by copying an existing one and editing it.

### Statistical software badges

Badges for statistical software packages show the version of the [*Statistical
Software Standards*](https://stats-devguide.ropensci.org/standards.html) the
package was submitted under, coloured according to [the grade of standards
compliance](https://stats-devguide.ropensci.org/pkgdev.html#pkgdev-badges):
bronze, silver, or gold. They look like this:

![](https://raw.githubusercontent.com/ropensci-org/badges/main/svgs/gold-v0.2.svg)

Each new version of the standards needs three new badges in `svgs`, one per
grade, named `<grade>-v<version>.svg` (for example `gold-v0.3.svg`). Copy the
previous version's files and replace the version number near the end of each
file.

Grade and version are read from the opening comment of the review issue, not
from labels:

```
Badge grade: <!--statsgrade-->gold<!--end-statsgrade-->
Standards version: <!--statsversion-->0.2<!--end-statsversion-->
```

Authors can edit their own issue, so `update_badges.R` reads both values from
the body as of the latest edit by anyone other than the issue author (the bot
or an editor), using the issue's GraphQL `userContentEdits`. Later edits by
the author are ignored.

`update_badges.R` joins them into a file name (here `gold-v0.2.svg`). An
approved issue missing either value, or with no matching file, gets the plain
`peer-reviewed` badge. To find these, run
[`check-stats-badges.R`](check-stats-badges.R).

`statsversion` was added to existing issues in December 2026 by two one-off
scripts:

- [`backfill-stats-version.R`](backfill-stats-version.R), for approved issues:
  the version was copied from their `6/approved-<grade>-v<version>` labels;
- [`backfill-open-stats-version.R`](backfill-open-stats-version.R), for open
  submissions not yet approved: the version is the one that applied when the
  issue was opened (0.2 from 2022-11-25, 0.3 from 2026-10-20).

## Adding a new kind of badge

1. Design the new badge and save it in [`svgs`](svgs).
2. Create the matching "approved" label in [the software-review
   repository](https://github.com/ropensci/software-review/labels). It must
   begin with `6/approved-`, followed by the new text (note the forward slash
   after "6").
3. Change the bot so that the `approve` command adds the new label to the
   issue. The [approve
   responder](https://github.com/ropensci-org/buffy/blob/ropensci/app/responders/ropensci/approve_responder.rb)
   of [rOpenSci's buffy](https://github.com/ropensci-org/buffy) shows how this
   is done for statistical software badges.
4. Change [`update_badges.R`](update_badges.R) so that it maps the new label to
   the new badge. Labels are currently mapped to badges in the section that
   builds `svg_name_map`.

After the script is updated, the workflow deploys the new badges and assigns
them to the matching review issues.
