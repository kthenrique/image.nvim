local logger = require("image/utils/logger")
local utils = require("image/utils")

local log = logger.within("utils.mathjax")
local uv = vim.uv or vim.loop

local cache_dir = vim.fn.stdpath("cache") .. "/image.nvim/mathjax"
local helper_path = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h") .. "/mathjax/render_svg.js"

local has_magick = vim.fn.executable("magick") == 1
local has_convert = vim.fn.executable("convert") == 1
local convert_cmd = has_magick and "magick" or "convert"

local function guard()
  if not (has_magick or has_convert) then
    error("image.nvim: ImageMagick CLI tools not found (need 'magick' or 'convert')")
  end
end

local function ensure_cache_dir()
  vim.fn.mkdir(cache_dir, "p")
  return cache_dir
end

local function to_hex(color)
  if type(color) ~= "number" then return nil end
  return string.format("#%06x", color)
end

local function is_hex_color(color)
  return type(color) == "string" and color:match("^#%x%x%x%x%x%x$") ~= nil
end

local function get_normal_colors()
  local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = "Normal", link = false })
  if not ok or type(hl) ~= "table" then return {} end
  return {
    foreground = to_hex(hl.fg),
    background = to_hex(hl.bg),
  }
end

local function resolve_foreground(value)
  if value == nil then return get_normal_colors().foreground end
  if is_hex_color(value) then return value:lower() end

  local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = value, create = false, link = false })
  if not ok or type(hl) ~= "table" then return nil end
  return to_hex(hl.fg)
end

local function run_command(command)
  if vim.system then
    local result = vim.system(command, { text = true }):wait()
    return result.code or 0, result.stdout or "", result.stderr or ""
  end

  local output = vim.fn.system(command)
  return vim.v.shell_error, output or "", ""
end

local function write_file(path, content)
  local file = io.open(path, "wb")
  if not file then return false end
  file:write(content)
  file:close()
  return true
end

local function build_request(formula, opts)
  return {
    formula = formula,
    notation = opts.notation or "latexmath",
    display = opts.display == true,
    scale = opts.scale or 1,
    foreground = resolve_foreground(opts.foreground),
  }
end

local function convert_svg_to_png(svg_path, png_path)
  guard()
  local code, _, stderr = run_command({ convert_cmd, "-background", "transparent", svg_path, "png:" .. png_path })
  if code ~= 0 then
    error(("SVG to PNG conversion failed: %s"):format(stderr ~= "" and stderr or "unknown error"))
  end
end

local function output_path_for_request(request)
  local key = utils.hash.sha256(utils.json.encode(request))
  return string.format("%s/%s.png", ensure_cache_dir(), key)
end

local function render_request(request, output_path)
  local request_path = string.format("%s/%s.json", ensure_cache_dir(), utils.hash.sha256(vim.fn.tempname() .. output_path))
  if not write_file(request_path, utils.json.encode(request)) then
    log.error("Failed to write MathJax request file", { path = request_path })
    return nil
  end

  local svg_path = output_path:gsub("%.png$", ".svg")

  local code, stdout, stderr = run_command({
    "npm",
    "exec",
    "--yes",
    "--package=mathjax-full",
    "--",
    "node",
    helper_path,
    request_path,
    svg_path,
  })

  vim.fn.delete(request_path)

  if code ~= 0 then
    vim.fn.delete(svg_path)
    log.error("MathJax SVG render failed", { code = code, stdout = stdout, stderr = stderr, request = request })
    return nil
  end

  if not uv.fs_stat(svg_path) then
    log.error("MathJax render did not create an SVG output file", { path = svg_path, request = request })
    return nil
  end

  local ok, err = pcall(convert_svg_to_png, svg_path, output_path)
  vim.fn.delete(svg_path)

  if not ok then
    log.error("MathJax SVG to PNG conversion failed", { error = err, svg_path = svg_path, png_path = output_path })
    return nil
  end

  if not uv.fs_stat(output_path) then
    log.error("MathJax PNG conversion did not create an output file", { path = output_path, request = request })
    return nil
  end

  return output_path
end

local M = {}

function M.theme_key(opts)
  return resolve_foreground(opts and opts.foreground) or "none"
end

function M.render_formula(formula, opts)
  if vim.fn.executable("node") ~= 1 or vim.fn.executable("npm") ~= 1 then
    log.warn("MathJax rendering requires both node and npm")
    return nil
  end

  local request = build_request(formula, opts or {})
  local output_path = output_path_for_request(request)
  if uv.fs_stat(output_path) then return output_path end
  return render_request(request, output_path)
end

return M
