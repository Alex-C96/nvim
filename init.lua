-- ~/.config/nvim/init.lua  — Neovim 0.8, no plugins

vim.g.mapleader = " "

-- UI/behavior niceties
vim.o.completeopt = "menu,menuone,noselect"
vim.o.updatetime  = 250

-- Diagnostic visuals (inline text + signs + underline)
vim.diagnostic.config({
  virtual_text = { spacing = 2, prefix = "●" },
  signs = true,
  underline = true,
  update_in_insert = false,
  severity_sort = true,
})

-- Simple signs (works on stock terminals)
local signs = { Error = "E", Warn = "W", Hint = "H", Info = "I" }
for type, icon in pairs(signs) do
  local hl = "DiagnosticSign" .. type
  vim.fn.sign_define(hl, { text = icon, texthl = hl, numhl = "" })
end

-- ===== GLOBAL KEYMAPS (buffers, terminals, quickfix) =======================
-- ADD YOUR OWN SHORTCUTS BELOW THIS LINE
-- Tip: copy the pattern used here, keep them short, and group by feature.

-- Buffers: next/prev/list/delete
vim.keymap.set("n", "<leader>bn", ":bnext<CR>",     { silent = true, desc = "Next buffer" })
vim.keymap.set("n", "<leader>bp", ":bprevious<CR>", { silent = true, desc = "Prev buffer" })
vim.keymap.set("n", "<leader>bd", ":bd<CR>",        { silent = true, desc = "Delete buffer" })
vim.keymap.set("n", "<leader>bl", ":ls<CR>",        { silent = true, desc = "List buffers" })

-- Terminals: split/vsplit/tab, and jump to last terminal buffer
vim.keymap.set("n", "<leader>tt", ":split | term<CR>",  { silent = true, desc = "Terminal (split)" })
vim.keymap.set("n", "<leader>tv", ":vsplit | term<CR>", { silent = true, desc = "Terminal (vsplit)" })
vim.keymap.set("n", "<leader>tT", ":tabnew | term<CR>", { silent = true, desc = "Terminal (new tab)" })
vim.keymap.set("n", "<leader>tl", goto_last_terminal,   { desc = "Go to last terminal (or open one)" }) -- jump to last terminal buffer

-- Jump to most recently used terminal buffer (if any)
local function goto_last_terminal()
  local last = nil
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "terminal" then
      last = buf -- ends up with the highest-numbered loaded terminal buffer
    end
  end
  if last then
    vim.cmd("buffer " .. last)
  else
    vim.cmd("split | term")
  end
end
vim.keymap.set("n", "<leader>tl", goto_last_terminal, { desc = "Go to last terminal (or open one)" })

-- Terminal-mode quality-of-life: <Esc> to Normal, window moves
vim.keymap.set("t", "<Esc>", [[<C-\><C-n>]], { desc = "Terminal → Normal mode" })
vim.keymap.set("t", "<C-h>", [[<C-\><C-n><C-w>h]], { silent = true })
vim.keymap.set("t", "<C-j>", [[<C-\><C-n><C-w>j]], { silent = true })
vim.keymap.set("t", "<C-k>", [[<C-\><C-n><C-w>k]], { silent = true })
vim.keymap.set("t", "<C-l>", [[<C-\><C-n><C-w>l]], { silent = true })

-- Quickfix/Location list as your "Problems" panel
vim.keymap.set("n", "<leader>co", ":copen<CR>",  { silent = true, desc = "Open quickfix" })
vim.keymap.set("n", "<leader>cc", ":cclose<CR>", { silent = true, desc = "Close quickfix" })
vim.keymap.set("n", "<leader>lo", ":lopen<CR>",  { silent = true, desc = "Open location list" })
vim.keymap.set("n", "<leader>lc", ":lclose<CR>", { silent = true, desc = "Close location list" })

-- ===== END GLOBAL KEYMAPS ===================================================

-- Find project root by walking up for go.work, go.mod or .git
local function find_root(start_dir)
  local dir = start_dir or vim.fn.expand("%:p:h")
  local sep = package.config:sub(1,1)
  local function join(a,b) return a .. sep .. b end
  while dir and dir ~= "" and dir ~= sep do
    if vim.fn.filereadable(join(dir, "go.work")) == 1
      or vim.fn.filereadable(join(dir, "go.mod")) == 1
      or vim.fn.isdirectory(join(dir, ".git")) == 1
    then
      return dir
    end
    dir = vim.fn.fnamemodify(dir, ":h")
  end
  return vim.fn.getcwd()
end

-- Buffer-local LSP keymaps + format-on-save
local function on_attach(client, bufnr)
  local function map(mode, lhs, rhs, desc)
    vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, silent = true, desc = desc })
  end

  -- LSP essentials
  map("n", "gd", vim.lsp.buf.definition,          "Go to definition")
  map("n", "gr", vim.lsp.buf.references,          "References")
  map("n", "K",  vim.lsp.buf.hover,               "Hover docs")
  map("n", "<leader>rn", vim.lsp.buf.rename,      "Rename symbol")
  map("n", "<leader>ca", vim.lsp.buf.code_action, "Code action")

  -- Diagnostics navigation
  map("n", "]d", vim.diagnostic.goto_next,        "Next diagnostic")
  map("n", "[d", vim.diagnostic.goto_prev,        "Prev diagnostic")
  map("n", "<leader>e", function()
    vim.diagnostic.open_float(nil, { border = "rounded" })
  end, "Line diagnostics")

  -- Lists
  map("n", "<leader>dl", function() vim.diagnostic.setloclist({ open = true }) end,
      "Buffer diagnostics → Location List")
  map("n", "<leader>dQ", function() vim.diagnostic.setqflist({ open = true }) end,
      "Workspace diagnostics → Quickfix")

  -- Format on save (handle 0.8 API differences)
  vim.api.nvim_create_autocmd("BufWritePre", {
    buffer = bufnr,
    callback = function()
      if vim.lsp.buf.format then
        vim.lsp.buf.format({ async = false })
      elseif vim.lsp.buf.formatting_sync then
        vim.lsp.buf.formatting_sync(nil, 2000)
      elseif vim.lsp.buf.formatting then
        vim.lsp.buf.formatting()
      end
    end,
  })
end

-- Start gopls for Go files (no lspconfig needed)
vim.api.nvim_create_autocmd("FileType", {
  pattern = "go",
  callback = function(args)
    -- If already active for this buffer, don't start another
    for _, client in pairs(vim.lsp.get_active_clients({ bufnr = args.buf })) do
      if client.name == "gopls" then return end
    end

    vim.lsp.start({
      name = "gopls",
      cmd = { "gopls" },
      root_dir = find_root(),
      on_attach = on_attach,
      settings = {
        gopls = {
          -- Enable stricter formatting (optional)
          gofumpt = true,
          -- Checks (staticcheck runs many linters)
          staticcheck = true,
          analyses = { unusedparams = true, unreachable = true },
          -- Inlay hints are supported by gopls, but Neovim 0.8 can't render them without a plugin.
          -- You still get full diagnostics, code actions, etc.
        },
      },
    })

    -- Built-in completion trigger (omnifunc). Use <C-x><C-o> to complete.
    vim.bo[args.buf].omnifunc = "v:lua.vim.lsp.omnifunc"
  end,
})

