library(tidyverse)
library(RefManageR)
library(htmltools)

`%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a
nz_chr <- function(x) ifelse(is.na(x) | trimws(x) == "", NA_character_, x)
format_bib_text <- function(x) {
  if (is.null(x) || length(x) == 0 || is.na(x)) return(NA_character_)
  x <- as.character(x)

  # Line breaks & paragraphs: \newline, \\, or \par
  x <- gsub("\\\\(?:newline|par)\\b|\\\\\\\\", "<br>", x, perl = TRUE)

  # Italics & Bold: \textit{...}, \emph{...}, \textbf{...}
  x <- gsub("\\\\(?:textit|emph)\\{([^}]+)\\}", "<i>\\1</i>", x, perl = TRUE)
  x <- gsub("\\\\textbf\\{([^}]+)\\}", "<b>\\1</b>", x, perl = TRUE)

  # Superscripts & Subscripts: $^{2}$, ^2, $_{2}$, _2, \textsuperscript{...}
  x <- gsub("\\\\textsuperscript\\{([^}]+)\\}", "<sup>\\1</sup>", x, perl = TRUE)
  x <- gsub("\\\\textsubscript\\{([^}]+)\\}", "<sub>\\1</sub>", x, perl = TRUE)
  x <- gsub("\\$?\\^\\{?([^{}$\\s]+)\\}?\\$?", "<sup>\\1</sup>", x, perl = TRUE)
  x <- gsub("\\$?_\\{?([^{}$\\s]+)\\}?\\$?", "<sub>\\1</sub>", x, perl = TRUE)

  # Common LaTeX symbols & escaped punctuation
  x <- gsub("\\\\([%&$#_])", "\\1", x, perl = TRUE)
  x <- gsub("---", "&mdash;", x, fixed = TRUE)
  x <- gsub("--", "&ndash;", x, fixed = TRUE)

  # Strip remaining protective BibTeX braces
  gsub("[{}]", "", x, perl = TRUE)
}

fmt_authors_card <- function(entry) {
  au <- entry$author
  if (is.null(au) || length(au) == 0) return(NA_character_)
  pieces <- vapply(au, function(a) paste(as.character(a$family), collapse = " "), character(1))
  pieces <- pieces[nzchar(pieces)]
  if (!length(pieces)) return(NA_character_)
  if (length(pieces) == 1) pieces
  else paste(paste(pieces[-length(pieces)], collapse = ", "), "&", pieces[length(pieces)])
}

render_pubs <- function(bib_path = "publications.bib", topic = NULL) {
  bib <- ReadBib(bib_path, check = FALSE)
  keys <- names(bib)

  rows <- tibble(
    key   = keys,
    entry = lapply(keys, function(k) bib[k])
  ) |>
    mutate(
      # 2. Call format_bib_text() instead of strip_braces()
      title        = map_chr(entry, ~ format_bib_text(.x$title %||% "")),
      authors_card = map_chr(entry, fmt_authors_card),
      year         = map_chr(entry, ~ as.character(.x$year %||% .x$date %||% "")),
      venue        = map_chr(entry, ~ format_bib_text(.x$journal %||% .x$booktitle %||% "")),
      abstract     = map_chr(entry, ~ format_bib_text(.x$abstract %||% NA_character_)),
      keywords     = map_chr(entry, ~ tolower(as.character(.x$keywords %||% ""))),
      doi          = map_chr(entry, ~ .x$doi %||% NA_character_),
      url_fallback = map_chr(entry, ~ .x$url %||% NA_character_),
      bibtex       = map_chr(entry, ~ paste0(utils::toBibtex(.x), collapse = "\n")),
      doi_url      = if_else(!is.na(nz_chr(doi)), paste0("https://doi.org/", doi), url_fallback)
    )

  # Filter by topic keyword if provided
  if (!is.null(topic) && nzchar(topic)) {
    rows <- rows |> filter(grepl(tolower(topic), keywords, fixed = TRUE))
  }

  if (nrow(rows) == 0) {
    return(tags$p("No publications listed under this topic yet."))
  }

  cards <- pmap(rows, function(key, title, authors_card, year, venue, abstract, bibtex, doi_url, ...) {
    payloads <- tags$div(
      style = "display:none;",
      tags$div(class = "payload-abstract", HTML(abstract %||% "")),
      tags$div(class = "payload-bibtex",   bibtex   %||% "")
    )

    # 3. Wrap title in HTML() so <i> tags render instead of showing as literal text
    ttl_node <- if (isTRUE(nzchar(doi_url %||% ""))) {
      tags$div(class = "pub-title", tags$a(HTML(title), href = doi_url, target = "_blank", rel = "noopener"))
    } else {
      tags$div(class = "pub-title", HTML(title))
    }

    venue_year <- paste(
      c(if (nzchar(venue %||% "")) as.character(tags$em(venue)) else NULL,
        if (nzchar(year %||% "")) paste0("(", year, ")") else NULL),
      collapse = " "
    )

    meta <- tags$div(
      class = "pub-meta",
      if (nzchar(authors_card %||% "")) tagList(HTML(authors_card), tags$br()) else NULL,
      if (nzchar(venue_year)) HTML(venue_year) else NULL
    )

    actions <- tags$div(
      class = "pub-actions",
      tags$a("Abstract", href = "#", `data-action` = "abstract", role = "button"),
      tags$a("BibTeX",   href = "#", `data-action` = "bib",      role = "button")
    )

    toggle_panel <- tags$div(
      class = "toggle-area", `data-current` = "",
      tags$button(class = "copy-btn", "Copy"),
      tags$span(class = "copy-toast", "Copied!"),
      tags$div(class = "panel-label", "—"),
      tags$div(class = "content")
    )

    tags$div(class = "pub-card", id = key, `data-key` = key, ttl_node, meta, actions, toggle_panel, payloads)
  })

  browsable(tags$div(cards))
}