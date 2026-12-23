-- Paddlefish OS color theme for the minimal base-OS Neovim configuration.
--
-- Loaded with dofile() by the base-OS config only; the development container
-- uses the habamax colorscheme instead.
--
-- Uses the Srcery palette shared with foot.ini. Truecolor is enabled so
-- terminal apps in :terminal can render 24-bit color, and the same palette is
-- assigned to the 16 ANSI terminal colors so Fish and other programs match
-- foot.

vim.cmd("highlight clear")
if vim.fn.exists("syntax_on") == 1 then
  vim.cmd("syntax reset")
end

vim.opt.termguicolors = true

local c = {
  black = "#1c1b19",
  red = "#ef2f27",
  green = "#519f50",
  yellow = "#fbb829",
  blue = "#2c78bf",
  magenta = "#e02c6d",
  cyan = "#0aaeb3",
  white = "#baa67f",
  brblack = "#918175",
  brred = "#f75341",
  brgreen = "#98bc37",
  bryellow = "#fed06e",
  brblue = "#68a8e4",
  brmagenta = "#ff5c8f",
  brcyan = "#2be4d0",
  brwhite = "#fce8c3",
  dark_red = "#4f2321",
  dark_green = "#294229",
  dim_green = "#2e5c2e",
  orange = "#ff5f00",
  brorange = "#ff8700",
  gray1 = "#1c1b19",
  gray2 = "#262522",
  gray3 = "#312f2c",
  gray4 = "#3b3935",
  gray5 = "#45433e",
  gray6 = "#504d47",
}

local terminal_colors = {
  c.black,
  c.red,
  c.green,
  c.yellow,
  c.blue,
  c.magenta,
  c.cyan,
  c.white,
  c.brblack,
  c.brred,
  c.brgreen,
  c.bryellow,
  c.brblue,
  c.brmagenta,
  c.brcyan,
  c.brwhite,
}

for i, color in ipairs(terminal_colors) do
  vim.g["terminal_color_" .. (i - 1)] = color
end

local function hl(name, opts)
  vim.api.nvim_set_hl(0, name, opts)
end

local function link(name, target)
  vim.api.nvim_set_hl(0, name, { link = target })
end

-- UI
hl("Normal", { fg = c.brwhite, bg = c.black, ctermfg = 15, ctermbg = 0 })
hl("NormalFloat", { fg = c.brwhite, bg = c.gray2, ctermfg = 15, ctermbg = 236 })
hl("FloatBorder", { fg = c.gray5, bg = c.gray2, ctermfg = 239, ctermbg = 236 })
hl("ColorColumn", { bg = c.gray2, ctermbg = 236 })
hl("Cursor", { fg = c.black, bg = c.brwhite, ctermfg = 0, ctermbg = 15 })
hl("CursorLine", { bg = c.gray2, ctermbg = 236 })
hl("CursorColumn", { bg = c.gray2, ctermbg = 236 })
hl("CursorLineNr", { fg = c.bryellow, bg = c.black, bold = true, ctermfg = 11, ctermbg = 0 })
hl("Directory", { fg = c.green, bold = true, ctermfg = 2 })
hl("ErrorMsg", { fg = c.brwhite, bg = c.red, bold = true, ctermfg = 15, ctermbg = 1 })
hl("FoldColumn", { fg = c.brblack, bg = c.black, ctermfg = 8, ctermbg = 0 })
hl("Folded", { fg = c.brblack, bg = c.black, italic = true, ctermfg = 8, ctermbg = 0 })
hl("LineNr", { fg = c.brblack, ctermfg = 8 })
hl("LineNrAbove", { fg = c.brblack, ctermfg = 8 })
hl("LineNrBelow", { fg = c.brblack, ctermfg = 8 })
hl("ModeMsg", { fg = c.yellow, bold = true, ctermfg = 3 })
hl("MoreMsg", { fg = c.yellow, bold = true, ctermfg = 3 })
hl("NonText", { fg = c.gray6, ctermfg = 240 })
hl("EndOfBuffer", { fg = c.gray6, ctermfg = 240 })
hl("Pmenu", { fg = c.brwhite, bg = c.gray2, ctermfg = 15, ctermbg = 236 })
hl("PmenuSel", { fg = c.brwhite, bg = c.gray4, ctermfg = 15, ctermbg = 238 })
hl("PmenuSbar", { bg = c.gray4, ctermbg = 238 })
hl("PmenuThumb", { bg = c.white, ctermbg = 7 })
hl("PmenuBorder", { fg = c.gray3, ctermfg = 237 })
hl("Question", { fg = c.orange, bold = true, ctermfg = 202 })
hl("SignColumn", { fg = c.brblack, bg = c.black, ctermfg = 8, ctermbg = 0 })
hl("SpecialKey", { fg = c.brblack, ctermfg = 8 })
hl("StatusLine", { fg = c.brwhite, bg = c.gray2, ctermfg = 15, ctermbg = 236 })
hl("StatusLineNC", { fg = c.brblack, bg = c.black, ctermfg = 8, ctermbg = 0 })
hl("TabLine", { fg = c.brblack, bg = c.black, ctermfg = 8, ctermbg = 0 })
hl("TabLineFill", { fg = c.brblack, bg = c.black, ctermfg = 8, ctermbg = 0 })
hl("TabLineSel", { fg = c.brwhite, bg = c.gray4, ctermfg = 15, ctermbg = 238 })
hl("Title", { fg = c.green, bold = true, ctermfg = 2 })
hl("WarningMsg", { fg = c.red, bold = true, ctermfg = 1 })
hl("Whitespace", { fg = c.brblack, ctermfg = 8 })
hl("WinSeparator", { fg = c.brblack, bg = c.black, ctermfg = 8, ctermbg = 0 })
hl("VertSplit", { fg = c.brblack, bg = c.black, ctermfg = 8, ctermbg = 0 })
hl("Visual", { bg = c.gray3, ctermbg = 237 })
hl("VisualNOS", { bg = c.gray3, ctermbg = 237 })
hl("Search", { fg = c.black, bg = c.yellow, ctermfg = 0, ctermbg = 3 })
hl("IncSearch", { fg = c.black, bg = c.bryellow, bold = true, ctermfg = 0, ctermbg = 11 })
hl("CurSearch", { fg = c.black, bg = c.brgreen, bold = true, ctermfg = 0, ctermbg = 10 })
hl("MatchParen", { fg = c.brmagenta, bold = true, ctermfg = 13 })
hl("QuickFixLine", { fg = c.yellow, bold = true, ctermfg = 3 })
hl("WildMenu", { fg = c.brblue, bg = c.black, bold = true, ctermfg = 12, ctermbg = 0 })
hl("Conceal", { fg = c.gray6, ctermfg = 240 })
hl("Underlined", { underline = true })

