local document = require("image/utils/document")
local formulas = require("image/integrations/asciidoc/formulas")
local mathjax = require("image/utils/mathjax")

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

local function query_buffer_images(buffer, ctx)
  local buf = buffer or vim.api.nvim_get_current_buf()
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local images = {}
  local formula_scale = ctx and ctx.options and ctx.options.formula_scale or 1.6
  local formula_foreground = ctx and ctx.options and ctx.options.formula_foreground or "Normal"

  local pattern = "image::?([^%[]+)%[(.-)%]"

  for row, line in ipairs(lines) do
    for url, alt in line:gmatch(pattern) do
      local s, e = line:find("image:" .. url .. "[" .. alt .. "]", 1, true)
      if not s then
        s, e = line:find("image::" .. url .. "[" .. alt .. "]", 1, true)
      end
      if s and e then
        local node = create_fake_ts_node(line:sub(s, e), row - 1, s - 1, row - 1, e - 1)
        table.insert(images, {
          node = node,
          url = url,
          alt = alt,
          range = { start_row = row - 1, start_col = s - 1, end_row = row - 1, end_col = e - 1 },
        })
      end
    end
  end

  for _, formula in ipairs(formulas.query_buffer_formulas(buf)) do
    local path = mathjax.render_formula(formula.formula, {
      notation = formula.notation,
      display = formula.display,
      scale = formula_scale,
      foreground = formula_foreground,
    })

    if path then
      images[#images + 1] = {
        node = formula.node,
        url = path,
        range = formula.range,
      }
    end
  end

  table.sort(images, function(a, b)
    if a.range.start_row ~= b.range.start_row then return a.range.start_row < b.range.start_row end
    return a.range.start_col < b.range.start_col
  end)

  return images
end

local integration = document.create_document_integration({
  name = "asciidoc",
  debug = true,
  cache_key = function(buffer, filetype, ctx)
    local formula_scale = ctx and ctx.options and ctx.options.formula_scale or 1.6
    local formula_foreground = ctx and ctx.options and ctx.options.formula_foreground or "Normal"
    return string.format(
      "asciidoc:%d:%s:%s:%s",
      buffer,
      filetype,
      mathjax.theme_key({ foreground = formula_foreground }),
      formula_scale
    )
  end,
  default_options = {
    clear_in_insert_mode = false,
    download_remote_images = true,
    formula_foreground = "Normal",
    formula_scale = 1.6,
    only_render_image_at_cursor = false,
    only_render_image_at_cursor_mode = "popup",
    floating_windows = false,
    filetypes = { "asciidoc", "adoc" },
  },
  query_buffer_images = query_buffer_images,
})

integration.query_buffer_images = query_buffer_images

return integration
