local function create_fake_ts_node(text, start_row, start_col, end_row, end_col)
  local node = {}
  node._text = text
  node._range = { start_row, start_col, end_row, end_col }

  function node:range()
    return table.unpack(self._range)
  end

  function node:text()
    return self._text
  end

  return node
end

local formula_styles = {
  stem = true,
  asciimath = true,
  latexmath = true,
}

local function get_block_formula_style(line)
  local attrs = line:match("^%[(.-)%]%s*$")
  if not attrs then return nil end

  for token in attrs:gmatch("[^,%s]+") do
    local style = token:match("^([%a]+)")
    if style and formula_styles[style] then return style end
  end
end

local function resolve_stem_notation(default_notation, style)
  if style == "stem" then return default_notation end
  return style
end

local function get_default_stem_notation(lines)
  for _, line in ipairs(lines) do
    local value = line:match("^:stem:%s*(.-)%s*$")
    if value ~= nil then
      if value == "latexmath" then return "latexmath" end
      return "asciimath"
    end
  end

  return "asciimath"
end

local function find_closing_bracket(line, start_col)
  local escaped = false
  for col = start_col, #line do
    local char = line:sub(col, col)
    if char == "\\" and not escaped then
      escaped = true
    elseif char == "]" and not escaped then
      return col
    else
      escaped = false
    end
  end
end

local function get_source_text(lines, start_row, end_row)
  local chunks = {}
  for row = start_row, end_row do
    chunks[#chunks + 1] = lines[row]
  end
  return table.concat(chunks, "\n")
end

local function parse_block_formulas(lines, default_notation, formulas)
  local blocked_rows = {}
  local row = 1
  while row <= #lines do
    local style = get_block_formula_style(lines[row])
    if not (style and formula_styles[style] and lines[row + 1] == "++++") then
      row = row + 1
      goto continue
    end

    local closing_row = row + 2
    while closing_row <= #lines and lines[closing_row] ~= "++++" do
      closing_row = closing_row + 1
    end

    if closing_row > #lines then break end

    local formula_lines = {}
    for line_row = row + 2, closing_row - 1 do
      formula_lines[#formula_lines + 1] = lines[line_row]
    end

    local source = get_source_text(lines, row, closing_row)
    for blocked_row = row, closing_row do
      blocked_rows[blocked_row] = true
    end
    formulas[#formulas + 1] = {
      node = create_fake_ts_node(source, row - 1, 0, closing_row - 1, #lines[closing_row]),
      formula = table.concat(formula_lines, "\n"),
      notation = resolve_stem_notation(default_notation, style),
      display = true,
      range = {
        start_row = row - 1,
        start_col = 0,
        end_row = closing_row - 1,
        end_col = #lines[closing_row],
      },
    }
    row = closing_row + 1

    ::continue::
  end

  return blocked_rows
end

local function parse_inline_formulas(lines, default_notation, formulas, blocked_rows)
  for row, line in ipairs(lines) do
    if blocked_rows[row] then goto continue_row end
    local col = 1
    while col <= #line do
      local start_col, macro_end, style = line:find("([%a]+):%[", col)
      if not start_col then break end

      if not formula_styles[style] then
        col = macro_end + 1
        goto continue
      end

      local close_col = find_closing_bracket(line, macro_end + 1)
      if not close_col then break end

      local source = line:sub(start_col, close_col)
      formulas[#formulas + 1] = {
        node = create_fake_ts_node(source, row - 1, start_col - 1, row - 1, close_col - 1),
        formula = line:sub(macro_end + 1, close_col - 1):gsub("\\%]", "]"),
        notation = resolve_stem_notation(default_notation, style),
        display = false,
        range = {
          start_row = row - 1,
          start_col = start_col - 1,
          end_row = row - 1,
          end_col = close_col - 1,
        },
      }
      col = close_col + 1

      ::continue::
    end

    ::continue_row::
  end
end

local M = {}

function M.query_buffer_formulas(buffer)
  local buf = buffer or vim.api.nvim_get_current_buf()
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local formulas = {}
  local default_notation = get_default_stem_notation(lines)

  local blocked_rows = parse_block_formulas(lines, default_notation, formulas)
  parse_inline_formulas(lines, default_notation, formulas, blocked_rows)

  table.sort(formulas, function(a, b)
    if a.range.start_row ~= b.range.start_row then return a.range.start_row < b.range.start_row end
    return a.range.start_col < b.range.start_col
  end)

  return formulas
end

return M
