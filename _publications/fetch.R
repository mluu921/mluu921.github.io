#!/usr/bin/env Rscript
# Pull my publications from PubMed and citation counts from NIH iCite.
#
# Writes (only when the content actually changed):
#   _publications/publications.csv  one row per paper; read by publications.qmd
#   publications.bib                BibTeX export; linked from the page and used by
#                                   _publications-printable.qmd
#
# Run from the project root:  Rscript _publications/fetch.R
# Search settings live in _publications/config.yml.
# Set NCBI_API_KEY to raise PubMed's rate limit (optional).

suppressPackageStartupMessages({
  library(httr2)
  library(xml2)
  library(dplyr)
  library(purrr)
  library(stringr)
  library(readr)
})

config <- yaml::read_yaml("_publications/config.yml")
csv_path <- "_publications/publications.csv"
bib_path <- "publications.bib"

as_pmids <- function(x) as.character(unlist(x))

# PubMed ----------------------------------------------------------------------

eutils <- function(endpoint) {
  key <- Sys.getenv("NCBI_API_KEY")
  request("https://eutils.ncbi.nlm.nih.gov/entrez/eutils") |>
    req_url_path_append(endpoint) |>
    req_url_query(tool = "quarto-portfolio-site", api_key = if (nzchar(key)) key) |>
    req_throttle(rate = 2) |>
    req_retry(max_tries = 5)
}

search <- eutils("esearch.fcgi") |>
  req_url_query(db = "pubmed", term = config$query, retmax = 9999, retmode = "json") |>
  req_perform() |>
  resp_body_json()

pmids <- as_pmids(search$esearchresult$idlist) |>
  union(as_pmids(config$include_pmids)) |>
  setdiff(as_pmids(config$exclude_pmids))

if (length(pmids) == 0) stop("PubMed search returned no publications; refusing to overwrite data.")

articles <- eutils("efetch.fcgi") |>
  req_body_form(db = "pubmed", id = paste(pmids, collapse = ","), retmode = "xml") |>
  req_perform() |>
  resp_body_xml() |>
  xml_find_all("//PubmedArticle")

# Parsing helpers -------------------------------------------------------------

txt <- function(node, xpath) str_squish(xml_text(xml_find_first(node, xpath)))
txt_all <- function(node, xpath) str_squish(xml_text(xml_find_all(node, xpath)))

parse_month <- function(m) {
  if (is.na(m)) return(NA_integer_)
  if (str_detect(m, "^\\d+$")) return(as.integer(m))
  match(str_sub(str_to_title(m), 1, 3), month.abb)
}

make_date <- function(y, m = NA, d = NA) {
  y <- suppressWarnings(as.integer(y))
  if (is.na(y)) return(as.Date(NA))
  m <- coalesce(parse_month(m), 1L)
  d <- coalesce(suppressWarnings(as.integer(d)), 1L)
  as.Date(sprintf("%04d-%02d-%02d", y, m, d), optional = TRUE)
}

# PubMed journal titles carry subtitles and locations, e.g. "Clinical Cancer Research :
# An Official Journal of the AACR", "Hepatology (Baltimore, Md.)", "The Lancet. Oncology"
clean_journal <- function(x) {
  x |>
    str_remove("\\s*:.*$") |>
    str_remove("\\s*\\([^)]*\\)$") |>
    str_replace(regex("^(the lancet|mmwr)\\. ", ignore_case = TRUE), "\\1 ") |>
    tools::toTitleCase()
}

classify <- function(types) {
  case_when(
    "Published Erratum" %in% types ~ "Erratum",
    "Preprint" %in% types ~ "Preprint",
    any(types %in% c("Meta-Analysis", "Systematic Review")) ~ "Systematic review / meta-analysis",
    "Review" %in% types ~ "Review",
    any(str_detect(types, "Clinical Trial|Randomized Controlled Trial")) ~ "Clinical trial",
    any(types %in% c("Letter", "Comment", "Editorial")) ~ "Commentary / letter",
    .default = "Original research"
  )
}

