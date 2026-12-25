local nvim_min_start = vim.uv.hrtime() -- for the dashboard's startup time
-- ==========================================================================
-- 1. Core Options & LazyVim Muscle Memory
-- ==========================================================================
vim.g.mapleader = " "
vim.g.maplocalleader = " "

local opt = vim.opt
opt.number = true
opt.relativenumber = false
opt.signcolumn = "yes"
opt.scrolloff = 4
opt.sidescrolloff = 8
opt.wrap = false
opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.smartindent = true
opt.ignorecase = true
opt.smartcase = true
opt.splitright = true
opt.splitbelow = true
opt.mouse = "a"
opt.clipboard = "unnamedplus"
opt.termguicolors = true
opt.updatetime = 250
opt.undofile = true -- undo history survives closing the file
opt.foldmethod = "indent" -- za toggles the fold where you are (see mapping below)
opt.foldlevel = 99 -- start with nothing folded

local map = vim.keymap.set
map("n", "<leader>ur", "<cmd>nohlsearch<CR>", { desc = "Clear search highlights" })
map("n", "<C-h>", "<C-w>h")
map("n", "<C-j>", "<C-w>j")
map("n", "<C-k>", "<C-w>k")
-- <C-l> left unmapped: it clears multicursors. Use <C-w>l to go right.
-- <S-h> / <S-l>, <leader>1-9, <BS>, <leader>bb, <leader>bo: see "File list" below
map("n", "<leader>bd", "<cmd>bdelete<CR>")
map({ "n", "i", "v" }, "<C-s>", "<Esc><cmd>w<CR>", { desc = "Save file" })

-- Move lines with Alt-j / Alt-k (swaps with the neighbouring line, like LazyVim)
map("n", "<A-j>", "<cmd>execute 'move .+' . v:count1<CR>==", { desc = "Move line down" })
map("n", "<A-k>", "<cmd>execute 'move .-' . (v:count1 + 1)<CR>==", { desc = "Move line up" })
map("i", "<A-j>", "<Esc><cmd>move .+1<CR>==gi", { desc = "Move line down" })
map("i", "<A-k>", "<Esc><cmd>move .-2<CR>==gi", { desc = "Move line up" })
map("v", "<A-j>", ":<C-u>execute \"'<,'>move '>+\" . v:count1<CR>gv=gv", { desc = "Move selection down" })
map("v", "<A-k>", ":<C-u>execute \"'<,'>move '<-\" . (v:count1 + 1)<CR>gv=gv", { desc = "Move selection up" })

-- Push / pull with Alt-Shift-j / Alt-Shift-k: moves the line (or selection) AND
-- everything below it, by adding or removing blank lines above it.
-- Pull only ever removes blank lines, so it can't delete code.
local function push(first, n)
  local blanks = {}
  for i = 1, n do
    blanks[i] = ""
  end
  vim.api.nvim_buf_set_lines(0, first - 1, first - 1, false, blanks)
  return n
end

local function pull(first, n)
  local removed = 0
  while removed < n and first - removed > 1 and vim.fn.getline(first - removed - 1):match("^%s*$") do
    removed = removed + 1
  end
  if removed > 0 then
    vim.api.nvim_buf_set_lines(0, first - 1 - removed, first - 1, false, {})
  end
  return -removed
end

local function shift_normal(fn)
  return function()
    local row, col = unpack(vim.api.nvim_win_get_cursor(0))
    local delta = fn(row, vim.v.count1)
    vim.api.nvim_win_set_cursor(0, { row + delta, col })
  end
end

local function shift_visual(fn)
  return function()
    local n = vim.v.count1
    local s, e = vim.fn.line("v"), vim.fn.line(".")
    if s > e then
      s, e = e, s
    end
    vim.cmd("normal! \27")
    local delta = fn(s, n)
    vim.cmd(("normal! %dGV%dG"):format(s + delta, e + delta))
  end
end

map("n", "<A-J>", shift_normal(push), { desc = "Push line and everything below down" })
map("n", "<A-K>", shift_normal(pull), { desc = "Pull line and everything below up" })
map("x", "<A-J>", shift_visual(push), { desc = "Push selection and everything below down" })
map("x", "<A-K>", shift_visual(pull), { desc = "Pull selection and everything below up" })

-- Side terminal: <C-/> follows what's on screen. Terminal hidden: open it and
-- put you in it. Visible but you're in the code: jump into it. You're in it:
-- hide it and go back to the code. The shell keeps running while hidden.
-- <C-h> in the terminal goes back to the code and leaves it showing.
-- <A-x> leaves terminal mode (to scroll or copy output).
local term = { buf = nil, win = nil, width = nil }
local zoom = { tab = nil } -- see "Zoom" below

-- A terminal shown in a split inherits the code window's line numbers, sign
-- column and scrolloff, which shrink it and make the shell's text shift and
-- get cut off. Reset them every time the terminal is shown.
local function set_term_win_opts(win)
  local wo = vim.wo[win]
  wo.number = false
  wo.relativenumber = false
  wo.signcolumn = "no"
  wo.foldenable = false
  wo.scrolloff = 0
  wo.sidescrolloff = 0
end

local function toggle_term()
  -- While zoomed, <C-/> first un-zooms, then hides the terminal as usual.
  if zoom.tab and vim.api.nvim_tabpage_is_valid(zoom.tab) then
    pcall(vim.cmd, "tabclose " .. vim.api.nvim_tabpage_get_number(zoom.tab))
    zoom.tab = nil
  end
  local visible = term.win and vim.api.nvim_win_is_valid(term.win)
  if visible and vim.api.nvim_get_current_win() ~= term.win then
    vim.api.nvim_set_current_win(term.win)
    vim.cmd("startinsert")
    return
  end
  if visible then
    term.width = vim.api.nvim_win_get_width(term.win) -- reopen at the size you left it
    vim.api.nvim_win_hide(term.win)
    term.win = nil
    return
  end
  vim.cmd("botright vsplit")
  term.win = vim.api.nvim_get_current_win()
  local width = term.width or math.floor(vim.o.columns * 0.5)
  vim.api.nvim_win_set_width(term.win, math.max(20, math.min(width, vim.o.columns - 20)))
  if term.buf and vim.api.nvim_buf_is_valid(term.buf) then
    vim.api.nvim_win_set_buf(term.win, term.buf)
  else
    vim.cmd("terminal")
    term.buf = vim.api.nvim_get_current_buf()
    vim.bo[term.buf].buflisted = false
    -- When the shell exits (e.g. you type `exit`), close the split and forget it.
    vim.api.nvim_create_autocmd("TermClose", {
      buffer = term.buf,
      once = true,
      callback = function(args)
        vim.schedule(function()
          if term.win and vim.api.nvim_win_is_valid(term.win) then
            pcall(vim.api.nvim_win_close, term.win, true)
          end
          if vim.api.nvim_buf_is_valid(args.buf) then
            pcall(vim.api.nvim_buf_delete, args.buf, { force = true })
          end
          term.buf, term.win = nil, nil
        end)
      end,
    })
  end
  set_term_win_opts(term.win)
  vim.cmd("startinsert")
end
map({ "n", "t" }, "<C-/>", toggle_term, { desc = "Toggle side terminal" })
map({ "n", "t" }, "<C-_>", toggle_term, { desc = "Toggle side terminal (terminal fallback)" })
map("t", "<A-x>", [[<C-\><C-n>]], { desc = "Leave terminal mode" })
map("t", "<C-h>", [[<C-\><C-n><C-w>h]], { desc = "Back to the code (terminal stays open)" })

-- Zoom: <A-z> makes the current window (the terminal, or a code split) fill
-- the screen for a moment; <A-z> again puts everything back exactly as it was.
-- Works while typing in the terminal. <leader>wm does the same in normal mode
-- (LazyVim's key). Behind the scenes it's a full-screen tab, so the original
-- layout is never touched; the tab bar is kept hidden.
vim.o.showtabline = 0
local function zoom_toggle()
  local term_mode = vim.fn.mode() == "t"
  if zoom.tab and vim.api.nvim_tabpage_is_valid(zoom.tab) then
    pcall(vim.cmd, "tabclose " .. vim.api.nvim_tabpage_get_number(zoom.tab))
    zoom.tab = nil
  else
    local wins = vim.tbl_filter(function(w)
      return vim.api.nvim_win_get_config(w).relative == ""
    end, vim.api.nvim_tabpage_list_wins(0))
    if #wins < 2 then
      return -- already full screen
    end
    vim.cmd("tab split")
    zoom.tab = vim.api.nvim_get_current_tabpage()
    if vim.bo.buftype == "terminal" then
      set_term_win_opts(vim.api.nvim_get_current_win())
    end
  end
  if term_mode and vim.bo.buftype == "terminal" then
    vim.cmd("startinsert")
  end
end
map({ "n", "t" }, "<A-z>", zoom_toggle, { desc = "Zoom window" })
map("n", "<leader>wm", zoom_toggle, { desc = "Zoom window" })

-- Zen toggle: hide line numbers, sign column and statusline.
local zen = false
map("n", "<leader>uz", function()
  zen = not zen
  vim.o.number = not zen
  vim.o.signcolumn = zen and "no" or "yes"
  vim.o.laststatus = zen and 0 or 2
end, { desc = "Toggle zen mode" })

-- Light mode: <leader>ul switches between pure-black tokyonight and Gruvbox Material light.
vim.g.gruvbox_material_background = "soft" -- the gentlest background
vim.g.gruvbox_material_enable_italic = 0
vim.g.gruvbox_material_disable_italic_comment = 1
local dark_guicursor = vim.o.guicursor
local light_guicursor = "n-v-c-sm:block-Cursor,i-ci-ve:ver25-Cursor,r-cr-o:hor20-Cursor,t:block-TermCursor"
local light = false

-- One place decides what the cursor looks like, every time you switch buffer,
-- window or theme: coloured by the theme in light mode (so it stays visible),
-- your normal cursor in dark mode, and invisible on the start screen and keys sheet.
local function apply_cursor()
  local base = light and light_guicursor or dark_guicursor
  local ft = vim.bo.filetype
  if ft == "mindash" or ft == "minkeys" then
    base = (base ~= "" and (base .. ",") or "") .. "n-v:block-MinDashCursor"
  end
  vim.o.guicursor = base
end
vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "FileType", "ColorScheme" }, {
  group = vim.api.nvim_create_augroup("MinCursor", { clear = true }),
  callback = apply_cursor,
})