link("CursorColumn", "CursorLine")
link("iCursor", "Cursor")
link("lCursor", "Cursor")
link("vCursor", "Cursor")
link("VisualNOS", "Visual")

-- Diffs
hl("DiffAdd", { bg = c.dark_green, ctermbg = 22 })
hl("DiffChange", { bg = c.gray3, ctermbg = 237 })
hl("DiffDelete", { bg = c.dark_red, ctermbg = 88 })
hl("DiffText", { bg = c.dim_green, ctermbg = 28 })

-- Syntax
hl("Boolean", { fg = c.brmagenta, ctermfg = 13 })
hl("Character", { fg = c.green, ctermfg = 2 })
hl("Comment", { fg = c.brblack, italic = true, ctermfg = 8 })
hl("Conditional", { fg = c.red, ctermfg = 1 })
hl("Constant", { fg = c.brmagenta, ctermfg = 13 })
hl("Decorator", { fg = c.brorange, ctermfg = 208 })
hl("Define", { fg = c.orange, ctermfg = 202 })
hl("Delimiter", { fg = c.brblack, ctermfg = 8 })
hl("Error", { fg = c.brwhite, bg = c.red, bold = true, ctermfg = 15, ctermbg = 1 })
hl("Exception", { fg = c.red, ctermfg = 1 })
hl("Float", { fg = c.brmagenta, ctermfg = 13 })
hl("Function", { fg = c.yellow, ctermfg = 3 })
hl("Identifier", { fg = c.brblue, ctermfg = 12 })
hl("Include", { fg = c.brred, ctermfg = 9 })
hl("Keyword", { fg = c.red, ctermfg = 1 })
hl("Label", { fg = c.white, ctermfg = 7 })
hl("Member", { fg = c.brblue, ctermfg = 12 })
hl("Number", { fg = c.brmagenta, ctermfg = 13 })
hl("Operator", { fg = c.white, ctermfg = 7 })
hl("PreCondit", { fg = c.cyan, ctermfg = 6 })
hl("PreProc", { fg = c.cyan, ctermfg = 6 })
hl("Repeat", { fg = c.yellow, ctermfg = 3 })
hl("Special", { fg = c.blue, ctermfg = 4 })
hl("SpecialChar", { fg = c.yellow, ctermfg = 3 })
hl("SpecialComment", { fg = c.brcyan, italic = true, ctermfg = 14 })
hl("Statement", { fg = c.red, ctermfg = 1 })
hl("StorageClass", { fg = c.brblue, ctermfg = 12 })
hl("String", { fg = c.brgreen, ctermfg = 10 })
hl("Structure", { fg = c.cyan, ctermfg = 6 })
hl("Tag", { fg = c.blue, ctermfg = 4 })
hl("Todo", { fg = c.brorange, bold = true, italic = true, ctermfg = 208 })
hl("Type", { fg = c.brblue, italic = true, ctermfg = 12 })
hl("Typedef", { fg = c.magenta, ctermfg = 5 })
hl("Variable", { fg = c.brwhite, ctermfg = 15 })

link("Annotation", "Decorator")
link("Macro", "Define")

-- Diagnostics
hl("DiagnosticError", { fg = c.brred, ctermfg = 9 })
hl("DiagnosticWarn", { fg = c.bryellow, ctermfg = 11 })
hl("DiagnosticInfo", { fg = c.brgreen, ctermfg = 10 })
hl("DiagnosticHint", { fg = c.brcyan, ctermfg = 14 })
hl("DiagnosticUnderlineError", { sp = c.brred, undercurl = true })
hl("DiagnosticUnderlineWarn", { sp = c.bryellow, undercurl = true })
hl("DiagnosticUnderlineInfo", { sp = c.brgreen, undercurl = true })
hl("DiagnosticUnderlineHint", { sp = c.brcyan, undercurl = true })
