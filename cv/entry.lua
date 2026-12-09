-- CV entries with right-aligned dates, for both the HTML page and the Typst PDF.
--
--   ::: {.entry title="Job title" org="Employer, City, ST" when="2016 – Present"}
--   - Optional bullets or paragraphs (kept as normal Markdown)
--   :::
--
-- `.entry` puts the title in bold with `org` on a second, muted line.
-- `.row` is a one-line variant (plain title, no org) for short lists such as conferences.
-- Typst output calls cv-entry() from typst-template.typ.

local function html_escape(s)
  return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

local function typst_string(s)
  if s == nil or s == "" then return "none" end
  return '"' .. s:gsub("\\", "\\\\"):gsub('"', '\\"') .. '"'
end

local function html_head(title, org, when, plain)
  local title_html = plain and html_escape(title) or ("<strong>" .. html_escape(title) .. "</strong>")
  local out = '<div class="cv-entry-head"><span class="cv-entry-title">' .. title_html .. "</span>"
  if when ~= "" then
    out = out .. '<span class="cv-entry-when">' .. html_escape(when) .. "</span>"
  end
  out = out .. "</div>"
  if org ~= "" then
    out = out .. '<div class="cv-entry-org">' .. html_escape(org) .. "</div>"
  end
  return out
end

function Div(div)
  local is_entry = div.classes:includes("entry")
  local is_row = div.classes:includes("row")
  if not (is_entry or is_row) then return nil end

  local title = div.attributes.title or ""
  local org = div.attributes.org or ""
  local when = div.attributes.when or ""

  if quarto.doc.is_format("typst") then
    local call = string.format(
      "#cv-entry(title: %s, org: %s, when: %s, plain: %s)",
      typst_string(title), typst_string(org), typst_string(when), is_row and "true" or "false"
    )
    local blocks = pandoc.List({ pandoc.RawBlock("typst", call) })
    blocks:extend(div.content)
    return blocks
  end

  if quarto.doc.is_format("html") then
    div.content:insert(1, pandoc.RawBlock("html", html_head(title, org, when, is_row)))
    div.classes = pandoc.List({ is_row and "cv-row" or "cv-entry" })
    div.attributes = {}
    return div
  end

  -- Other formats: a plain bold line with the dates in parentheses
  local line = { pandoc.Strong(title) }
  if org ~= "" then table.insert(line, pandoc.Str(" — " .. org)) end
  if when ~= "" then table.insert(line, pandoc.Str(" (" .. when .. ")")) end
  local blocks = pandoc.List({ pandoc.Para(line) })
  blocks:extend(div.content)
  return blocks
end
