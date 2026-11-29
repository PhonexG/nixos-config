local opt = vim.opt

-- UI & Aesthetics
opt.number = true
opt.relativenumber = true
opt.termguicolors = true
opt.cursorline = true
opt.signcolumn = "yes"
opt.laststatus = 3
opt.showmode = false
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.fillchars = { eob = " " }
opt.winborder = "rounded"
opt.pumheight = 10

-- Editing & Indentation
opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.smartindent = true
opt.wrap = false

-- Search
opt.ignorecase = true
opt.smartcase = true
opt.incsearch = true

-- Splits & Behavior
opt.mouse = "a"
opt.splitright = true
opt.splitbelow = true
opt.undofile = true
opt.swapfile = false
opt.updatetime = 250
opt.timeoutlen = 400
opt.clipboard = "unnamedplus"

-- 4-space indent for Python, C, and C++
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "python", "c", "cpp" },
  callback = function()
    vim.bo.shiftwidth = 4
    vim.bo.tabstop = 4
  end,
})

-- Subtle highlight on yank
vim.api.nvim_create_autocmd("TextYankPost", {
  callback = function()
    vim.hl.on_yank({ timeout = 150 })
  end,
})

-- Keymaps
vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<CR>", { desc = "Clear search highlight" })
-- Switch to alternate file via Tab in Normal mode
vim.keymap.set("n", "<Tab>", "<C-^>", { desc = "Toggle alternate file" })
-- Quick-run code on F5
vim.keymap.set("n", "<F5>", ":w<CR>:!python3 %<CR>", { desc = "Save and run" })
