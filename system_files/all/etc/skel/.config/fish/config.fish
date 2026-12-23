if status is-interactive
# Commands to run in interactive sessions can go here
end

# No "Welcome to fish" greeting.
set -g fish_greeting

# Use nvim as the default shell (it starts a terminal by default).
set -gx SHELL /usr/bin/nvim

# Srcery Color Palette for Fish Shell (ANSI names matching foot.ini)
set -g fish_color_normal brwhite
set -g fish_color_command green
set -g fish_color_keyword magenta
set -g fish_color_quote white
set -g fish_color_redirection bryellow
set -g fish_color_end cyan
set -g fish_color_error red
set -g fish_color_param brwhite
set -g fish_color_comment brblack
set -g fish_color_selection --background=brblack
set -g fish_color_search_match --background=brblack
set -g fish_color_operator brcyan
set -g fish_color_escape cyan
set -g fish_color_autosuggestion brblack
set -g fish_color_cancel red

# Prompt colors
set -g fish_color_user magenta
set -g fish_color_host yellow
set -g fish_color_cwd blue

# Pager colors (Completion menus)
set -g fish_pager_color_progress brwhite --background=blue
set -g fish_pager_color_prefix brcyan --bold
set -g fish_pager_color_completion brwhite
set -g fish_pager_color_description brblack
set -g fish_pager_color_selected_background --background=brblack

# zoxide (smart cd).
eval "$(zoxide init fish)"