parse_article <- function(a) {
  cit <- xml_find_first(a, "./MedlineCitation")
  art <- xml_find_first(cit, "./Article")

  # Citation year from the journal issue; sort date from the e-pub date when there is one
  pub <- xml_find_first(art, "./Journal/JournalIssue/PubDate")
  medline_date <- txt(pub, "./MedlineDate")
  year <- coalesce(txt(pub, "./Year"), str_extract(medline_date, "\\d{4}"))
  month <- coalesce(txt(pub, "./Month"), str_extract(medline_date, "(?<=\\d{4} )[A-Za-z]{3}"))
  epub <- xml_find_first(art, "./ArticleDate")
  date <- if (inherits(epub, "xml_missing")) {
    make_date(year, month, txt(pub, "./Day"))
  } else {
    make_date(txt(epub, "./Year"), txt(epub, "./Month"), txt(epub, "./Day"))
  }

  authors <- xml_find_all(art, "./AuthorList/Author[not(@ValidYN='N')]")
  last <- map_chr(authors, \(n) txt(n, "./LastName"))
  fore <- map_chr(authors, \(n) coalesce(txt(n, "./ForeName"), txt(n, "./Initials"), ""))
  group <- map_chr(authors, \(n) txt(n, "./CollectiveName"))
  names <- if_else(is.na(last), group, str_squish(paste(fore, last)))
  bib_names <- if_else(is.na(last), paste0("{", group, "}"), names)

  me <- which(last == config$author$last & str_starts(fore, config$author$first_initial))
  position <- if (length(me) > 0) me[[1]] else NA_integer_
  n_authors <- length(authors)

  abstract <- map_chr(xml_find_all(art, "./Abstract/AbstractText"), \(n) {
    label <- xml_attr(n, "Label")
    body <- str_squish(xml_text(n))
    if (is.na(label)) body else paste0(label, ": ", body)
  }) |>
    paste(collapse = "\n")

  pub_types <- txt_all(art, "./PublicationTypeList/PublicationType")
  topics <- c(
    txt_all(cit, "./MeshHeadingList/MeshHeading[DescriptorName/@MajorTopicYN='Y' or QualifierName/@MajorTopicYN='Y']/DescriptorName"),
    txt_all(cit, "./KeywordList/Keyword")
  )

  tibble(
    pmid = txt(cit, "./PMID"),
    year = as.integer(year),
    month = month.abb[parse_month(month)],
    date = date,
    title = str_remove(txt(art, "./ArticleTitle"), "\\.$"),
    authors = paste(names, collapse = "; "),
    bib_authors = paste(bib_names, collapse = " and "),
    n_authors = n_authors,
    author_position = position,
    role = case_when(
      is.na(position) ~ NA_character_,
      position == 1 ~ "First author",
      position == n_authors ~ "Senior author",
      .default = "Co-author"
    ),
    journal = clean_journal(txt(art, "./Journal/Title")),
    journal_abbr = txt(art, "./Journal/ISOAbbreviation"),
    issn = coalesce(txt(cit, "./MedlineJournalInfo/ISSNLinking"), txt(art, "./Journal/ISSN")),
    volume = txt(art, "./Journal/JournalIssue/Volume"),
    issue = txt(art, "./Journal/JournalIssue/Issue"),
    pages = txt(art, "./Pagination/MedlinePgn"),
    doi = coalesce(
      txt(a, "./PubmedData/ArticleIdList/ArticleId[@IdType='doi']"),
      txt(art, "./ELocationID[@EIdType='doi']")
    ),
    pmcid = txt(a, "./PubmedData/ArticleIdList/ArticleId[@IdType='pmc']"),
    type = classify(pub_types),
    topics = paste(unique(topics), collapse = "; "),
    abstract = na_if(abstract, "")
  )
}

pubs <- map(articles, parse_article) |>
  list_rbind() |>
  filter(type != "Erratum")

unmatched <- filter(pubs, is.na(role))
if (nrow(unmatched) > 0) {
  warning(
    "Couldn't find ", config$author$first_initial, ". ", config$author$last,
    " in the author list of PMID(s): ", paste(unmatched$pmid, collapse = ", "),
    ". Consider adding them to exclude_pmids.",
    call. = FALSE
  )
}

# Citation metrics (NIH iCite) ------------------------------------------------

previous <- if (file.exists(csv_path)) read_csv(csv_path, col_types = cols(.default = "c")) else NULL

icite <- tryCatch(
  request("https://icite.od.nih.gov/api/pubs") |>
    req_url_query(
      pmids = paste(pubs$pmid, collapse = ","),
      fl = "pmid,citation_count,relative_citation_ratio"
    ) |>
    req_retry(max_tries = 3) |>
    req_perform() |>
    resp_body_json(simplifyVector = TRUE) |>
    pluck("data") |>
    as_tibble() |>
    transmute(
      pmid = as.character(pmid),
      citations = as.integer(citation_count),
      rcr = round(as.numeric(relative_citation_ratio), 2)
    ),
  error = function(e) {
    message("iCite lookup failed (", conditionMessage(e), "); keeping previous citation counts.")
    if (is.null(previous)) return(NULL)
    transmute(previous, pmid, citations = as.integer(citations), rcr = as.numeric(rcr))
  }
)

