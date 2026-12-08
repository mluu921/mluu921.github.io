# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A personal Quarto website (blog, publications, presentations) for Michael Luu, deployed via GitHub Pages from the `docs/` folder on `master` (custom domain set in `CNAME`). There is no CI: the site is rendered locally and the rendered output in `docs/` is committed.

## Commands

```sh
quarto preview                          # live-reload local preview
quarto render                           # render the whole site into docs/
quarto render posts/<slug>/index.qmd    # render a single post
```

R dependencies are managed with `renv` (`.Rprofile` sources `renv/activate.R` automatically). Use `renv::restore()` to install from `renv.lock` and `renv::snapshot()` after adding packages a post needs. Python posts (`pandas-data-manipulation`, `scikit-learn-practice`) run Python through R's `reticulate` rather than a separate Python env.

## Architecture

- `_quarto.yml` — site config: `output-dir: docs`, navbar, `litera` theme, and site-wide `webr` + `shinylive` filters (extensions vendored in `_extensions/`).
- `blog.qmd` / `presentations.qmd` — listing pages that auto-index every `posts/*/index.qmd` and `presentations/*/index.qmd`. Adding a new folder with an `index.qmd` (front matter: `title`, `date`, `categories`, optionally `image`) is all that's needed to publish a new entry.
- `posts/_metadata.yml` — defaults for all posts: `freeze: true`, author, CC BY license, citation, banner title blocks.
- `presentations/*` — thin wrappers that embed externally hosted slide decks via `knitr::include_url()`.
- `_publications-printable.qmd` — underscore-prefixed so it's excluded from the site; rendered manually to produce a standalone HTML/DOCX publication list grouped by year from `publications.bib`.

## Publications pipeline

Fetching and rendering are separate steps:

1. `Rscript _publications/fetch.R` queries PubMed E-utilities (search settings, include/exclude PMIDs, featured PMIDs and research-area and method regexes all live in `_publications/config.yml`) plus NIH iCite for citation counts and OpenAlex for journal impact (2-year mean citedness, an open analogue of the JIF; `high_impact_threshold` in the config), then writes `_publications/publications.csv` and `publications.bib`, only if their content changed.
2. `publications.qmd` reads only the CSV (no network). It builds the stat tiles, the HTML bar charts, the "Most cited"/"Selected" cards and a `reactable` table with custom select filters (element id `pubs`). Research areas are computed at render time from `config.yml`, so editing areas needs only a re-render, not a re-fetch.

`.github/workflows/update-publications.yml` runs step 1 weekly (and on manual dispatch). When the data changed, it renders `publications.qmd` and `index.qmd` (the home page shows publication counts from the same CSV) and pushes the CSV, bib and `docs/` to `master`. It installs an explicit package list with `RENV_ACTIVATE_PROJECT=false` instead of restoring `renv.lock`, so a new package used by `fetch.R` or `publications.qmd` must also be added to that workflow's list. Because the bot commits to `master`, pull before rendering locally.

To run these locally with the system R library instead of renv, set `RENV_ACTIVATE_PROJECT=false` (and `QUARTO_R` if `Rscript` isn't on PATH).

## Freeze / build output

Because posts use `freeze: true`, their computed results are cached in `_freeze/` (committed). A full `quarto render` will **not** re-execute post code unless the post's source changed; to force re-execution, render that post explicitly or delete its `_freeze/posts/<slug>` directory. Commit `_freeze/` and `docs/` changes alongside source changes so the deployed site matches.

Advent of Code posts (`posts/aoc-*`) read their puzzle input from a text file in the same post folder (`puzzle-input.txt` or `input.txt`).
