# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A personal Quarto website (publications, presentations, CV; the blog is currently hidden) for Michael Luu at michaelluu.info (custom domain in `CNAME`, which Quarto copies into the output). It is published to GitHub Pages from the `gh-pages` branch by GitHub Actions, following Quarto's guide (https://quarto.org/docs/publishing/github-pages.html). Rendered output (`_site/`) is not committed.

## Commands

```sh
quarto preview                          # live-reload local preview
quarto render                           # render the whole site into _site/ (not committed)
quarto render posts/<slug>/index.qmd    # render (and re-execute) a single post
Rscript _publications/fetch.R           # refresh publication data from PubMed/iCite/OpenAlex
```

R dependencies are managed with `renv` (`.Rprofile` sources `renv/activate.R` automatically). Use `renv::restore()` to install from `renv.lock` and `renv::snapshot()` after adding packages. CI installs from `renv.lock`, so any package a non-frozen page or `fetch.R` uses must be in the lockfile. Python posts (`pandas-data-manipulation`, `scikit-learn-practice`) run Python through R's `reticulate` rather than a separate Python env. To run locally with the system R library instead of renv, set `RENV_ACTIVATE_PROJECT=false` (and `QUARTO_R` if `Rscript` isn't on PATH).

## Deployment (`.github/workflows/publish.yml`)

- **Push to `master`:** restore `renv.lock`, `quarto render`, publish `_site/` to `gh-pages` (`quarto-dev/quarto-actions/publish`, `target: gh-pages`).
- **Weekly schedule / manual run:** first run `_publications/fetch.R` and commit any changed `publications.csv`/`publications.bib` to `master`, then render and publish. Because the bot commits to `master`, pull before working locally.
- The `gh-pages` branch holds only rendered output; never edit it by hand. GitHub Pages serves it (Settings → Pages → Deploy from branch `gh-pages`, `/ (root)`), and the workflow needs "Read and write" workflow permissions to push to it. There is no `_publish.yml`; the workflow names the `gh-pages` target directly.

## Architecture

- `_quarto.yml` — site config: navbar, `litera` theme, and site-wide `webr` + `shinylive` filters (extensions vendored in `_extensions/`).
- The blog is hidden for now: `_quarto.yml` leaves `blog.qmd` out of the navbar and its `project.render` list excludes `blog.qmd` and `posts/`, so neither is rendered or published. To restore it, remove those two `!` entries and add `blog.qmd` back to the navbar (and, optionally, the blog link on `index.qmd`).
- `blog.qmd` / `presentations.qmd` — listing pages that auto-index every `posts/*/index.qmd` and `presentations/*/index.qmd`. Adding a new folder with an `index.qmd` (front matter: `title`, `date`, `categories`, optionally `image`) is all that's needed to publish a new entry.
- `posts/_metadata.yml` — defaults for all posts: `freeze: true`, author, CC BY license, citation, banner title blocks.
- `presentations/*` — one plain-Markdown page per talk (no R code) that embeds an externally hosted slide deck in a 16:9 `.pres-embed` iframe with an "Open slides" button. Front matter: `title`, `subtitle` (event and co-presenters), `date` (day presented), `description` (what it covers), `categories`, `image: thumbnail.jpg`. The thumbnail is a 1280×720 screenshot of the deck's title slide. `presentations/_metadata.yml` relabels the title-block date "Presented". `presentations.qmd` lists them as a two-column grid of cards.
- `index.qmd` — about page (trestles template) whose stat boxes read `_publications/publications.csv`; not frozen.
- `cv/index.qmd` — CV page, rendered to HTML (the site page) and Typst (`cv/michael-luu-cv.pdf`, linked by its "Download PDF" button; Quarto's bundled Typst builds it, so CI needs nothing extra). Jobs, degrees and other dated items are `::: {.entry title="…" org="…" when="…"}` divs (`.row` for one-line items like conferences); the `cv/entry.lua` filter turns them into right-aligned-date rows: raw HTML styled by the `cv-entry*` classes in `styles.css`, or calls to `cv-entry()` in `cv/typst-template.typ`. The selected and full publication lists, and the citation count and h-index, are generated from `_publications/publications.csv`, so the weekly refresh updates the CV too; "Selected Publications" uses `featured_pmids` from `_publications/config.yml`, or the five most cited papers when that is empty. The first Research Biostatistician III bullet computes its publication and journal counts. "Conference Abstracts" is built from `_publications/abstracts.csv` (meeting abstracts published in journal supplements, such as AUA abstracts in Journal of Urology, collected from Crossref and OpenAlex; maintained by hand, not by `fetch.R`). "Lectures & Presentations" is built from the front matter (`title`, `subtitle`, `date`) of `presentations/*/index.qmd`, so adding a talk page adds it to the CV. Contact details (`name`, `position`, `affiliation`, `email`, `homepage`, `github`, `linkedin`, optional `orcid`/`scholar`, `date`) live in the front matter and feed both the HTML header (built in an R chunk) and the PDF title block (via `cv/typst-show.typ` → `cv()` in `cv/typst-template.typ`). Keep the employer and dates consistent with the Experience section of `index.qmd`. Use `homepage`, not `website` (Quarto's site config key). The Typst format sets `shift-heading-level-by: 0` so `##` sections keep the template's level-2 section style.
- `_publications-printable.qmd` — underscore-prefixed so it's excluded from the site; rendered manually to produce a standalone HTML/DOCX publication list grouped by year from `publications.bib`.
- `styles.css` — site CSS; the `pub-*` classes style the publications and home pages, and the presentations section styles the talk cards and slide embeds.

## Publications pipeline

1. `_publications/fetch.R` queries PubMed E-utilities (search settings, include/exclude PMIDs, featured PMIDs, research-area and method regexes all live in `_publications/config.yml`), NIH iCite for citation counts, and OpenAlex for journal impact (2-year mean citedness, an open analogue of the JIF; `high_impact_threshold` in the config). It writes `_publications/publications.csv` and `publications.bib` only if their content changed.
2. `publications.qmd` reads only the CSV (no network). It builds the stat tiles, HTML bar charts, "Most cited"/"Selected" cards, a high-impact journals list, and a `reactable` table with custom select filters (element id `pubs`). Research areas and methods are computed at render time from `config.yml`, so editing them needs only a re-render, not a re-fetch. On narrow screens `styles.css` hides table columns by position (`#pubs .rt-tr > :nth-child(n)`), so reordering columns means updating those rules.

## Freeze

Posts use `freeze: true`: their computed results are cached in `_freeze/` (committed), and a project render (locally or in CI) never re-executes them, even if the source changed. To update a post's output, render that post explicitly (`quarto render posts/<slug>/index.qmd`) and commit the updated `_freeze/posts/<slug>`. A new post with code must be rendered locally once and its `_freeze/` committed, or CI will try to execute it.

Advent of Code posts (`posts/aoc-*`) read their puzzle input from a text file in the same post folder (`puzzle-input.txt` or `input.txt`).
