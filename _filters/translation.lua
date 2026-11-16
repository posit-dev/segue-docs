-- Builds the side-by-side "translation" blocks.
--
-- In a .qmd file:
--
--   ::: {.translation}
--   ::: {.pane .sas what="DATA step"}
--   ```sas
--   ...
--   ```
--   :::
--   ::: {.pane .r what="segue"}
--   ```{r}
--   ...
--   ```
--   :::
--   :::
--
-- Each pane gets a header with the language name and the `what` text, and
-- the segue arc is placed between the two panes. Optional `result` and
-- `result-label` attributes add a footer that shows a result value.

local arc_count = 0

local function arc()
  arc_count = arc_count + 1
  local id = "arc-grad-" .. arc_count
  return pandoc.RawBlock("html", string.format([[
<div class="arc" aria-hidden="true">
<svg viewBox="0 0 44 44"><defs><linearGradient id="%s" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#2F3E9E"/><stop offset="1" stop-color="#127A68"/></linearGradient></defs>
<path class="draw" d="M5 30 C 13 8, 31 8, 39 30" fill="none" stroke="url(#%s)" stroke-width="3.5" stroke-linecap="round"/>
<circle cx="5" cy="32" r="3.5" fill="#2F3E9E"/><circle cx="39" cy="32" r="3.5" fill="#127A68"/></svg>
</div>]], id, id))
end

local function pane_head(div)
  local lang = div.classes:includes("sas") and "SAS" or "R"
  local what = div.attributes["what"] or ""
  div.attributes["what"] = nil
  return pandoc.RawBlock("html", string.format(
    '<div class="pane-head"><span class="lang">%s</span><span class="what">%s</span></div>',
    lang, what
  ))
end

local function pane_foot(div)
  local result = div.attributes["result"]
  if result == nil then
    return nil
  end
  local label = div.attributes["result-label"] or ""
  div.attributes["result"] = nil
  div.attributes["result-label"] = nil
  return pandoc.RawBlock("html", string.format(
    '<div class="pane-foot"><span class="label">%s</span><span class="result">%s</span></div>',
    label, result
  ))
end

function Div(div)
  if div.classes:includes("pane") then
    local foot = pane_foot(div)
    div.content:insert(1, pane_head(div))
    if foot then
      div.content:insert(foot)
    end
    return div
  end

  if div.classes:includes("translation") then
    local panes = {}
    for _, block in ipairs(div.content) do
      if block.t == "Div" and block.classes:includes("pane") then
        table.insert(panes, block)
      end
    end
    if #panes == 2 then
      div.content = { panes[1], arc(), panes[2] }
    end
    return div
  end
end