map("n", "<leader>ul", function()
  light = not light
  if light then
    vim.o.background = "light"
    vim.cmd.colorscheme("gruvbox-material")
    -- Highlight the current line so you can always find it.
    vim.o.cursorline = true
  else
    vim.o.background = "dark"
    vim.cmd.colorscheme("tokyonight")
    vim.api.nvim_set_hl(0, "DiagnosticSignWarn", { fg = "#565f89" })
    vim.o.cursorline = false
  end
  apply_cursor()
end, { desc = "Toggle light mode" })

-- Sessions: when you quit, your open files, splits and folds are saved for the
-- current folder. Launch with no file and press s on the start screen to bring
-- them back. Anywhere else, s works as normal.
vim.opt.sessionoptions = { "buffers", "curdir", "folds", "tabpages", "winsize" }
local session_dir = vim.fn.stdpath("state") .. "/sessions/"
local function session_file()
  return session_dir .. (vim.fn.getcwd():gsub("[/\\:]", "%%")) .. ".vim"
end
local session_group = vim.api.nvim_create_augroup("MinSession", { clear = true })

local function session_save()
    local has_files = false
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[b].buflisted and vim.bo[b].buftype == "" and vim.api.nvim_buf_get_name(b) ~= "" then
        has_files = true
        break
      end
    end
    if not has_files then
      return -- nothing worth saving; keep the previous session
    end
    -- Don't save the side terminal or the file explorer; they restore badly.
    if term.win and vim.api.nvim_win_is_valid(term.win) then
      pcall(vim.api.nvim_win_hide, term.win)
    end
    if package.loaded["nvim-tree"] then
      pcall(vim.cmd, "NvimTreeClose")
    end
    vim.fn.mkdir(session_dir, "p")
    vim.cmd("mksession! " .. vim.fn.fnameescape(session_file()))
end
vim.api.nvim_create_autocmd("VimLeavePre", { group = session_group, callback = session_save })

