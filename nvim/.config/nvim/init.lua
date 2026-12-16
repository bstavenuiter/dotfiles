require("config.lazy")

-- You can also add relative line numbers, for help with jumping.
--  Experiment for yourself to see if you like it!
-- vim.opt.relativenumber = true

-- Enable mouse mode, can be useful for resizing splits for example!
vim.opt.mouse = "a"

-- Don't show the mode, since it's already in status line
vim.opt.showmode = false

-- Sync clipboard between OS and Neovim.
--  Remove this option if you want your OS clipboard to remain independent.
--  See `:help 'clipboard'`
vim.opt.clipboard = "unnamedplus"

-- Enable break indent
vim.opt.breakindent = true

-- when creating newlines respect the file indent
vim.opt.autoindent = true

-- Save undo history
vim.opt.undofile = true

-- Case-insensitive searching UNLESS \C or capital in search
vim.opt.ignorecase = true
vim.opt.smartcase = true

-- Keep signcolumn on by default
vim.opt.signcolumn = "yes"

-- Decrease update time
vim.opt.updatetime = 250
vim.opt.timeoutlen = 300

-- Configure how new splits should be opened
vim.opt.splitright = true
vim.opt.splitbelow = true

-- Sets how neovim will display certain whitespace in the editor.
--  See `:help 'list'`
--  and `:help 'listchars'`
vim.opt.list = false
vim.opt.listchars = { tab = "» ", trail = "·", nbsp = "␣" }

-- Preview substitutions live, as you type!
vim.opt.inccommand = "split"

-- Show which line your cursor is on
vim.opt.cursorline = true

-- [[ Basic Keymaps ]]
--  See `:help vim.keymap.set()`

-- Set highlight on search, but clear on pressing <Esc> in normal mode
vim.opt.hlsearch = true
vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<CR>")

-- set relative lines
vim.opt.relativenumber = true
-- Make line numbers default
vim.opt.number = true
vim.opt.splitright = true
vim.opt.sidescrolloff = 8
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.opt.softtabstop = 4
vim.opt.swapfile = false
vim.opt.expandtab = true

-- Copying
vim.keymap.set('n', '<leader>yp', function() vim.fn.setreg('+', vim.fn.expand('%:p:.')) end, {desc = 'Copy file path' })
vim.keymap.set('n', '<leader>ya', function() vim.fn.setreg('+', vim.fn.expand('%:p')) end, {desc = 'Copy absolute file path' })
vim.keymap.set('n', '<leader>yd', function() vim.fn.setreg('+', vim.fn.expand('%:h')) end, {desc = 'Copy directory path' })
vim.keymap.set('n', '<leader>yf', function() vim.fn.setreg('+', vim.fn.expand('%:t:r')) end, {desc = 'Copy file name' })
--
-- Minimal number of screen lines to keep above and below the cursor.
vim.opt.scrolloff = 10
--
-- Stay in indent mode
vim.keymap.set("v", "<", "<gv")
vim.keymap.set("v", ">", ">gv")

-- Move text up and down
vim.keymap.set("x", "<C-j>", ":m '>+1<cr>gv=gv", { desc = "Move selected text down"})
vim.keymap.set("x", "<C-k>", ":m '<-2<cr>gv=gv", { desc = "Move selected text up"})

-- quick keys to move to another window the vim way
vim.keymap.set({"n","t"}, "<C-h>", function() require("rex-navigator").navigate("left") end, { desc = "Move focus to the left window" })
vim.keymap.set("t", "<C-l>", function() require("rex-navigator").navigate("right") end, { desc = "Move focus to the right window" })
vim.keymap.set("n", "<C-l>", function()
    local multicursor = vim.api.nvim_create_namespace("nvim.multicursor")
    if #vim.api.nvim_buf_get_extmarks(0, multicursor, 0, -1, { limit = 1 }) > 0 then
        vim.api.nvim_buf_clear_namespace(0, multicursor, 0, -1)
        vim.cmd("nohlsearch | diffupdate | normal! \12")
        return
    end
    require("rex-navigator").navigate("right")
end, { desc = "Clear multicursors, or move focus to the right window" })
vim.keymap.set({"n","t"}, "<C-j>", function() require("rex-navigator").navigate("down") end, { desc = "Move focus to the lower window" })
vim.keymap.set({"n","t"}, "<C-k>", function() require("rex-navigator").navigate("up") end, { desc = "Move focus to the upper window" })

