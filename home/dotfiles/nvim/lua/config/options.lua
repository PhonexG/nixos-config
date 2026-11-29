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
opt.wrap = true
opt.linebreak = true
opt.breakindent = true
opt.showbreak = "↪ "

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
local map = vim.keymap.set

map("n", "<Esc>", "<cmd>nohlsearch<CR>", { desc = "Очистити підсвітку пошуку" })

-- Плавний рух по візуально перенесених рядках (але 5j/5k лишається по реальних рядках)
map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true })
map({ "n", "x" }, "<Down>", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true })
map({ "n", "x" }, "<Up>", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true })

-- Швидке збереження та вихід
map("n", "<leader>w", "<cmd>w<CR>", { desc = "Зберегти файл" })
map("n", "<leader>q", "<cmd>q<CR>", { desc = "Закрити вікно" })
map({ "n", "i" }, "<C-s>", "<Esc><cmd>w<CR>", { desc = "Зберегти файл" })

-- Навігація між сплітами та буферами
map("n", "<C-h>", "<C-w>h", { desc = "Вікно ліворуч" })
map("n", "<C-j>", "<C-w>j", { desc = "Вікно нижче" })
map("n", "<C-k>", "<C-w>k", { desc = "Вікно вище" })
map("n", "<C-l>", "<C-w>l", { desc = "Вікно праворуч" })
map("n", "<Tab>", "<C-^>", { desc = "Попередній файл (alternate)" })
map("n", "[b", "<cmd>bprevious<CR>", { desc = "Попередній буфер" })
map("n", "]b", "<cmd>bnext<CR>", { desc = "Наступний буфер" })
map("n", "<leader>bd", "<cmd>bdelete<CR>", { desc = "Закрити буфер" })

-- Швидке редагування коду
map("v", "<", "<gv", { desc = "Зменшити відступ" })
map("v", ">", ">gv", { desc = "Збільшити відступ" })
map("x", "p", '"_dP', { desc = "Вставити без перезапису буфера обміну" })
map("n", "x", '"_x', { desc = "Видалити символ без копіювання" })
map("n", "<A-j>", "<cmd>m .+1<CR>==", { desc = "Перемістити рядок вниз" })
map("n", "<A-k>", "<cmd>m .-2<CR>==", { desc = "Перемістити рядок вгору" })
map("v", "<A-j>", ":m '>+1<CR>gv=gv", { desc = "Перемістити блок вниз", silent = true })
map("v", "<A-k>", ":m '<-2<CR>gv=gv", { desc = "Перемістити блок вгору", silent = true })
map("n", "J", "mzJ`z", { desc = "Об'єднати рядки без зміщення курсора" })
map("n", "<C-d>", "<C-d>zz", { desc = "Півсторінки вниз (по центру)" })
map("n", "<C-u>", "<C-u>zz", { desc = "Півсторінки вгору (по центру)" })
map("n", "n", "nzzzv", { desc = "Наступний збіг (по центру)" })
map("n", "N", "Nzzzv", { desc = "Попередній збіг (по центру)" })

-- Швидкий запуск поточного файлу на F5 залежно від мови
map("n", "<F5>", function()
  vim.cmd("write")
  local ft = vim.bo.filetype
  local file = vim.fn.shellescape(vim.fn.expand("%:p"))
  local cmds = {
    python = "python3 " .. file,
    c = "gcc -Wall -Wextra " .. file .. " -o /tmp/nvim_run && /tmp/nvim_run",
    cpp = "g++ -Wall -Wextra -std=c++20 " .. file .. " -o /tmp/nvim_run && /tmp/nvim_run",
    sh = "bash " .. file,
    bash = "bash " .. file,
    lua = "lua " .. file,
  }
  local cmd = cmds[ft]
  if cmd then
    vim.cmd("!" .. cmd)
  else
    vim.notify("Немає команди запуску для filetype: " .. ft, vim.log.levels.WARN)
  end
end, { desc = "Зберегти та запустити" })
