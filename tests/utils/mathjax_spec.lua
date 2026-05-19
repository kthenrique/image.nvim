local unload_modules = function()
  package.loaded["image/utils/mathjax"] = nil
end

describe("mathjax renderer", function()
  local originals
  local temp_cache_dir

  before_each(function()
    unload_modules()
    temp_cache_dir = vim.fn.tempname()
    vim.fn.mkdir(temp_cache_dir, "p")
    originals = {
      stdpath = vim.fn.stdpath,
      executable = vim.fn.executable,
      system = vim.system,
      get_hl = vim.api.nvim_get_hl,
    }

    vim.fn.stdpath = function(kind)
      if kind == "cache" then return temp_cache_dir end
      return originals.stdpath(kind)
    end
    vim.fn.executable = function(command)
      if command == "node" or command == "npm" or command == "magick" or command == "convert" then return 1 end
      return originals.executable(command)
    end
    vim.api.nvim_get_hl = function(_, opts)
      if opts and opts.name == "Special" then
        return { fg = tonumber("33aa55", 16) }
      end
      return { fg = tonumber("eeeeee", 16), bg = tonumber("111111", 16) }
    end
  end)

  after_each(function()
    vim.fn.stdpath = originals.stdpath
    vim.fn.executable = originals.executable
    vim.system = originals.system
    vim.api.nvim_get_hl = originals.get_hl
    vim.fn.delete(temp_cache_dir, "rf")
    unload_modules()
  end)

  it("renders one PNG per unique request and reuses the cached file", function()
    local calls = {}
    vim.system = function(command, opts)
      calls[#calls + 1] = { command = command, opts = opts }

      if command[1] == "npm" then
        local request_path = command[#command - 1]
        local svg_path = command[#command]
        local request = vim.fn.json_decode(table.concat(vim.fn.readfile(request_path), "\n"))

        assert.are.same("x^2+y^2", request.formula)
        assert.are.same("latexmath", request.notation)
        assert.is_true(request.display)
        assert.are.same(2, request.scale)
        assert.are.same("#33aa55", request.foreground)
        assert.is_nil(request.background)

        vim.fn.writefile({ "<svg></svg>" }, svg_path)
      elseif command[1] == "magick" or command[1] == "convert" then
        local png_path = command[3]:match("^png:(.+)$")
        vim.fn.writefile({ "dummy png" }, png_path)
      end

      return {
        wait = function()
          return { code = 0, stdout = "", stderr = "" }
        end,
      }
    end

    local mathjax = require("image/utils/mathjax")
    local first = mathjax.render_formula("x^2+y^2", {
      notation = "latexmath",
      display = true,
      scale = 2,
      foreground = "Special",
    })
    local second = mathjax.render_formula("x^2+y^2", {
      notation = "latexmath",
      display = true,
      scale = 2,
      foreground = "Special",
    })

    assert.are.same(first, second)
    assert.are.same(2, #calls)
    assert.are.same("#33aa55", mathjax.theme_key({ foreground = "Special" }))
  end)

  it("accepts hex foreground colors", function()
    local mathjax = require("image/utils/mathjax")

    assert.are.same("#ff00aa", mathjax.theme_key({ foreground = "#FF00AA" }))
  end)
end)
