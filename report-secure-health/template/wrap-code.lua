-- Hard-wrap long lines in code blocks so they do not overflow the page (no fvextra available).
local W = 70
local function wrap(line)
  local out, indent = {}, line:match("^(%s*)")
  local first = true
  while utf8.len(line) and utf8.len(line) > W do
    local cut = utf8.offset(line, W + 1) - 1
    local head = line:sub(1, cut)
    local sp = head:match("^.*() ")
    if sp and sp > #indent + 10 then cut = sp end
    table.insert(out, line:sub(1, cut))
    line = indent .. "    " .. line:sub(cut + 1):gsub("^%s+", "")
    first = false
  end
  table.insert(out, line)
  return table.concat(out, "\n")
end
function CodeBlock(cb)
  local lines = {}
  for l in (cb.text .. "\n"):gmatch("(.-)\n") do table.insert(lines, wrap(l)) end
  cb.text = table.concat(lines, "\n")
  return cb
end