-- Projects: every folder with a saved session, most recently used first.
-- p on the start screen or <leader>qS anywhere opens the list; picking one
-- saves the current project, then switches mvim to that folder and restores
-- its session in place. <C-d> in the list forgets a project.
local function session_list()
  local out = {}
  if vim.fn.isdirectory(session_dir) == 0 then
    return out
  end
  for name, kind in vim.fs.dir(session_dir) do
    if kind == "file" and name:match("%.vim$") then
      local path = name:gsub("%.vim$", ""):gsub("%%", "/")
      local stat = vim.uv.fs_stat(session_dir .. name)
      if stat and vim.fn.isdirectory(path) == 1 then
        out[#out + 1] = { path = path, file = session_dir .. name, mtime = stat.mtime.sec }
      end
    end
  end
  table.sort(out, function(a, b)
    return a.mtime > b.mtime
  end)
  return out
end

local function ago(sec)
  local d = os.time() - sec
  if d < 90 then
    return "just now"
  elseif d < 3600 then
    return math.floor(d / 60) .. " min ago"
  elseif d < 86400 then
    return math.floor(d / 3600) .. "h ago"
  elseif d < 2 * 86400 then
    return "yesterday"
  elseif d < 14 * 86400 then
    return math.floor(d / 86400) .. " days ago"
  end
  return os.date("%b %d", sec)
end

local function project_switch(item)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(b) and vim.bo[b].modified and vim.bo[b].buftype == "" then
      vim.notify("Save or discard your changes first (" .. vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t") .. ")", vim.log.levels.WARN)
      return
    end
  end
  session_save()
  if term.win and vim.api.nvim_win_is_valid(term.win) then
    pcall(vim.api.nvim_win_hide, term.win)
    term.win = nil
  end
  pcall(vim.cmd, "silent! only")
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted and vim.bo[b].buftype == "" then
      pcall(vim.api.nvim_buf_delete, b, {})
    end
  end
  vim.cmd("cd " .. vim.fn.fnameescape(item.path))
  vim.cmd("silent! source " .. vim.fn.fnameescape(item.file))
end

local function project_items()
  local items = {}
  for _, sv in ipairs(session_list()) do
    local name = vim.fn.fnamemodify(sv.path, ":t")
    items[#items + 1] = {
      text = ("%-18s %-34s %s"):format(name, vim.fn.fnamemodify(sv.path, ":~"), ago(sv.mtime)),
      path = sv.path,
      file = sv.file,
    }
  end
  return items
end

local function projects_pick()
  local items = project_items()
  if #items == 0 then
    vim.notify("No saved projects yet: quit mvim in a folder with files open to save one")
    return
  end
  local pick = require("mini.pick")
  pick.start({
    source = {
      name = "Projects",
      items = items,
      choose = function(item)
        if item then
          vim.schedule(function()
            project_switch(item)
          end)
        end
      end,
    },
    mappings = {
      forget = {
        char = "<C-d>",
        func = function()
          local m = pick.get_picker_matches()
          local cur = m and m.current
          if cur and cur.file then
            os.remove(cur.file)
            pick.set_picker_items(project_items())
          end
        end,
      },
    },
  })
end
map("n", "<leader>qS", projects_pick, { desc = "Switch project (saved sessions)" })

-- Keys sheet: <leader>? (or ? on the start screen) shows the keys worth
-- remembering. When you add a mapping you want listed, add a line to KEYS.
local KEYS = {
  { "editing", {
    { "<A-j> <A-k>", "move line or selection" },
    { "<A-h> <A-l>", "move item among its neighbours" },
    { "<A-J> <A-K>", "push / pull everything below" },
    { "za", "fold or unfold here" },
    { "ciq  cib  cia", "in quote / bracket / argument" },
    { "Q   <C-l>", "add cursor / clear cursors" },
  } },
  { "code", {
    { "<C-Space>", "complete (insert mode; after obj. = members)" },
    { "<C-k>", "signature on the bottom line (insert)" },
    { "gd   K", "definition / docs" },
    { "grr", "every use of this name" },
    { "<leader>ca", "code action (fixes, imports)" },
    { "<CR> <BS>", "grow / shrink selection" },
    { "<leader>cr", "rename" },
    { "<leader>cv", "extract / inline variable" },
    { "<leader>cw", "wrap in call / unwrap" },
    { "<leader>cs", "split / join list" },
  } },
  { "moving around", {
    { "<S-h> <S-l>", "previous / next file" },
    { "<leader>1-9", "go to file N" },
    { "<BS>", "back to the file you were just in" },
    { "<leader>bb", "edit file list (reorder / close)" },
    { "<leader>bo", "close all other files" },
    { "<leader>ub", "pin buffer list" },
    { "<C-/>", "terminal: open / jump in / hide" },
    { "<C-h>", "terminal -> code (terminal stays)" },
    { "<A-x>", "leave terminal mode" },
    { "<A-z>", "zoom window (terminal or code)" },
    { "]d  <leader>cl", "next problem / lint file" },
  } },
  { "search", {
    { "<leader>sb", "lines in this file" },
    { "<leader>ss  sS", "symbols: this file / project" },
    { "<leader>sg", "text in project" },
    { "<leader><space>  ,", "files / open files" },
    { "<leader>qS", "switch project" },
  } },
  { "view", {
    { "<leader>uz", "zen mode" },
    { "<leader>ul", "light mode" },
  } },
  { "start screen", {
    { "1-5", "open recent file" },
    { "s", "restore session" },
    { "p", "projects" },
  } },
}
local sheet = { win = nil }
local sheet_ns = vim.api.nvim_create_namespace("min_keys_sheet")

local function sheet_close()
  local w = sheet.win
  sheet.win = nil
  if w and vim.api.nvim_win_is_valid(w) then
    pcall(vim.api.nvim_win_close, w, true)
  end
  apply_cursor()
end

local function sheet_toggle()
  if sheet.win and vim.api.nvim_win_is_valid(sheet.win) then
    return sheet_close()
  end
  local L = {}
  local function add(text, hls)
    L[#L + 1] = { text = text or "", hls = hls or {} }
  end
  add()
  for gi, g in ipairs(KEYS) do
    add("   " .. g[1], { { 3, 3 + #g[1], "MinDashDim" } })
    for _, k in ipairs(g[2]) do
      local key = "   " .. k[1]
      local pad = string.rep(" ", math.max(2, 18 - vim.fn.strdisplaywidth(key)))
      add(key .. pad .. k[2], { { 3, #key, "MinDashKey" }, { #key + #pad, #key + #pad + #k[2], "MinDashFile" } })
    end
    if gi < #KEYS then
      add()
    end
  end
  add()
  local width = 0
  for _, l in ipairs(L) do
    width = math.max(width, vim.fn.strdisplaywidth(l.text))
  end
  width = width + 3
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "minkeys"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.tbl_map(function(l)
    return l.text
  end, L))
  vim.bo[buf].modifiable = false
  for i, l in ipairs(L) do
    for _, h in ipairs(l.hls) do
      vim.api.nvim_buf_set_extmark(buf, sheet_ns, i - 1, h[1], { end_col = h[2], hl_group = h[3] })
    end
  end
  local height = math.min(#L, vim.o.lines - 4)
  sheet.win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    style = "minimal",
    border = "rounded",
    title = " keys ",
    title_pos = "center",
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2)),
  })
  vim.wo[sheet.win].winhighlight = "NormalFloat:Normal,FloatBorder:MinDashFoot,FloatTitle:MinDashDim"
  apply_cursor()
  for _, k in ipairs({ "q", "<Esc>", "?" }) do
    vim.keymap.set("n", k, sheet_close, { buffer = buf, nowait = true, silent = true })
  end
  vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = sheet_close })
end
map("n", "<leader>?", sheet_toggle, { desc = "Keys sheet" })

-- Start screen: shown when you launch with no file. A moon (a sun in light mode),
-- the folder, git status, recent files in this folder (1-5 opens one) and
-- s to restore the session when this folder has one. i/a/o start a new file;
-- opening a file any other way replaces it too.
local dash = { buf = nil, ms = nil }
local dash_ns = vim.api.nvim_create_namespace("min_dash")
local DASH_W = 44

local function dash_hl()
  local c = vim.o.background == "light"
      and { m = "#c35e0a", c = "#c35e0a", fg = "#654735", file = "#654735", dim = "#928374", path = "#a89984", key = "#45707a", foot = "#bdae93" }
    or { m = "#c8d3f5", c = "#9aa3c7", fg = "#c0caf5", file = "#a9b1d6", dim = "#565f89", path = "#414868", key = "#7aa2f7", foot = "#3b4261" }
  local set = vim.api.nvim_set_hl
  set(0, "MinDashM", { fg = c.m })
  set(0, "MinDashC", { fg = c.c })
  set(0, "MinDashMC", { fg = c.m, bg = c.c })
  set(0, "MinDashCM", { fg = c.c, bg = c.m })
  set(0, "MinDashText", { fg = c.fg })
  set(0, "MinDashFile", { fg = c.file })
  set(0, "MinDashDim", { fg = c.dim })
  set(0, "MinDashPath", { fg = c.path })
  set(0, "MinDashKey", { fg = c.key })
  set(0, "MinDashFoot", { fg = c.foot })
  set(0, "MinDashCursor", { blend = 100, nocombine = true }) -- invisible cursor
end
dash_hl()

-- How tall one character cell is compared to its width. The terminal reports its
-- size in both cells and pixels, so this follows the font. Falls back to 2.
local function cell_ratio()
  local ok, ratio = pcall(function()
    local ffi = require("ffi")
    pcall(ffi.cdef, [[
      typedef struct { unsigned short row, col, xpixel, ypixel; } min_winsize;
      int ioctl(int, unsigned long, ...);
    ]])
    local size = ffi.new("min_winsize")
    local TIOCGWINSZ = vim.fn.has("mac") == 1 and 0x40087468 or 0x5413
    if ffi.C.ioctl(1, TIOCGWINSZ, size) ~= 0 or size.xpixel == 0 or size.ypixel == 0 then
      return 2
    end
    return (size.ypixel / size.row) / (size.xpixel / size.col)
  end)
  return ok and ratio > 1 and ratio < 4 and ratio or 2
end

-- The moon: a 15 pixel wide disk with three faint craters, drawn two pixel rows
-- per line with half-block characters. Half a cell is rarely exactly square, so
-- the number of rows is adjusted to keep the disk round.
local function dash_moon()
  local n, c = 15, 7
  local h = math.floor(n * 2 / cell_ratio() + 0.5)
  local craters = { { 5, 5, 1.3 }, { 9, 8, 1.6 }, { 6, 10, 0.9 } }
  local function px(x, row)
    local y = (row + 0.5) * n / h - 0.5
    if row >= h or math.sqrt((x - c) ^ 2 + (y - c) ^ 2) > 7.2 then
      return nil
    end
    for _, cr in ipairs(craters) do
      if math.sqrt((x - cr[1]) ^ 2 + (y - cr[2]) ^ 2) <= cr[3] then
        return "c"
      end
    end
    return "m"
  end
  local rows = {}
  for y = 0, h - 1, 2 do
    local cells = {}
    for x = 0, n - 1 do
      cells[#cells + 1] = { px(x, y), px(x, y + 1) }
    end
    rows[#rows + 1] = cells
  end
  return rows
end

local function dash_git(cwd)
  local ok, res = pcall(function()
    return vim.system({ "git", "-C", cwd, "status", "--porcelain", "--branch" }, { text = true }):wait(500)
  end)
  if not ok or not res or res.code ~= 0 then
    return nil
  end
  local lines = vim.split(res.stdout or "", "\n", { trimempty = true })
  local head = (lines[1] or ""):sub(4)
  local branch = head:match("^(.-)%.%.%.") or head:match("^No commits yet on (%S+)") or head:match("^(%S+)") or "?"
  return branch, #lines - 1
end

local function dash_recent(cwd, max)
  local out, seen, prefix = {}, {}, cwd .. "/"
  for _, f in ipairs(vim.v.oldfiles) do
    local p = vim.fn.fnamemodify(f, ":p")
    if p:sub(1, #prefix) == prefix and not seen[p] and vim.fn.filereadable(p) == 1 then
      seen[p] = true
      out[#out + 1] = p
      if #out == max then
        break
      end
    end
  end
  return out
end

local function dash_line(segs)
  local text, hls = "", {}
  for _, sg in ipairs(segs) do
    if sg[2] then
      hls[#hls + 1] = { #text, #text + #sg[1], sg[2] }
    end
    text = text .. sg[1]
  end
  return { text = text, hls = hls }
end

local function dash_centered(segs)
  local w = 0
  for _, sg in ipairs(segs) do
    w = w + vim.fn.strdisplaywidth(sg[1])
  end
  table.insert(segs, 1, { string.rep(" ", math.max(0, math.floor((DASH_W - w) / 2))) })
  return dash_line(segs)
end

local function dash_keyed(name, dir, key)
  local w = 2 + vim.fn.strdisplaywidth(name) + (dir and 2 + vim.fn.strdisplaywidth(dir) or 0)
  if w + #key + 3 > DASH_W then
    dir = nil
    local max = DASH_W - #key - 6
    if vim.fn.strchars(name) > max then
      name = vim.fn.strcharpart(name, 0, max - 1) .. "…"
    end
    w = 2 + vim.fn.strdisplaywidth(name)
  end
  local segs = { { "  " .. name, "MinDashFile" } }
  if dir then
    segs[#segs + 1] = { "  " .. dir, "MinDashPath" }
  end
  segs[#segs + 1] = { string.rep(" ", math.max(1, DASH_W - w - #key - 2)) }
  segs[#segs + 1] = { key, "MinDashKey" }
  return dash_line(segs)
end

local function dash_render()
  if not (dash.buf and vim.api.nvim_buf_is_valid(dash.buf)) then
    return
  end
  local win = vim.fn.bufwinid(dash.buf)
  if win == -1 then
    return
  end
  local cwd = vim.fn.getcwd()
  local L, keys = {}, {}
  local function add(l)
    L[#L + 1] = l or { text = "", hls = {} }
  end

  local pad = string.rep(" ", math.floor((DASH_W - 15) / 2))
  local single = { m = "MinDashM", c = "MinDashC" }
  local mixed = { m = "MinDashMC", c = "MinDashCM" }
  for _, cells in ipairs(dash_moon()) do
    local segs = { { pad } }
    for _, cell in ipairs(cells) do
      local t, b = cell[1], cell[2]
      if not t and not b then
        segs[#segs + 1] = { " " }
      elseif t == b then
        segs[#segs + 1] = { "█", single[t] }
      elseif not b then
        segs[#segs + 1] = { "▀", single[t] }
      elseif not t then
        segs[#segs + 1] = { "▄", single[b] }
      else
        segs[#segs + 1] = { "▀", mixed[t] }
      end
    end
    add(dash_line(segs))
  end

  add()
  add()
  add(dash_centered({ { vim.fn.fnamemodify(cwd, ":~"), "MinDashText" } }))
  local branch, changed = dash_git(cwd)
  if branch then
    add(dash_centered({
      { branch, "MinDashDim" },
      { "  ·  ", "MinDashFoot" },
      { changed == 0 and "clean" or (changed .. " changed"), "MinDashDim" },
    }))
  end

  local recent = dash_recent(cwd, 5)
  if #recent > 0 then
    add()
    add()
    add(dash_line({ { "  recent", "MinDashDim" } }))
    add()
    for i, p in ipairs(recent) do
      local rel = vim.fn.fnamemodify(p, ":.")
      local dir = vim.fn.fnamemodify(rel, ":h")
      add(dash_keyed(vim.fn.fnamemodify(rel, ":t"), dir ~= "." and dir or nil, tostring(i)))
      keys[tostring(i)] = function()
        vim.cmd.edit(vim.fn.fnameescape(p))
      end
    end
  end

  local sfile = session_file()
  if vim.fn.filereadable(sfile) == 1 then
    add()
    add(dash_keyed("restore session", nil, "s"))
    keys.s = function()
      vim.cmd("silent! source " .. vim.fn.fnameescape(sfile))
    end
  end
  if #session_list() > 0 then
    if vim.fn.filereadable(sfile) == 0 then
      add()
    end
    add(dash_keyed("projects", nil, "p"))
    keys.p = projects_pick
  end

  add()
  add()
  dash.ms = dash.ms or math.floor((vim.uv.hrtime() - nvim_min_start) / 1e6)
  local ok, lazy = pcall(require, "lazy")
  local count = ok and lazy.stats().count or 0
  add(dash_centered({
    { ("%d plugins · %d ms"):format(count, dash.ms), "MinDashFoot" },
    { "   ·   ", "MinDashFoot" },
    { "space ?", "MinDashDim" },
    { " keys", "MinDashFoot" },
  }))

  -- Centre the whole block in the window.
  local ww, wh = vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win)
  local left = string.rep(" ", math.max(0, math.floor((ww - DASH_W) / 2)))
  local top = math.max(0, math.floor((wh - #L) / 2))
  local lines = {}
  for _ = 1, top do
    lines[#lines + 1] = ""
  end
  for _, l in ipairs(L) do
    lines[#lines + 1] = l.text == "" and "" or (left .. l.text)
  end
  vim.bo[dash.buf].modifiable = true
  vim.api.nvim_buf_set_lines(dash.buf, 0, -1, false, lines)
  vim.bo[dash.buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(dash.buf, dash_ns, 0, -1)
  for i, l in ipairs(L) do
    for _, h in ipairs(l.hls) do
      vim.api.nvim_buf_set_extmark(dash.buf, dash_ns, top + i - 1, #left + h[1], { end_col = #left + h[2], hl_group = h[3] })
    end
  end

  for k, fn in pairs(keys) do
    vim.keymap.set("n", k, fn, { buffer = dash.buf, nowait = true, silent = true })
  end
  pcall(vim.api.nvim_win_set_cursor, win, { top + 1, 0 })
end

local function dash_open()
  local old = vim.api.nvim_get_current_buf()
  local buf = vim.api.nvim_create_buf(false, true)
  dash.buf = buf
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "mindash"
  vim.api.nvim_win_set_buf(0, buf)
  if old ~= buf and vim.api.nvim_buf_is_valid(old) then
    pcall(vim.api.nvim_buf_delete, old, {})
  end
  local win = vim.api.nvim_get_current_win()
  for name, value in pairs({
    number = false,
    relativenumber = false,
    signcolumn = "no",
    cursorline = false,
    foldenable = false,
    list = false,
    wrap = false,
    colorcolumn = "",
    statuscolumn = "",
    spell = false,
  }) do
    vim.api.nvim_set_option_value(name, value, { scope = "local", win = win })
  end
  -- No statusline while the dashboard is up.
  dash.laststatus = vim.o.laststatus
  vim.o.laststatus = 0
  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      vim.o.laststatus = dash.laststatus
      dash.buf = nil
    end,
  })
  vim.keymap.set("n", "?", sheet_toggle, { buffer = buf, nowait = true, silent = true })
  -- i / a / o start a fresh file instead of complaining the dashboard is read-only.
  for _, k in ipairs({ "i", "a", "o", "I", "A", "O" }) do
    vim.keymap.set("n", k, function()
      vim.cmd("enew")
      vim.cmd("startinsert")
    end, { buffer = buf, nowait = true, silent = true })
  end
  dash_render()
  apply_cursor()
end

vim.api.nvim_create_autocmd("VimEnter", {
  group = session_group,
  callback = function()
    if vim.fn.argc() > 0 then
      return
    end
    local buf = vim.api.nvim_get_current_buf()
    if vim.api.nvim_buf_get_name(buf) ~= "" or vim.api.nvim_buf_line_count(buf) > 1
      or vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] ~= "" then
      return
    end
    dash_open()
  end,
})
vim.api.nvim_create_autocmd({ "VimResized", "WinResized" }, {
  group = session_group,
  callback = function()
    if dash.buf then
      dash_render()
    end
  end,
})
vim.api.nvim_create_autocmd("ColorScheme", { group = session_group, callback = dash_hl })

-- Smart fold toggle: za opens or closes the fold where you are.
-- On a header line (def/class/if/for ...) it folds the body below it, so the
-- header stays visible. Inside a body it folds the block you're in.
map("n", "za", function()
  local l = vim.fn.line(".")
  local target = l
  if vim.fn.foldclosed(l) == -1 and vim.fn.foldlevel(l + 1) > vim.fn.foldlevel(l) then
    target = l + 1
  end
  if vim.fn.foldlevel(target) == 0 then
    return
  end
  if vim.fn.foldclosed(target) ~= -1 then
    vim.cmd(target .. "foldopen")
  else
    vim.cmd(target .. "foldclose")
  end
end, { desc = "Toggle fold here" })

-- Buffer list: a small popup in the top-right corner that appears for a moment
-- when you switch buffers (<S-h>/<S-l>, picker, gd, ...) and hides itself.
-- It never shows while you're typing. <leader>ub keeps it on screen.
-- File list: one stable order (the order you opened files in) that only
-- changes when you change it. Everything that shows or steps through open
-- files uses this order, so positions stay where your memory expects them.
local buforder = {}
local function buf_ok(b)
  return vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted and vim.bo[b].buftype == ""
    and vim.api.nvim_buf_get_name(b) ~= ""
end
local function order_sync()
  local seen, out = {}, {}
  for _, b in ipairs(buforder) do
    if buf_ok(b) and not seen[b] then
      seen[b] = true
      out[#out + 1] = b
    end
  end
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if buf_ok(b) and not seen[b] then
      seen[b] = true
      out[#out + 1] = b
    end
  end
  buforder = out
  return out
end

local bufbar = { win = nil, buf = nil, pinned = false, timer = vim.uv.new_timer() }
local bufbar_ns = vim.api.nvim_create_namespace("min_bufbar")

local function bufbar_hide()
  bufbar.timer:stop()
  if bufbar.win and vim.api.nvim_win_is_valid(bufbar.win) then
    vim.api.nvim_win_close(bufbar.win, true)
  end
  bufbar.win = nil
end

local function bufbar_show(bufs)
  local cur = vim.api.nvim_get_current_buf()
  local lines, cur_line, width = {}, nil, 0
  for _, b in ipairs(bufs or order_sync()) do
    if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted then
      local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t")
      if name == "" then
        name = "[No Name]"
      end
      local line = " " .. (#lines + 1) .. "  " .. name .. (vim.bo[b].modified and " +" or "") .. " "
      table.insert(lines, line)
      width = math.max(width, vim.fn.strdisplaywidth(line))
      if b == cur then
        cur_line = #lines
      end
    end
  end
  if #lines == 0 then
    return bufbar_hide()
  end
  if not (bufbar.buf and vim.api.nvim_buf_is_valid(bufbar.buf)) then
    bufbar.buf = vim.api.nvim_create_buf(false, true)
  end
  vim.api.nvim_buf_set_lines(bufbar.buf, 0, -1, false, lines)
  vim.api.nvim_buf_clear_namespace(bufbar.buf, bufbar_ns, 0, -1)
  if cur_line then
    vim.api.nvim_buf_set_extmark(bufbar.buf, bufbar_ns, cur_line - 1, 0, { line_hl_group = "PmenuSel" })
  end
  local cfg = {
    relative = "editor",
    anchor = "NE",
    row = 1,
    col = vim.o.columns - 1,
    width = math.min(width, vim.o.columns - 4),
    height = math.min(#lines, math.max(vim.o.lines - 6, 1)),
    style = "minimal",
    border = "rounded",
    focusable = false,
    zindex = 50,
  }
  if bufbar.win and vim.api.nvim_win_is_valid(bufbar.win) then
    vim.api.nvim_win_set_config(bufbar.win, cfg)
  else
    cfg.noautocmd = true
    bufbar.win = vim.api.nvim_open_win(bufbar.buf, false, cfg)
  end
end

local function bufbar_flash()
  bufbar_show()
  if not bufbar.pinned then
    bufbar.timer:stop()
    bufbar.timer:start(1500, 0, vim.schedule_wrap(function()
      if not bufbar.pinned then
        bufbar_hide()
      end
    end))
  end
end

local bufbar_group = vim.api.nvim_create_augroup("MinBufbar", { clear = true })
vim.api.nvim_create_autocmd("BufEnter", {
  group = bufbar_group,
  callback = function(args)
    if vim.bo[args.buf].buflisted and vim.bo[args.buf].buftype == "" then
      vim.schedule(bufbar_flash)
    end
  end,
})
vim.api.nvim_create_autocmd({ "BufAdd", "BufDelete", "BufWritePost", "TextChanged", "VimResized" }, {
  group = bufbar_group,
  callback = function()
    if bufbar.pinned then
      vim.schedule(bufbar_show)
    end
  end,
})
vim.api.nvim_create_autocmd("InsertEnter", {
  group = bufbar_group,
  callback = function()
    if not bufbar.pinned then
      bufbar_hide()
    end
  end,
})
map("n", "<leader>ub", function()
  bufbar.pinned = not bufbar.pinned
  if bufbar.pinned then
    bufbar_show()
  else
    bufbar_hide()
  end
end, { desc = "Pin buffer list" })

-- File list keys (the popup shows the numbers):
--   <S-h> / <S-l>   previous / next file in the list
--   <leader>1-9     go straight to file N
--   <BS>            back to the file you were just in
--   <leader>bo      close all other files (unsaved ones stay)
--   <leader>bb      edit the list: reorder lines with <A-j>/<A-k>, dd closes a
--                   file, Enter opens one, typing a path adds it; q / Esc applies
local function order_go(i)
  local list = order_sync()
  if list[i] then
    vim.api.nvim_set_current_buf(list[i])
  end
end
-- <BS> should return to the file you were in *before* you started stepping,
-- not to the file you stepped past. So only the first step of a run updates
-- "the file you were just in"; a step from a file you only passed through
-- (didn't move the cursor or edit) keeps it.
local stepping = { buf = nil, tick = nil, pos = nil }
local function order_step(dir)
  local list = order_sync()
  if #list == 0 then
    return
  end
  local cur, idx = vim.api.nvim_get_current_buf(), nil
  for i, b in ipairs(list) do
    if b == cur then
      idx = i
    end
  end
  local passing = stepping.buf == cur and stepping.tick == vim.b[cur].changedtick
    and vim.deep_equal(stepping.pos, vim.api.nvim_win_get_cursor(0))
  idx = idx or (dir > 0 and 0 or 1) -- from a non-file window: <S-l> -> first, <S-h> -> last
  local target = list[(idx - 1 + dir) % #list + 1]
  if passing then
    vim.cmd("keepalt buffer " .. target)
  else
    vim.api.nvim_set_current_buf(target)
  end
  stepping.buf, stepping.tick, stepping.pos = target, vim.b[target].changedtick, vim.api.nvim_win_get_cursor(0)
end
map("n", "<S-h>", function()
  order_step(-1)
end, { desc = "Previous file in list" })
map("n", "<S-l>", function()
  order_step(1)
end, { desc = "Next file in list" })
for i = 1, 9 do
  map("n", "<leader>" .. i, function()
    order_go(i)
  end, { desc = "Go to file " .. i })
end
map("n", "<BS>", function()
  local alt = vim.fn.bufnr("#")
  if alt > 0 and buf_ok(alt) then
    vim.api.nvim_set_current_buf(alt)
  end
end, { desc = "Back to the file you were just in" })

map("n", "<leader>bo", function()
  local cur, kept = vim.api.nvim_get_current_buf(), 0
  for _, b in ipairs(order_sync()) do
    if b ~= cur then
      if vim.bo[b].modified then
        kept = kept + 1
      else
        pcall(vim.cmd, "bdelete " .. b)
      end
    end
  end
  if kept > 0 then
    vim.notify(kept .. " unsaved file(s) left open", vim.log.levels.WARN)
  end
end, { desc = "Close other files" })

map("n", "<leader>bb", function()
  local list = order_sync()
  local by_path, lines = {}, {}
  for _, b in ipairs(list) do
    local p = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":~:.")
    by_path[p] = b
    lines[#lines + 1] = p
  end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  local footer = " <A-j>/<A-k> move · dd close · Enter open "
  local width = vim.fn.strdisplaywidth(footer) + 2
  for _, l in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(l) + 8)
  end
  width = math.min(width, vim.o.columns - 4)
  local height = math.min(math.max(#lines, 1), vim.o.lines - 6)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    style = "minimal",
    border = "rounded",
    title = " files ",
    title_pos = "center",
    footer = footer,
    footer_pos = "center",
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2)),
  })
  vim.wo[win].number = true -- line numbers = positions, same as <leader>1-9
  vim.wo[win].winhighlight =
    "NormalFloat:Normal,FloatBorder:MinDashFoot,FloatTitle:MinDashDim,FloatFooter:MinDashFoot,LineNr:MinDashKey"

  local done = false
  local function apply(open_line)
    if done then
      return
    end
    done = true
    local new, seen = {}, {}
    for _, l in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
      local p = vim.trim(l)
      if p ~= "" then
        local b = by_path[p]
        if not b and vim.fn.filereadable(vim.fn.expand(p)) == 1 then
          b = vim.fn.bufadd(vim.fn.expand(p))
          vim.bo[b].buflisted = true
        end
        if b and not seen[b] then
          seen[b] = true
          new[#new + 1] = b
        end
      end
    end
    if vim.api.nvim_win_is_valid(win) then
      pcall(vim.api.nvim_win_close, win, true)
    end
    local kept = 0
    for _, b in ipairs(list) do
      if not seen[b] and vim.api.nvim_buf_is_valid(b) then
        if vim.bo[b].modified then
          kept = kept + 1
          new[#new + 1] = b
        else
          pcall(vim.cmd, "bdelete " .. b)
        end
      end
    end
    buforder = new
    if kept > 0 then
      vim.notify(kept .. " unsaved file(s) kept open", vim.log.levels.WARN)
    end
    if open_line then
      local target = by_path[open_line] or vim.fn.bufnr(vim.fn.expand(open_line))
      if target and target > 0 and vim.api.nvim_buf_is_valid(target) then
        vim.api.nvim_set_current_buf(target)
      end
    end
  end
  for _, k in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", k, function()
      apply(nil)
    end, { buffer = buf, nowait = true, silent = true })
  end
  vim.keymap.set("n", "<CR>", function()
    apply(vim.trim(vim.api.nvim_get_current_line()))
  end, { buffer = buf, nowait = true, silent = true })
  vim.api.nvim_create_autocmd("WinLeave", {
    buffer = buf,
    once = true,
    callback = function()
      apply(nil)
    end,
  })
end, { desc = "Edit file list" })

-- ==========================================================================
-- 2. Bootstrap lazy.nvim
-- ==========================================================================
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
	vim.fn.system({
		"git",
		"clone",
		"--filter=blob:none",
		"https://github.com/folke/lazy.nvim.git",
		"--branch=stable",
		lazypath,
	})
end
vim.opt.rtp:prepend(lazypath)

-- ==========================================================================
-- 3. Minimal Plugins (No Autocomplete)
-- ==========================================================================
require("lazy").setup({
	-- Pure Black TokyoNight Theme
	{
		"folke/tokyonight.nvim",
		priority = 1000,
		opts = {
			style = "night",
			on_colors = function(c)
				c.bg = "#000000"
				c.bg_dark = "#000000"
				c.bg_sidebar = "#000000"
				c.bg_float = "#0a0a0a"
				c.bg_statusline = "#0a0a0a"
			end,
		},
		config = function(_, opts)
			require("tokyonight").setup(opts)
			vim.cmd.colorscheme("tokyonight")
			vim.api.nvim_set_hl(0, "DiagnosticSignWarn", { fg = "#565f89" })
		end,
	},

	-- Light theme for <leader>ul (loads only when you switch to light mode)
	{
		"sainnhe/gruvbox-material",
		lazy = true,
	},

	-- Accurate Syntax Highlighting
	-- Uses the "main" branch: the old "master" branch only supports Neovim 0.11
	-- and crashes on newer versions (e.g. in markdown code blocks).
	{
		"nvim-treesitter/nvim-treesitter",
		branch = "main",
		lazy = false, -- main branch doesn't support lazy-loading
		build = ":TSUpdate",
		config = function()
			local langs = { "c", "cpp", "python", "lua", "bash", "rust", "markdown", "markdown_inline" }
			local ts = require("nvim-treesitter")
			if not ts.install then
				vim.notify(
					"nvim-treesitter is still the old master version. Run :Lazy update nvim-treesitter and restart.",
					vim.log.levels.WARN
				)
				return
			end
			ts.install(langs)
			local indent_langs = {}
			for _, l in ipairs(langs) do
				indent_langs[l] = true
			end
			vim.api.nvim_create_autocmd("FileType", {
				group = vim.api.nvim_create_augroup("MinTreesitter", { clear = true }),
				callback = function(args)
					-- Highlight any filetype that has a parser installed.
					if not pcall(vim.treesitter.start, args.buf) then
						return
					end
					local lang = vim.treesitter.language.get_lang(vim.bo[args.buf].filetype)
					if indent_langs[lang] then
						vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
					end
				end,
			})
		end,
	},

	-- LSP for C & Python (Diagnostics + Go-to-Definition only, NO autocomplete)
	{
		"williamboman/mason.nvim",
		opts = {},
	},
	{
		"williamboman/mason-lspconfig.nvim",
		dependencies = { "williamboman/mason.nvim", "neovim/nvim-lspconfig" },
		opts = {
			ensure_installed = { "clangd", "pyright", "ruff", "rust_analyzer" },
		},
	},

	-- Classic Sidebar File Explorer (<Space>e to toggle)
	{
		"nvim-tree/nvim-tree.lua",
		keys = {
			{ "<leader>e", "<cmd>NvimTreeToggle<CR>", desc = "Toggle file explorer" },
		},
		opts = {
			view = { width = 30 },
			renderer = {
				icons = {
					show = { file = false, folder = false, folder_arrow = true, git = false },
				},
			},
			filters = { dotfiles = false },
		},
	},

	-- Instant Fuzzy Finder (<Space><Space> / <Space>ff)
	{
		"echasnovski/mini.pick",
		opts = {},
		keys = {
			{ "<leader><space>", "<cmd>Pick files<CR>", desc = "Find files" },
			{ "<leader>ff", "<cmd>Pick files<CR>", desc = "Find files" },
			{ "<leader>,", "<cmd>Pick buffers<CR>", desc = "Switch buffer" },
			{ "<leader>sg", "<cmd>Pick grep_live<CR>", desc = "Live grep" },
		},
	},
	-- Extra pickers for mini.pick: search this file's lines, and symbols
	{
		"echasnovski/mini.extra",
		dependencies = { "echasnovski/mini.pick" },
		opts = {},
		keys = {
			{
				"<leader>sb",
				function()
					require("mini.extra").pickers.buf_lines({ scope = "current" })
				end,
				desc = "Search this file",
			},
			{
				"<leader>ss",
				function()
					require("mini.extra").pickers.lsp({ scope = "document_symbol" })
				end,
				desc = "Symbols in this file",
			},
			{
				"<leader>sS",
				function()
					local extra = require("mini.extra")
					-- Live version searches as you type; older mini.extra only has the plain one
					if not pcall(extra.pickers.lsp, { scope = "workspace_symbol_live" }) then
						extra.pickers.lsp({ scope = "workspace_symbol" })
					end
				end,
				desc = "Symbols in project",
			},
		},
	},
	-- Auto-close brackets, braces, and quotes
	{
		"echasnovski/mini.pairs",
		event = "InsertEnter",
		opts = {},
	},
	-- Extra text objects, same as LazyVim: ciq (any quote), cib (any bracket),
	-- cia (argument), cif (function call), cinq (next quote)
	{
		"echasnovski/mini.ai",
		event = "VeryLazy",
		opts = {
			-- Leave an / in to Neovim's built-in structure selection (used by <CR> / <BS>)
			mappings = { around_next = "", inside_next = "" },
		},
	},
	-- Markdown rendering (headings, lists, code blocks, tables) in normal mode;
	-- switches back to raw text in insert mode so editing stays plain.
	{
		"MeanderingProgrammer/render-markdown.nvim",
		ft = { "markdown" },
		dependencies = { "nvim-treesitter/nvim-treesitter" },
		opts = {},
	},
	-- Lightweight Auto-Formatting (on save + <Space>cf)
	{
		"stevearc/conform.nvim",
		event = "BufWritePre",
		keys = {
			{
				"<leader>cf",
				function()
					require("conform").format({ async = true, lsp_format = "fallback" })
				end,
				desc = "Format buffer",
			},
		},
		opts = {
			formatters_by_ft = {
				python = { "ruff_format" },
				rust = { "rustfmt", lsp_format = "fallback" },
				c = { "clang-format", lsp_format = "fallback" },
				cpp = { "clang-format", lsp_format = "fallback" },
			},
			-- Formats silently when you hit <C-s>
			-- (Delete these 4 lines if you only want manual formatting with <Space>cf)
			format_on_save = {
				timeout_ms = 500,
				lsp_format = "fallback",
			},
		},
	},
})

-- ==========================================================================
-- 4. Quiet-Until-Save Diagnostics (Errors = Underline, Warnings = Dim Dot)
-- ==========================================================================
vim.diagnostic.config({
	severity_sort = true,
	virtual_text = false,
	update_in_insert = false,
	underline = { severity = vim.diagnostic.severity.ERROR },
	signs = {
		text = {
			[vim.diagnostic.severity.ERROR] = "✘",
			[vim.diagnostic.severity.WARN] = "•",
			[vim.diagnostic.severity.INFO] = "",
			[vim.diagnostic.severity.HINT] = "",
		},
	},
})

local quiet_diag = vim.api.nvim_create_augroup("QuietDiagnostics", { clear = true })

-- Mute diagnostics the moment you start typing
vim.api.nvim_create_autocmd("InsertEnter", {
	group = quiet_diag,
	callback = function(args)
		vim.diagnostic.enable(false, { bufnr = args.buf })
	end,
})

-- Unmute diagnostics when you save
vim.api.nvim_create_autocmd("BufWritePost", {
	group = quiet_diag,
	callback = function(args)
		vim.diagnostic.enable(true, { bufnr = args.buf })
	end,
})

-- Show error/warning automatically when resting cursor on the line
vim.api.nvim_create_autocmd("CursorHold", {
	group = quiet_diag,
	callback = function()
		vim.diagnostic.open_float(nil, { focus = false, scope = "line" })
	end,
})

-- Diagnostic & LSP Keybinds
map("n", "<leader>d", vim.diagnostic.open_float, { desc = "Peek error/warning" })
map("n", "[d", function()
	vim.diagnostic.jump({ count = -1 })
end, { desc = "Prev diagnostic" })
map("n", "]d", function()
	vim.diagnostic.jump({ count = 1 })
end, { desc = "Next diagnostic" })
map("n", "<leader>xx", vim.diagnostic.setqflist, { desc = "All diagnostics list" })
map("n", "<leader>xq", "<cmd>cclose<CR>", { desc = "Close diagnostics list" })
map("n", "gd", vim.lsp.buf.definition, { desc = "Go to definition" })
map("n", "K", vim.lsp.buf.hover, { desc = "Hover docs" })
map({ "n", "x" }, "<leader>ca", vim.lsp.buf.code_action, { desc = "Code action" })

-- Lists that ask you to choose (code actions and the like) use the same
-- picker as everything else.
vim.ui.select = function(items, opts, on_choice)
  return require("mini.pick").ui_select(items, opts, on_choice)
end

-- Per language server, once it attaches to a file:
--  * completion only ever runs when you press <C-Space> (never by itself)
--  * ruff only adds lint fixes and import sorting; hover stays pyright's
vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("MinLsp", { clear = true }),
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if not client then
      return
    end
    if client.name == "ruff" then
      client.server_capabilities.hoverProvider = false
    end
    if client:supports_method("textDocument/completion") then
      vim.lsp.completion.enable(true, client.id, args.buf, { autotrigger = false })
    end
  end,
})

-- Pyright: use the project's own virtualenv (.venv, as uv makes, or venv) when
-- there is one, so installed packages are known and complete properly.
vim.lsp.config("pyright", {
  on_init = function(client)
    local root = client.root_dir or vim.fn.getcwd()
    for _, name in ipairs({ ".venv", "venv" }) do
      local py = root .. "/" .. name .. "/bin/python"
      if vim.uv.fs_stat(py) then
        client.settings = vim.tbl_deep_extend("force", client.settings or {}, { python = { pythonPath = py } })
        client:notify("workspace/didChangeConfiguration", { settings = client.settings })
        return
      end
    end
  end,
})

-- Rename the symbol under the cursor (<leader>cr, same as LazyVim).
-- With an LSP it renames everywhere in the project; without one it renames
-- every whole-word match in the current file.
map("n", "<leader>cr", function()
	if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/rename" }) > 0 then
		vim.lsp.buf.rename()
		return
	end
	local word = vim.fn.expand("<cword>")
	if word == "" then
		return
	end
	vim.ui.input({ prompt = "Rename " .. word .. " to: ", default = word }, function(new)
		if not new or new == "" or new == word then
			return
		end
		local view = vim.fn.winsaveview()
		vim.cmd(("keeppatterns %%s/\\V\\<%s\\>/%s/gI"):format(
			vim.fn.escape(word, "/\\"),
			vim.fn.escape(new, "/\\&~")
		))
		vim.fn.winrestview(view)
	end)
end, { desc = "Rename symbol" })

-- Select by code structure: Enter starts a selection on the item under the
-- cursor and grows it each press (name -> attribute chain -> call -> line ->
-- block -> function); Backspace shrinks it back. Uses Neovim's built-in an / in.
-- Enter still works normally in the quickfix list, terminal and other special windows.
map("n", "<CR>", function()
  return vim.bo.buftype == "" and "van" or "<CR>"
end, { expr = true, remap = true, desc = "Select item" })
map("x", "<CR>", "an", { remap = true, desc = "Grow selection" })
map("x", "<BS>", "in", { remap = true, desc = "Shrink selection" })

-- Extract to variable: select an expression, press <leader>cv and name it.
-- The selection becomes the name and `name = <expression>` goes on the line
-- above at the same indent. One u undoes it.
map("x", "<leader>cv", function()
  local s, e = vim.fn.getpos("v"), vim.fn.getpos(".")
  if s[2] > e[2] or (s[2] == e[2] and s[3] > e[3]) then
    s, e = e, s
  end
  local srow, scol, erow = s[2] - 1, s[3] - 1, e[2] - 1
  local eline = vim.fn.getline(e[2])
  local ecol = e[3] - 1 + #vim.fn.matchstr(eline:sub(e[3]), ".")
  if vim.fn.mode() == "V" then
    scol = #vim.fn.getline(s[2]):match("^%s*")
    ecol = #eline
  end
  local text = vim.api.nvim_buf_get_text(0, srow, scol, erow, ecol, {})
  vim.cmd("normal! \27")
  vim.ui.input({ prompt = "Variable name: " }, function(name)
    if not name or name == "" then
      return
    end
    local ft = vim.bo.filetype
    local prefix = ({ lua = "local ", rust = "let ", cpp = "auto ", javascript = "const ", typescript = "const ",
      javascriptreact = "const ", typescriptreact = "const " })[ft] or ""
    local suffix = ({ rust = ";", c = ";", cpp = ";", javascript = ";", typescript = ";",
      javascriptreact = ";", typescriptreact = ";" })[ft] or ""
    local indent = vim.fn.getline(srow + 1):match("^%s*")
    vim.api.nvim_buf_set_text(0, srow, scol, erow, ecol, { name })
    local decl = vim.split(prefix .. name .. " = " .. table.concat(text, "\n") .. suffix, "\n")
    decl[1] = indent .. decl[1]
    vim.api.nvim_buf_set_lines(0, srow, srow, false, decl)
  end)
end, { desc = "Extract to variable" })

-- ---------------------------------------------------------------------------
-- Restructuring. One idea: select with <CR>, move with Alt, change with <leader>c.
-- Each <leader>c key does one thing or its opposite depending on context.
-- ---------------------------------------------------------------------------
-- Things whose items can be moved sideways or split onto lines: arguments,
-- parameters, lists, tuples, dicts, tables, arrays, objects.
local CONTAINERS = {
  argument_list = true, parameters = true, lambda_parameters = true, list = true, tuple = true,
  set = true, dictionary = true, arguments = true, table_constructor = true, parameter_list = true,
  initializer_list = true, array_expression = true, tuple_expression = true,
  field_initializer_list = true, formal_parameters = true, array = true, object = true,
}
local CALLS = { call = true, function_call = true, call_expression = true }

local function ts_node(row, col)
  local ok, parser = pcall(vim.treesitter.get_parser, 0)
  if not ok or not parser then
    return nil
  end
  parser:parse(true)
  return vim.treesitter.get_node({ bufnr = 0, pos = { row, col } })
end

local function ts_items(node)
  local out = {}
  for child in node:iter_children() do
    if child:named() and not child:type():find("comment") then
      out[#out + 1] = child
    end
  end
  return out
end

-- Current visual selection as 0-based rows/cols, end column exclusive.
local function visual_range()
  local s, e = vim.fn.getpos("v"), vim.fn.getpos(".")
  if s[2] > e[2] or (s[2] == e[2] and s[3] > e[3]) then
    s, e = e, s
  end
  local eline = vim.fn.getline(e[2])
  local srow, scol, erow = s[2] - 1, s[3] - 1, e[2] - 1
  local ecol = e[3] - 1 + #vim.fn.matchstr(eline:sub(e[3]), ".")
  if vim.fn.mode() == "V" then
    scol = #vim.fn.getline(s[2]):match("^%s*")
    ecol = #eline
  end
  return srow, scol, erow, ecol
end

-- <A-h> / <A-l>: move the item under the cursor (or the selected item) left or
-- right among its neighbours, e.g. reorder arguments or list entries.
-- Does nothing when the item has no neighbours, so it can't mangle code.
local function move_item(dir)
  local visual = vim.fn.mode():match("^[vV]") ~= nil
  local srow, scol, erow, ecol
  if visual then
    srow, scol, erow, ecol = visual_range()
  else
    local c = vim.api.nvim_win_get_cursor(0)
    srow, scol, erow, ecol = c[1] - 1, c[2], c[1] - 1, c[2] + 1
  end
  local node = ts_node(srow, scol)
  while node do
    local parent = node:parent()
    if parent and CONTAINERS[parent:type()] and node:named() then
      local a, b, c2, d = node:range()
      if (a < srow or (a == srow and b <= scol)) and (c2 > erow or (c2 == erow and d >= ecol)) then
        break
      end
    end
    node = parent
  end
  if not node then
    return
  end
  local list, idx = ts_items(node:parent()), nil
  for i, it in ipairs(list) do
    if it:id() == node:id() then
      idx = i
    end
  end
  local other = idx and list[idx + dir]
  if not other then
    return
  end
  local first, second = node, other
  if dir < 0 then
    first, second = other, node
  end
  local a1, b1, c1, d1 = first:range()
  local a2, b2, c2, d2 = second:range()
  local t1 = vim.api.nvim_buf_get_text(0, a1, b1, c1, d1, {})
  local t2 = vim.api.nvim_buf_get_text(0, a2, b2, c2, d2, {})
  local moved = dir > 0 and t1 or t2
  -- An extmark follows the moved item through both edits.
  local ns = vim.api.nvim_create_namespace("min_move_item")
  local at = dir > 0 and { a2, b2 } or { a1, b1 }
  local mark = vim.api.nvim_buf_set_extmark(0, ns, at[1], at[2], { right_gravity = false })
  vim.api.nvim_buf_set_text(0, a2, b2, c2, d2, t1)
  vim.api.nvim_buf_set_text(0, a1, b1, c1, d1, t2)
  local pos = vim.api.nvim_buf_get_extmark_by_id(0, ns, mark, {})
  vim.api.nvim_buf_del_extmark(0, ns, mark)
  if visual then
    local er = pos[1] + #moved - 1
    local ec = (#moved == 1 and pos[2] or 0) + #moved[#moved] - 1
    vim.cmd("normal! \27")
    vim.api.nvim_win_set_cursor(0, { pos[1] + 1, pos[2] })
    vim.cmd("normal! v")
    vim.api.nvim_win_set_cursor(0, { er + 1, math.max(ec, 0) })
  else
    vim.api.nvim_win_set_cursor(0, { pos[1] + 1, pos[2] })
  end
end
map({ "n", "x" }, "<A-h>", function()
  move_item(-1)
end, { desc = "Move item left" })
map({ "n", "x" }, "<A-l>", function()
  move_item(1)
end, { desc = "Move item right" })

-- <leader>cv on a variable's name in a one-line `name = value` assignment:
-- inline it, i.e. put the value back where the variable is used and delete
-- the assignment. (With a selection, <leader>cv extracts instead; see above.)
map("n", "<leader>cv", function()
  local word = vim.fn.expand("<cword>")
  local lnum = vim.fn.line(".")
  local line = vim.fn.getline(lnum)
  local indent = line:match("^%s*")
  local rest = line:sub(#indent + 1)
  for _, kw in ipairs({ "local ", "let mut ", "let ", "const ", "auto " }) do
    if rest:sub(1, #kw) == kw then
      rest = rest:sub(#kw + 1)
      break
    end
  end
  local ann, value
  if word ~= "" and rest:sub(1, #word) == word then
    ann, value = rest:sub(#word + 1):match("^([^=]*)=([^=].*)$")
  end
  if not value or not (ann:match("^%s*$") or ann:match("^%s*:")) then
    vim.notify("Put the cursor on the name in a one-line `name = value` assignment", vim.log.levels.WARN)
    return
  end
  value = value:gsub("^%s+", ""):gsub("[%s;]+$", "")
  local ncol = line:find(word, #indent + 1, true) - 1

  -- The variable's scope ends at the next reassignment, or (no LSP) where the
  -- indentation drops below the assignment's.
  local last = vim.api.nvim_buf_line_count(0)
  local pat = "^%s*" .. vim.pesc(word) .. "%s*:?[^=]*=[^=]"
  for l = lnum + 1, last do
    if vim.fn.getline(l):match(pat) then
      last = l - 1
      break
    end
  end

  local uses = {}
  local client = vim.lsp.get_clients({ bufnr = 0, method = "textDocument/references" })[1]
  if client then
    vim.api.nvim_win_set_cursor(0, { lnum, ncol })
    local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
    params.context = { includeDeclaration = false }
    local res = client:request_sync("textDocument/references", params, 1500, 0)
    if res and not res.err then
      local uri = vim.uri_from_bufnr(0)
      for _, loc in ipairs(res.result or {}) do
        if loc.uri ~= uri then
          vim.notify(word .. " is used in other files; left as is", vim.log.levels.WARN)
          return
        end
        local r = loc.range
        local l = vim.api.nvim_buf_get_lines(0, r.start.line, r.start.line + 1, false)[1]
        local sc = vim.str_byteindex(l, client.offset_encoding, r.start.character, false)
        local ec = vim.str_byteindex(l, client.offset_encoding, r["end"].character, false)
        if r.start.line > lnum - 1 and r.start.line <= last - 1 then
          uses[#uses + 1] = { r.start.line, sc, ec }
        end
      end
    else
      client = nil
    end
  end
  if not client then
    for l = lnum + 1, last do
      local text = vim.fn.getline(l)
      local ind = text:match("^%s*")
      if text:match("%S") and #ind < #indent then
        break
      end
      local init = 1
      while true do
        local a, b = text:find("%f[%w_]" .. vim.pesc(word) .. "%f[^%w_]", init)
        if not a then
          break
        end
        if text:sub(a - 1, a - 1) ~= "." then
          uses[#uses + 1] = { l - 1, a - 1, b }
        end
        init = b + 1
      end
    end
  end
  if #uses == 0 then
    vim.notify("No uses of " .. word .. " found", vim.log.levels.WARN)
    return
  end

  -- Keep the meaning: add brackets unless the value is a single name, call,
  -- literal or bracketed thing.
  local simple = value:match("^[%w_%.]+$") or value:match("^[%w_%.]*%b()$") or value:match("^[%w_%.]*%b[]$")
    or value:match("^%b{}$") or value:match('^"[^"]*"$') or value:match("^'[^']*'$")
  local rep = simple and value or ("(" .. value .. ")")
  table.sort(uses, function(x, y)
    return x[1] > y[1] or (x[1] == y[1] and x[2] > y[2])
  end)
  for _, u in ipairs(uses) do
    vim.api.nvim_buf_set_text(0, u[1], u[2], u[1], u[3], vim.split(rep, "\n"))
  end
  vim.api.nvim_buf_set_lines(0, lnum - 1, lnum, false, {})
  vim.api.nvim_win_set_cursor(0, { math.min(lnum, vim.api.nvim_buf_line_count(0)), 0 })
end, { desc = "Inline variable" })

-- <leader>cw with a selection: wrap it in ( ) and put you in insert mode just
-- before the "(", ready to type a function name (str, len, Path...). Esc keeps
-- plain brackets. Without a selection: unwrap the call or brackets around the
-- cursor, keeping what was inside (str(x) -> x).
map("x", "<leader>cw", function()
  local srow, scol, erow, ecol = visual_range()
  local t = vim.api.nvim_buf_get_text(0, srow, scol, erow, ecol, {})
  vim.cmd("normal! \27")
  t[1] = "(" .. t[1]
  t[#t] = t[#t] .. ")"
  vim.api.nvim_buf_set_text(0, srow, scol, erow, ecol, t)
  vim.api.nvim_win_set_cursor(0, { srow + 1, scol })
  vim.cmd("startinsert")
end, { desc = "Wrap in call" })
map("n", "<leader>cw", function()
  local c = vim.api.nvim_win_get_cursor(0)
  local node = ts_node(c[1] - 1, c[2])
  while node do
    local inner
    if CALLS[node:type()] then
      for child in node:iter_children() do
        if CONTAINERS[child:type()] then
          local list = ts_items(child)
          if #list == 1 then
            inner = list[1]
          end
        end
      end
    elseif node:type() == "parenthesized_expression" then
      local list = ts_items(node)
      if #list == 1 then
        inner = list[1]
      end
    end
    if inner then
      local a, b, c2, d = node:range()
      vim.api.nvim_buf_set_text(0, a, b, c2, d, vim.split(vim.treesitter.get_node_text(inner, 0), "\n"))
      vim.api.nvim_win_set_cursor(0, { a + 1, b })
      return
    end
    node = node:parent()
  end
end, { desc = "Unwrap" })

-- <leader>cs: toggle the call / list / dict / parameters around the cursor
-- between one line and one item per line (trailing comma where the language
-- allows it).
map("n", "<leader>cs", function()
  local c = vim.api.nvim_win_get_cursor(0)
  local node = ts_node(c[1] - 1, c[2])
  while node and not CONTAINERS[node:type()] do
    node = node:parent()
  end
  if not node then
    return
  end
  for child in node:iter_children() do
    if child:type():find("comment") then
      vim.notify("There are comments inside; left as is", vim.log.levels.WARN)
      return
    end
  end
  local list = ts_items(node)
  local whole = vim.treesitter.get_node_text(node, 0)
  local open, close = whole:sub(1, 1), whole:sub(-1)
  if #list == 0 or not open:match("[%(%[{]") then
    return
  end
  local texts = {}
  for i, it in ipairs(list) do
    texts[i] = vim.treesitter.get_node_text(it, 0)
  end
  local a, b, c2, d = node:range()
  local ft = vim.bo.filetype
  local trailing = ft == "python" or ft == "rust" or ft:match("script") ~= nil or node:type() == "table_constructor"
  local new
  if a == c2 then
    local indent = vim.fn.getline(a + 1):match("^%s*")
    local step = vim.bo.expandtab and string.rep(" ", vim.fn.shiftwidth()) or "\t"
    new = { open }
    for i, t in ipairs(texts) do
      new[#new + 1] = indent .. step .. t .. ((i < #texts or trailing) and "," or "")
    end
    new[#new + 1] = indent .. close
  else
    local parts = {}
    for i, t in ipairs(texts) do
      parts[i] = (t:gsub("\n%s*", " "))
    end
    local joined = table.concat(parts, ", ")
    if node:type() == "tuple" and #parts == 1 then
      joined = joined .. ","
    end
    new = { open .. joined .. close }
  end
  vim.api.nvim_buf_set_text(0, a, b, c2, d, new)
  vim.api.nvim_win_set_cursor(0, { a + 1, b })
end, { desc = "Split / join" })
-- Completion, only when you ask: <C-Space> in insert mode. Uses the language
-- server when there is one (falls back to words in the file), matches fuzzily
-- (cfg finds load_config), and shows the highlighted item's docs beside the
-- menu. After a dot (obj.<C-Space>) it lists the object's members.
opt.completeopt = { "menu", "menuone", "noinsert", "popup", "fuzzy" }
local function complete()
  if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/completion" }) > 0 then
    vim.lsp.completion.get()
  else
    vim.api.nvim_feedkeys(vim.keycode("<C-n>"), "n", false)
  end
end
map("i", "<C-Space>", complete, { desc = "Complete" })
map("i", "<C-@>", complete, { desc = "Complete (terminal fallback)" })

-- Signature, quietly: <C-k> in insert mode shows the function's signature on
-- the bottom line (where messages go), with the argument you're on
-- highlighted. It follows you through the arguments and clears itself when
-- you leave the call's brackets or insert mode. Nothing covers your code.
local sig = { active = false, pending = false, again = false }
-- Name of the call you're typing in (pyright's signature leaves it out).
local function sig_call_name()
  local line = vim.api.nvim_get_current_line():sub(1, vim.fn.col(".") - 1)
  local depth = 0
  for i = #line, 1, -1 do
    local ch = line:sub(i, i)
    if ch == ")" then
      depth = depth + 1
    elseif ch == "(" then
      if depth == 0 then
        return line:sub(1, i - 1):match("([%w_]+)%s*$")
      end
      depth = depth - 1
    end
  end
end
local function sig_clear()
  sig.active = false
  vim.api.nvim_echo({ { "" } }, false, {})
end
local function sig_show()
  local client = vim.lsp.get_clients({ bufnr = 0, method = "textDocument/signatureHelp" })[1]
  if not client then
    return sig_clear()
  end
  if sig.pending then
    sig.again = true -- you typed while waiting: ask once more when the answer arrives
    return
  end
  sig.pending = true
  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
  client:request("textDocument/signatureHelp", params, function(err, result)
    sig.pending = false
    if not sig.active then
      return
    end
    if sig.again then
      sig.again = false
      return sig_show()
    end
    if err or not result or not result.signatures or #result.signatures == 0 then
      return sig_clear()
    end
    local sg = result.signatures[(result.activeSignature or 0) + 1] or result.signatures[1]
    local label = sg.label:gsub("\n", " ")
    local ap = sg.activeParameter or result.activeParameter or 0
    local prm = sg.parameters and sg.parameters[ap + 1]
    local a, b
    if prm then
      if type(prm.label) == "table" then
        a, b = prm.label[1], prm.label[2]
      else
        local f = label:find(prm.label, 1, true)
        if f then
          a, b = f - 1, f - 1 + #prm.label
        end
      end
    end
    local fname = label:sub(1, 1) == "(" and sig_call_name()
    if fname then
      label = fname .. label
      if a then
        a, b = a + #fname, b + #fname
      end
    end
    -- Fit on one line without a "Press ENTER" prompt; keep the active argument in view.
    local room = math.max(10, vim.v.echospace - 1)
    local start = 0
    if #label > room and b and b > room then
      start = math.max(0, math.min(a - 4, #label - room))
    end
    local function part(i, j)
      return label:sub(math.max(i, start) + 1, math.min(j, start + room))
    end
    local chunks
    if a then
      chunks = { { part(0, a), "MinDashDim" }, { part(a, b), "MinDashKey" }, { part(b, #label), "MinDashDim" } }
    else
      chunks = { { part(0, #label), "MinDashDim" } }
    end
    vim.api.nvim_echo(chunks, false, {})
  end, 0)
end
map("i", "<C-k>", function()
  sig.active = true
  sig_show()
end, { desc = "Show signature (bottom line)" })
local sig_group = vim.api.nvim_create_augroup("MinSignature", { clear = true })
vim.api.nvim_create_autocmd({ "CursorMovedI", "TextChangedI" }, {
  group = sig_group,
  callback = function()
    if sig.active then
      sig_show()
    end
  end,
})
vim.api.nvim_create_autocmd("InsertLeave", {
  group = sig_group,
  callback = function()
    if sig.active then
      sig_clear()
    end
  end,
})

map("i", "<Tab>", function()
	if vim.fn.pumvisible() == 1 then
		return "<C-y>"
	end
	local col = vim.fn.col(".") - 1
	local prev_char = col > 0 and vim.fn.getline("."):sub(col, col) or ""
	-- If cursor is right after a word character, complete inline
	if prev_char:match("[%w_]") then
		local saved = vim.o.completeopt
		vim.o.completeopt = ""
		vim.schedule(function()
			vim.o.completeopt = saved
		end)
		return "<C-n>"
	end
	return "<Tab>"
end, { expr = true, desc = "Smart Tab: complete mid-word, indent otherwise" })

-- Markdown: wrap long lines at word boundaries instead of scrolling sideways.
vim.api.nvim_create_autocmd("FileType", {
	pattern = "markdown",
	callback = function()
		vim.opt_local.wrap = true
		vim.opt_local.linebreak = true
	end,
})

-- On-demand lint: <leader>cl runs ruff on the file and lists problems in the
-- quickfix list (step through with ]q / [q). Nothing runs while you type.
vim.api.nvim_create_autocmd("FileType", {
	pattern = "python",
	callback = function()
		vim.opt_local.makeprg = "ruff check --output-format=concise %"
		vim.opt_local.errorformat = "%f:%l:%c: %m,%-G%.%#"
	end,
})
map("n", "<leader>cl", "<cmd>silent make | cwindow<CR>", { desc = "Lint file (quickfix)" })
