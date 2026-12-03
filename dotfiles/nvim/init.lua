-- Sensible Neovim defaults (zero external plugins required)
local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.mouse = "a"
opt.clipboard = "unnamedplus"
opt.termguicolors = true

opt.expandtab = true
opt.shiftwidth = 4
opt.tabstop = 4
opt.smartindent = true

opt.ignorecase = true
opt.smartcase = true
opt.hlsearch = true
opt.incsearch = true

opt.scrolloff = 6
opt.sidescrolloff = 6
opt.signcolumn = "yes"
opt.cursorline = true
opt.wrap = false
opt.undofile = true
opt.updatetime = 250
opt.splitright = true
opt.splitbelow = true

-- Apply active Arkyon palette if present
pcall(require, "theme")
