-- Headless phases run by install.sh. An uncaught error falls through to :cquit.
local M = {}

-- A migrated home directory can contain native libraries for the old CPU.
local function native_fzf(check)
  local ok, err = pcall(require, "fzf_lib")
  if ok then
    return
  end
  assert(not check, err)
  local plugin = require("lazy.core.config").plugins["telescope-fzf-native.nvim"]
  local build = vim.system({ "make", "-B" }, { cwd = plugin.dir }):wait(120000)
  assert(build.code == 0, build.stderr)
  package.loaded.fzf_lib = nil
  require("fzf_lib")
end

local function plugins(stage)
  local lazy = require("lazy")
  local git = require("lazy.manage.git")
  local lock = require("lazy.manage.lock")
  local changed = {}
  for _, plugin in ipairs(lazy.plugins()) do
    assert(plugin._.installed, "Missing plugin: " .. plugin.name)
    assert(not require("lazy.core.plugin").has_errors(plugin), "Failed to install: " .. plugin.name)
    local pin = lock.get(plugin)
    if pin and not plugin._.is_local and (git.info(plugin.dir) or {}).commit ~= pin.commit then
      table.insert(changed, plugin.name)
    end
  end

  -- A fresh process reads the original lock after Lazy's initial install.
  if stage == "plugins" and #changed > 0 then
    lazy.restore({ wait = true, show = false, plugins = changed })
  elseif stage == "tools" or stage == "check" then
    assert(#changed == 0, "Plugins differ from lazy-lock.json: " .. table.concat(changed, ", "))
    native_fzf(stage == "check")
  end
end

local function treesitter(check)
  local ts = require("nvim-treesitter")
  local languages = require("jlewe.treesitter_languages")
  if not check then
    assert(ts.install(languages, { summary = true }):wait(300000), "Treesitter install failed")
    assert(ts.update(languages, { summary = true }):wait(300000), "Treesitter update failed")
  end
  local installed = ts.get_installed("parsers")
  local broken = {}
  for _, language in ipairs(languages) do
    local ok, loaded = pcall(vim.treesitter.language.add, language)
    if not (vim.list_contains(installed, language) and ok and loaded) then
      table.insert(broken, language)
    end
  end
  if #broken > 0 then
    assert(not check, "Missing or incompatible parsers: " .. table.concat(broken, ", "))
    assert(ts.install(broken, { force = true }):wait(300000), "Treesitter rebuild failed")
    for _, language in ipairs(broken) do
      assert(vim.treesitter.language.add(language))
    end
  end
end

local function executable_on_host(bin)
  if vim.fn.executable(bin) ~= 1 then
    return false
  end
  -- Mason wraps some native executables (e.g. lua-language-server) in
  -- Bash. A copied launcher can still point at an old home or an Intel build.
  local file = io.open(bin, "rb")
  if not file then
    return false
  end
  local header = file:read(4096)
  file:close()
  if not header then
    return false
  end
  local target = header:match('^#!/usr/bin/env bash\n.-\nexec "(/[^"\n]+)"')
  if target then
    if vim.fn.executable(target) ~= 1 then
      return false
    end
    bin = target
  end
  if jit.os == "OSX" and jit.arch == "arm64" then
    local result = vim.system({ "file", "-Lb", bin }):wait()
    local kind = result.stdout
    if result.code ~= 0 or kind:find("ELF", 1, true) then
      return false
    end
    if kind:find("Mach-O", 1, true) and not kind:find("arm64", 1, true) then
      return false
    end
  end
  return true
end

local function usable(pkg)
  if not pkg:is_installed() then
    return false
  end
  for executable in pairs(pkg.spec.bin or {}) do
    if not executable_on_host(vim.fn.stdpath("data") .. "/mason/bin/" .. executable) then
      return false
    end
  end
  -- The scripts can survive a Homebrew upgrade that broke their interpreter.
  if pkg.spec.source.id:match("^pkg:pypi/") then
    return executable_on_host(pkg:get_install_path() .. "/venv/bin/python")
  end
  return true
end

local function mason(check)
  local registry = require("mason-registry")
  local names = require("jlewe.tooling").mason_packages
  local function missing(name)
    return not registry.is_installed(name) or not registry.has_package(name)
  end
  if not check and vim.iter(names):any(missing) then
    local refreshed, detail
    registry.refresh(function(ok, result)
      refreshed, detail = ok, result
    end)
    assert(
      vim.wait(120000, function()
        return refreshed ~= nil
      end),
      "Mason registry refresh timed out"
    )
    if not refreshed then
      error("Mason registry refresh failed: " .. vim.inspect(detail))
    end
  end

  local packages = vim
    .iter(names)
    :map(registry.get_package)
    :filter(function(pkg)
      return not usable(pkg)
    end)
    :totable()
  local pending, errors = {}, {}
  for _, pkg in ipairs(packages) do
    local name = pkg.name
    assert(not check, "Missing or incompatible Mason package: " .. name)
    pending[name] = true
    pkg:install({}, function(ok, result)
      pending[name] = nil
      if not ok then
        table.insert(errors, name .. ": " .. tostring(result))
      end
    end)
  end
  assert(
    vim.wait(600000, function()
      return next(pending) == nil
    end, 100),
    "Mason timed out: " .. table.concat(vim.tbl_keys(pending), ", ")
  )
  assert(#errors == 0, "Mason install failed: " .. table.concat(errors, "\n"))

  for _, pkg in ipairs(packages) do
    assert(usable(pkg), "Mason package still unusable: " .. pkg.name)
  end
end

function M.run()
  local stage = vim.env.DOTFILES_INSTALL
  assert(vim.fn.has("nvim-0.12") == 1, "Neovim 0.12 or newer is required")
  assert(vim.v.errmsg == "", vim.v.errmsg)
  plugins(stage)
  if stage == "tools" or stage == "check" then
    treesitter(stage == "check")
    mason(stage == "check")
  end
  assert(vim.v.errmsg == "", vim.v.errmsg)
  vim.cmd("qa!")
end

return M
