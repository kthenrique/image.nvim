local unload_modules = function()
  package.loaded["image/integrations/asciidoc/formulas"] = nil
end

describe("asciidoc formula parsing", function()
  local buffer

  before_each(function()
    unload_modules()
    buffer = vim.api.nvim_create_buf(false, true)
  end)

  after_each(function()
    if vim.api.nvim_buf_is_valid(buffer) then vim.api.nvim_buf_delete(buffer, { force = true }) end
    unload_modules()
  end)

  it("finds inline stem, latexmath, and asciimath formulas", function()
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, {
      ":stem: latexmath",
      "Water is stem:[H_2O] and latexmath:[x^2 + y^2] and asciimath:[sqrt(4) = 2].",
    })

    local formulas = require("image/integrations/asciidoc/formulas").query_buffer_formulas(buffer)

    assert.are.same(3, #formulas)
    assert.are.same("latexmath", formulas[1].notation)
    assert.are.same("H_2O", formulas[1].formula)
    assert.is_false(formulas[1].display)

    assert.are.same("latexmath", formulas[2].notation)
    assert.are.same("x^2 + y^2", formulas[2].formula)
    assert.is_false(formulas[2].display)

    assert.are.same("asciimath", formulas[3].notation)
    assert.are.same("sqrt(4) = 2", formulas[3].formula)
    assert.is_false(formulas[3].display)
  end)

  it("finds block formulas and does not rescan their contents inline", function()
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, {
      "[stem]",
      "++++",
      "x = stem:[not-inline]",
      "++++",
      "",
      "[asciimath]",
      "++++",
      "sqrt(4) = 2",
      "++++",
    })

    local formulas = require("image/integrations/asciidoc/formulas").query_buffer_formulas(buffer)

    assert.are.same(2, #formulas)
    assert.are.same("asciimath", formulas[1].notation)
    assert.is_true(formulas[1].display)
    assert.are.same("x = stem:[not-inline]", formulas[1].formula)
    assert.are.same({ 0, 0, 3, 4 }, { formulas[1].node:range() })

    assert.are.same("asciimath", formulas[2].notation)
    assert.is_true(formulas[2].display)
    assert.are.same("sqrt(4) = 2", formulas[2].formula)
  end)

  it("uses asciimath as the default notation when stem attribute is omitted", function()
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, {
      "stem:[sqrt(9) = 3]",
    })

    local formulas = require("image/integrations/asciidoc/formulas").query_buffer_formulas(buffer)

    assert.are.same(1, #formulas)
    assert.are.same("asciimath", formulas[1].notation)
  end)

  it("accepts decorated block attribute lists", function()
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, {
      "[stem#eq1,role=hero]",
      "++++",
      "x = y",
      "++++",
    })

    local formulas = require("image/integrations/asciidoc/formulas").query_buffer_formulas(buffer)

    assert.are.same(1, #formulas)
    assert.are.same("asciimath", formulas[1].notation)
    assert.is_true(formulas[1].display)
    assert.are.same("x = y", formulas[1].formula)
  end)
end)