-- Resize window using <Ctrl> + <Alt> key + h/l
vim.keymap.set({"n", "t"}, "<C-A-h>", "<cmd>vertical resize -5<cr>", { desc = "Decrease window width" })
vim.keymap.set({"n", "t"}, "<C-A-l>", "<cmd>vertical resize +5<cr>", { desc = "Increase window width" })

-- open current file in Browser
vim.keymap.set("n", "<leader>bo", '<cmd>silent !open -a "Helium" "%:p"<CR>')

-- open the current Laravel app URL (APP_URL from .env) in the default browser
vim.keymap.set("n", "<leader>ba", function()
  local env = vim.fs.find(".env", { upward = true, path = vim.fn.expand("%:p:h") })[1]
  if not env then
    vim.notify("No .env found", vim.log.levels.WARN)
    return
  end
  for line in io.lines(env) do
    local url = line:match("^%s*APP_URL%s*=%s*(.+)%s*$")
    if url then
      url = url:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
      vim.system({ "open", url })
      return
    end
  end
  vim.notify("APP_URL not found in .env", vim.log.levels.WARN)
end, { desc = "Open Laravel app URL in browser" })
--
-- search jira
vim.keymap.set("n", "<leader>js", ':JiraSearch ')
vim.keymap.set("n", "<leader>jl", '<cmd>JiraLink<CR>', { desc = "Link Jira ticket under cursor" })
vim.keymap.set("n", "<leader>jL", '<cmd>JiraLinkAll<CR>', { desc = "Link all Jira tickets in buffer" })
vim.keymap.set("x", "<leader>jL", ':JiraLinkAll<CR>', { desc = "Link all Jira tickets in selection" })

-- Highlight when yanking (copying) text
--  Try it with `yap` in normal mode
--  See `:help vim.highlight.on_yank()`
vim.api.nvim_create_autocmd('TextYankPost', {
  desc = 'Highlight when yanking (copying) text',
  group = vim.api.nvim_create_augroup('kickstart-highlight-yank', { clear = true }),
  callback = function()
    vim.highlight.on_yank()
  end,
})

vim.cmd([[
  " Put these in an autocmd group, so that you can revert them with:
  " ":augroup vimStartup | au! | augroup END"
  augroup vimStartup
    au!

    " When editing a file, always jump to the last known cursor position.
    " Don't do it when the position is invalid, when inside an event handler
    " (happens when dropping a file on gvim) and for a commit message (it's
    " likely a different one than last time).
    autocmd BufReadPost *
      \ if line("'\"") >= 1 && line("'\"") <= line("$") && &ft !~# 'commit'
      \ |   exe "normal! g`\""
      \ | endif

  augroup END

  autocmd FileType gitcommit setlocal spell
]])

-- php-tinker
local opts = { noremap = true, silent = true }

-- For NORMAL mode: yanks the line FIRST with `yy`
vim.keymap.set('n', '<leader>til', 'yy<Cmd>lua require("php-tinker").send()<CR>', opts)
-- For VISUAL mode: yanks the selection FIRST with `y`
vim.keymap.set('v', '<leader>til', 'y<Cmd>lua require("php-tinker").send()<CR>', opts)
-- send the entire file to the tinker session window
vim.keymap.set('n', '<leader>tif', function() require("php-tinker").send_file() end, { desc = 'Send File to Tinker' })
-- renew the tinker session window
vim.keymap.set('n', '<leader>tir', function() require("php-tinker").renew_tinker_session() end, { desc = 'Renew the tinker session' })
-- close the session window
vim.keymap.set('n', '<leader>tic', function() require("php-tinker").close_split() end, { desc = 'Close the tinker session' })

vim.cmd.packadd("nvim.undotree")
vim.cmd.packadd("nvim.difftool")

vim.keymap.set('n', '<leader>ll', function()
  vim.o.background = vim.o.background == "dark" and "light" or "dark"
end, { desc = 'Toggle light/dark background' })

-- 0.12 introduced 'fuzzy' to completeopt and a dedicated 'autocomplete' toggle.
vim.opt.completeopt = { "menuone", "noselect", "fuzzy" }

vim.cmd("colorscheme bamboo")
