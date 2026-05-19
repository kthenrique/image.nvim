local unload_modules = function()
  package.loaded["image/integrations/asciidoc"] = nil
  package.loaded["image/integrations/asciidoc/formulas"] = nil
end

describe("asciidoc integration", function()
  local buffer
  local originals
  local mathjax_calls

  before_each(function()
    unload_modules()
    buffer = vim.api.nvim_create_buf(false, true)
    originals = {
      render_formula = package.loaded["image/utils/mathjax"],
    }

    mathjax_calls = {}
    package.loaded["image/utils/mathjax"] = {
      theme_key = function(opts)
        return opts and opts.foreground or "theme"
      end,
      render_formula = function(formula, opts)
        mathjax_calls[#mathjax_calls + 1] = { formula = formula, opts = opts }
        return "/tmp/" .. formula:gsub("[^%w]+", "-") .. ".png"
      end,
    }
  end)

  after_each(function()
    package.loaded["image/utils/mathjax"] = originals.render_formula
    if vim.api.nvim_buf_is_valid(buffer) then vim.api.nvim_buf_delete(buffer, { force = true }) end
    unload_modules()
  end)

  it("returns both image macros and rendered formulas", function()
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, {
      "image::cat.png[Cat]",
      ":stem: latexmath",
      "stem:[x^2 + y^2]",
    })

    local matches = require("image/integrations/asciidoc").query_buffer_images(buffer)

    assert.are.same(2, #matches)
    assert.are.same("cat.png", matches[1].url)
    assert.are.same("/tmp/x-2-y-2-.png", matches[2].url)
    assert.are.same(1, #mathjax_calls)
    assert.are.same("x^2 + y^2", mathjax_calls[1].formula)
    assert.are.same({ notation = "latexmath", display = false, scale = 1.6, foreground = "Normal" }, mathjax_calls[1].opts)
  end)

  it("passes configured formula scale and foreground to MathJax", function()
    local integration = require("image/integrations/asciidoc")
    local ctx = {
      options = {
        formula_foreground = "Special",
        formula_scale = 2.25,
      },
    }

    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, {
      ":stem: latexmath",
      "stem:[x^2 + y^2]",
    })

    integration.query_buffer_images(buffer, ctx)

    assert.are.same(1, #mathjax_calls)
    assert.are.same(2.25, mathjax_calls[1].opts.scale)
    assert.are.same("Special", mathjax_calls[1].opts.foreground)
  end)
end)
