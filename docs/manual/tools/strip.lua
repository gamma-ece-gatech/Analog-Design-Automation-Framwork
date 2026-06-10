-- pandoc filter for converting repo markdown into manual appendices
-- 1. drop mermaid diagrams (the manual has proper TikZ figures)
-- 2. flatten hyperlinks to their text (md cross-links don't resolve in the PDF)
-- 3. drop headers whose section becomes empty after (1)

function Link(el)
  return el.content
end

function CodeBlock(el)
  if el.classes:includes('mermaid') then
    return {}
  end
end

-- runs after the element filters above, so mermaid blocks are already gone
function Pandoc(doc)
  local blocks = doc.blocks
  local out = pandoc.List()
  local i = 1
  while i <= #blocks do
    local b = blocks[i]
    if b.t == 'Header' then
      local j = i + 1
      local n = 0
      while j <= #blocks and not (blocks[j].t == 'Header'
                                  and blocks[j].level <= b.level) do
        n = n + 1
        j = j + 1
      end
      if n == 0 then
        -- empty leaf section: skip the header entirely
        i = i + 1
      else
        out:insert(b)
        i = i + 1
      end
    else
      out:insert(b)
      i = i + 1
    end
  end
  doc.blocks = out
  return doc
end
