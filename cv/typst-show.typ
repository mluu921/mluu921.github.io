// Maps YAML frontmatter -> arguments of the `cv()` function in typst-template.typ.
// To expose a new YAML field, add a matching if-block below (see existing ones)
// and add a parameter to cv() in typst-template.typ.

#show: doc => cv(
$if(name)$
  name: [$name$],
$endif$
$if(position)$
  position: [$position$],
$endif$
$if(affiliation)$
  affiliation: [$affiliation$],
$endif$
$if(email)$
  email: "$email$",
$endif$
$if(homepage)$
  website: "$homepage$",
$endif$
$if(github)$
  github: "$github$",
$endif$
$if(linkedin)$
  linkedin: "$linkedin$",
$endif$
$if(orcid)$
  orcid: "$orcid$",
$endif$
$if(scholar)$
  scholar: "$scholar$",
$endif$
$if(date)$
  date: [$date$],
$endif$
  doc,
)
