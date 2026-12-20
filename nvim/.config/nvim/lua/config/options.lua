-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- Save Neovim's own <C-l> mapping (which clears 0.13 multicursors) before
-- LazyVim replaces it with "go to right window". Restored in keymaps.lua.
vim.g.nvim_default_ctrl_l = vim.fn.maparg("<C-L>", "n", false, true)
