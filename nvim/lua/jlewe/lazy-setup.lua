local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
local stage = vim.env.DOTFILES_INSTALL
local lockfile = vim.fn.stdpath("config") .. "/lazy-lock.json"

if not vim.uv.fs_stat(lazypath) then
  assert(stage ~= "check", "lazy.nvim is missing. Run ./install.sh --update")
  local output = vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable",
    lazypath,
  })
  assert(vim.v.shell_error == 0, "Could not clone lazy.nvim: " .. output)
end

if stage then
  -- Lazy rewrites its lockfile when it installs missing plugins. Always start
  -- each headless phase from the repository's pins, including on a fresh Mac.
  local copy = vim.fn.tempname()
  assert(vim.uv.fs_copyfile(lockfile, copy))
  lockfile = copy
end

vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
  { import = "jlewe.plugins" },
  { import = "jlewe.plugins.optional" },
}, {
  lockfile = lockfile,
  local_spec = not stage,
  install = { missing = not stage or stage == "bootstrap" },
  checker = { enabled = false },
  change_detection = { notify = false },
  -- Keep application-provided runtime files. Ghostty exposes its filetype,
  -- syntax, compiler, and comment settings through an XDG runtime directory.
  performance = { rtp = { reset = false } },
  rocks = { enabled = false },
})
