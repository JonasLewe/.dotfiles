-- Shared development-tool inventory for plugin configuration and install.lua.
local tooling = {
  lsp_servers = {
    "bashls",
    "helm_ls",
    "jsonls",
    "lua_ls",
    "marksman",
    "pyright",
    "yamlls",
  },

  mason_packages = {
    "bash-language-server",
    "black",
    "debugpy",
    "helm-ls",
    "json-lsp",
    "lua-language-server",
    "marksman",
    "prettier",
    "pyright",
    "ruff",
    "shellcheck",
    "shfmt",
    "stylua",
    "yaml-language-server",
  },

  formatters_by_ft = {
    python = { "black" },
    sh = { "shfmt" },
    bash = { "shfmt" },
    lua = { "stylua" },
    json = { "prettier" },
    yaml = { "prettier" },
    markdown = { "prettier" },
  },

  linters_by_ft = {
    python = { "ruff" },
    sh = { "shellcheck" },
    bash = { "shellcheck" },
  },

  dap_adapters = { "python" },
}

-- These are the two binary targets published by the ghostty-ls registry.
if (jit.os == "OSX" and jit.arch == "arm64") or (jit.os == "Linux" and jit.arch == "x64") then
  table.insert(tooling.mason_packages, "ghostty-ls")
end

return tooling
