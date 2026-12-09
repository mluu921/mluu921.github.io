// CV Typst template partial for Quarto.
//
// Defines a single function `cv(...)` which is called by typst-show.typ with
// values pulled from the document's YAML frontmatter. Edit colors, font sizes,
// spacing, and heading styles here without touching the rest of the project.
//
// Also defines `cv-entry(...)`, which entry.lua emits for each `.entry` / `.row` div.

#let cv-muted = rgb("#555555")

// One CV entry: title with dates right-aligned on the same line, organization below.
// `plain: true` (a `.row` div) is a compact one-line row with a non-bold title.
#let cv-entry(title: none, org: none, when: none, plain: false) = block(
  width: 100%,
  breakable: false,
  above: if plain { 0.45em } else { 0.9em },
  below: if plain { 0.45em } else { 0.65em },
)[
  #grid(
    columns: (1fr, auto),
    column-gutter: 1em,
    if plain { title } else { text(weight: "bold")[#title] },
    if when != none { text(fill: cv-muted)[#when] } else { [] },
  )
  #if org != none {
    v(-0.4em)
    text(fill: cv-muted, style: "italic")[#org]
  }
]

#let cv(
  // Title block (from YAML)
  name: none,
  position: none,
  affiliation: none,
  email: none,
  website: none,
  github: none,
  linkedin: none,
  orcid: none,
  scholar: none,
  date: none,
  // Page setup (overridable via _quarto.yml format.typst.* — defaults match it)
  paper: "us-letter",
  margin: (x: 0.75in, y: 0.75in),
  fontsize: 10pt,
  // Styling knobs
  accent: rgb("#0a3d62"),
  muted: rgb("#555555"),
  body,
) = {

  // ----- Page & text setup -----
  set page(
    paper: paper,
    margin: margin,
    header: if date != none {
      align(right)[
        #text(size: 8pt, fill: muted)[Last updated: #date]
      ]
    } else { none },
  )
  set text(size: fontsize, lang: "en")
  set par(justify: false, leading: 0.55em)
  set list(indent: 0.6em, body-indent: 0.4em)

  // ----- Heading styles -----
  set heading(numbering: none)

  // `## Section` in markdown -> level 2 heading -> CV section bar
  show heading.where(level: 2): it => block(
    width: 100%,
    above: 1.0em,
    below: 0.4em,
  )[
    #text(size: 11.5pt, weight: "bold", fill: accent)[#upper(it.body)]
    #v(-0.4em)
    #line(length: 100%, stroke: 0.6pt + accent)
  ]

  // `### Sub` in markdown -> level 3 heading -> small bold sub-heading
  show heading.where(level: 3): it => block(
    above: 0.5em,
    below: 0.2em,
  )[
    #text(size: 10.5pt, weight: "bold")[#it.body]
  ]

  // ----- Build contact line from YAML fields -----
  let contact-items = ()
  if email != none {
    // Pandoc's Typst writer escapes `@` as `\@` when substituting YAML strings.
    // Strip the backslash so the email displays and links correctly.
    let e = email.replace("\\", "")
    contact-items.push(link("mailto:" + e)[#e])
  }
  if website != none {
    // Same escaping issue as the email: `/` arrives as `\/`
    let website = website.replace("\\", "")
    let display = website
    if display.starts-with("https://") { display = display.slice(8) }
    else if display.starts-with("http://") { display = display.slice(7) }
    contact-items.push(link(website)[#display])
  }
  if github != none {
    let gh = github
    if gh.starts-with("@") { gh = gh.slice(1) }
    contact-items.push(link("https://github.com/" + gh)[github.com/#gh])
  }
  if linkedin != none {
    let li = linkedin.replace("\\", "")
    contact-items.push(link("https://www.linkedin.com/in/" + li)[linkedin.com/in/#li])
  }
  if orcid != none {
    let id = orcid.replace("\\", "")
    contact-items.push(link("https://orcid.org/" + id)[ORCID #id])
  }
  if scholar != none {
    contact-items.push(link(scholar.replace("\\", ""))[Google Scholar])
  }

  // ----- Title block -----
  align(center)[
    #text(size: 22pt, weight: "bold")[#name]
  ]
  if position != none {
    v(-0.7em)
    align(center)[
      #text(size: 11pt, weight: "semibold")[#position]
    ]
  }
  if affiliation != none {
    align(center)[
      #text(size: 10pt, fill: muted)[#affiliation]
    ]
  }
  if contact-items.len() > 0 {
    align(center)[
      #text(size: 9.5pt)[#contact-items.join(" · ")]
    ]
  }

  v(0.6em)

  // ----- Body (markdown content from index.qmd) -----
  body
}
