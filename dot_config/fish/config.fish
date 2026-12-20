set -g fish_greeting

# Added by Antigravity CLI installer
set -gx PATH "$HOME/.local/bin" $PATH

# Initialize zoxide helpers; the custom cd wrapper below owns the command.
if status is-interactive; and type -q zoxide
    zoxide init fish --no-cmd | source
    alias cdi=__zoxide_zi
end

# Initialize Starship prompt
if status is-interactive; and type -q starship
    starship init fish | source
end

# Case-insensitive cd and command fallback for local directories
if not functions -q __reazn_cd
    if status list-files functions/cd.fish &>/dev/null
        status get-file functions/cd.fish | string replace -r '^function cd\s' 'function __reazn_cd ' | source
    else
        string replace -r '^function cd\s' 'function __reazn_cd ' < $__fish_data_dir/functions/cd.fish | source
    end
end

function cd --wraps=__zoxide_z
    if test (count $argv) -eq 1
        set -l target $argv[1]
        if not test -d "$target"; and not string match -q '*/*' "$target"
            set -l match (find . -maxdepth 1 -iname "$target" -type d)
            if test -n "$match"
                set target (string replace -r '^\./' '' $match[1])
            end
        end
        if functions -q __zoxide_z
            __zoxide_z "$target"
        else
            __reazn_cd "$target"
        end
    else
        if functions -q __zoxide_z
            __zoxide_z $argv
        else
            __reazn_cd $argv
        end
    end
end

function fish_command_not_found
    set -l cmd $argv[1]
    if not string match -q '*/*' "$cmd"
        set -l match (find . -maxdepth 1 -iname "$cmd" -type d)
        if test -n "$match"
            set -l dir (string replace -r '^\./' '' $match[1])
            cd "$dir"
            return 0
        end
    end

    if functions -q __fish_default_command_not_found_handler
        __fish_default_command_not_found_handler $argv
    else
        echo "Command not found: $cmd"
        return 127
    end
end

function ff --wraps fastfetch --description 'Fastfetch'
    fastfetch $argv
end

# Git Aliases & Functions
alias g="git status"
alias gsw="git switch"
alias gswb="git switch -c"
alias gbl="git branch -a"

function gac
    git add -A && git commit -m "$argv"
end

function gp
    set -l branch (git branch --show-current)
    if test -n "$branch"
        git push -u origin $branch
    else
        git push
    end
end

# Use the terminal's pastel palette for shell syntax.
set -g fish_color_normal normal
set -g fish_color_command blue
set -g fish_color_keyword magenta
set -g fish_color_param normal
set -g fish_color_option cyan
set -g fish_color_quote green
set -g fish_color_redirection cyan
set -g fish_color_operator magenta
set -g fish_color_escape yellow
set -g fish_color_error red
set -g fish_color_comment brblack
set -g fish_color_autosuggestion 999999

# kimi-code
fish_add_path -g "$HOME/.kimi-code/bin"

# Android SDK
set -gx ANDROID_HOME $HOME/Android/Sdk
fish_add_path -g $ANDROID_HOME/emulator $ANDROID_HOME/cmdline-tools/latest/bin

# F:ist directory jump. Run `z` and select a folder, or pass a search query.
function z --description 'Jump to a folder with F:ist'
    set -l result (fs :dir --sort atime --style=colors --lock-prompt=false --cd --initial-input="$FS_INITIAL_INPUT" -- $argv | string collect)
    if test -n "$result"
        cd -- "$result"
    end
end

# Browse files with F:ist and open the selected item.
function zz --description 'Open a file with F:ist'
    fs :tool lessfilter edit $argv
end
