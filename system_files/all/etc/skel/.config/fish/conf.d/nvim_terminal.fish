# Neovim's built-in terminal can't render 24-bit (truecolor) SGR sequences.
# The fish theme uses ANSI 16-color names matching foot.ini, which render
# exactly through the terminal palette; this fallback only affects explicit
# RGB/hex colors.
if status is-interactive; and set -q NVIM
    set -g fish_term24bit 0
end