if (is.null(icite)) icite <- tibble(pmid = character(), citations = integer(), rcr = numeric())

# Journal impact (OpenAlex) ---------------------------------------------------
# OpenAlex's "2-year mean citedness" is calculated like a Journal Impact Factor
# (citations this year to the journal's papers from the previous two years), but
# from OpenAlex's open citation data, so values run lower than Clarivate's JIF.

fetch_journal_impact <- function(issns) {
  # OpenAlex accepts up to 100 OR'd values per filter
  split(issns, ceiling(seq_along(issns) / 50)) |>
    map(\(chunk) {
      request("https://api.openalex.org/sources") |>
        req_url_query(
          filter = paste0("issn:", paste(chunk, collapse = "|")),
          select = "issn,summary_stats",
          `per-page` = 200
        ) |>
        req_retry(max_tries = 3) |>
        req_perform() |>
        resp_body_json() |>
        pluck("results") |>
        map(\(s) tibble(
          issn = unlist(s$issn),
          journal_impact = round(s$summary_stats$`2yr_mean_citedness` %||% NA_real_, 1)
        )) |>
        list_rbind()
    }) |>
    list_rbind() |>
    distinct(issn, .keep_all = TRUE)
}

journal_impact <- tryCatch(
  fetch_journal_impact(unique(na.omit(pubs$issn))),
  error = function(e) {
    message("OpenAlex lookup failed (", conditionMessage(e), "); keeping previous journal impact.")
    if (is.null(previous) || !"journal_impact" %in% names(previous)) return(NULL)
    previous |>
      distinct(issn, journal_impact) |>
      transmute(issn, journal_impact = as.numeric(journal_impact))
  }
)

if (is.null(journal_impact)) journal_impact <- tibble(issn = character(), journal_impact = numeric())

pubs <- pubs |>
  left_join(icite, by = "pmid") |>
  left_join(journal_impact, by = "issn") |>
  arrange(desc(year), desc(date), title)

# Write outputs ---------------------------------------------------------------

write_if_changed <- function(text, path) {
  old <- if (file.exists(path)) read_file(path) else ""
  if (identical(old, text)) return(invisible(FALSE))
  write_file(text, path)
  message("Updated ", path)
  invisible(TRUE)
}

write_if_changed(format_csv(select(pubs, -bib_authors), na = ""), csv_path)

bib_escape <- function(x) str_replace_all(x, c("([&%])" = "\\\\\\1", "[{}]" = ""))

bib_key <- function(authors, year, title) {
  first_last <- str_extract(authors, "^[^;]*") |>
    word(-1) |>
    iconv(to = "ASCII//TRANSLIT") |>
    str_to_lower() |>
    str_remove_all("[^a-z]")
  stop_words <- c("a", "an", "the", "of", "in", "on", "and", "for", "to", "with", "at", "by", "from", "among")
  title_word <- map_chr(str_to_lower(title), \(t) {
    words <- str_extract_all(t, "[a-z]+")[[1]]
    setdiff(words, stop_words)[1]
  })
  make.unique(paste0(first_last, year, title_word), sep = "")
}

bib_entry <- function(key, fields) {
  fields <- fields[!is.na(fields) & fields != ""]
  body <- paste0("  ", names(fields), " = {", fields, "},", collapse = "\n")
  paste0("@Article{", key, ",\n", body, "\n}\n")
}

bib <- pubs |>
  mutate(key = bib_key(authors, year, title)) |>
  pmap_chr(\(key, title, bib_authors, journal, year, month, volume, issue, pages, doi, pmid, ...) {
    bib_entry(key, c(
      title = bib_escape(title),
      author = bib_escape(bib_authors),
      journal = bib_escape(journal),
      year = year,
      month = month,
      volume = volume,
      number = issue,
      pages = pages,
      doi = doi,
      eprint = pmid,
      eprinttype = "pubmed"
    ))
  }) |>
  paste(collapse = "\n")

write_if_changed(bib, bib_path)

new <- setdiff(pubs$pmid, previous$pmid)
message(nrow(pubs), " publications; ", length(new), " new since the last run.")
walk(new, \(id) message("  + ", id, ": ", pubs$title[pubs$pmid == id]))
