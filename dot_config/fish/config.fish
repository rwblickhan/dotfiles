fish_add_path ~/.local/bin
fish_add_path /workspaces/obsidian/node_modules/.bin
## Homebrew paths
fish_add_path /opt/homebrew/bin
fish_add_path /opt/homebrew/sbin
## Cargo paths
fish_add_path ~/.cargo/bin
## pnpm paths
fish_add_path ~/bin

set -gx MANPATH $MANPATH ~/man

# pnpm variables
set -gx PNPM_HOME /Users/rwblickhan/Library/pnpm
set -gx PATH "$PNPM_HOME" $PATH

# >>> mise:activate >>> managed by mise — do not edit between markers
if status is-interactive
    mise activate fish | source
else
    mise activate fish --shims | source
end
# <<< mise:activate <<<

# fzf variables
# Bind Ctrl-T to toggle-all
set -gx FZF_DEFAULT_OPTS '--bind ctrl-t:toggle-all'
# Use `fd` by default in `fzf` to hide `.gitignore`'d files
set -gx FZF_DEFAULT_COMMAND 'fd --type f --hidden --follow --exclude .git'
set -gx FZF_CTRL_T_COMMAND 'fd --type f --hidden --follow --exclude .git . $dir'
# Show a fancy preview window when using Ctrl+T
set -gx FZF_CTRL_T_OPTS "--preview 'bat --style=numbers --color=always --line-range :500 {}'"

set -gx EDITOR hx
set -gx LEDGER_FILE ~/Developer/finance/2026.journal

if set -q GH_TOKEN; and not set -q GITHUB_TOKEN
    set -gx GITHUB_TOKEN $GH_TOKEN
end

if test (uname) = Darwin
    set -gx OP_BIOMETRIC_UNLOCK_ENABLED true
end

if command -sq bat
    alias cat bat
end
if command -sq eza
    alias ls "eza --icons=auto"
end
if command -sq delta
    alias diff delta
end
if command -sq batman
    alias man "BAT_THEME='Monokai Extended' batman"
end

set -g fish_transient_prompt 1

if status is-interactive
    if command -sq zoxide
        zoxide init fish --cmd cd | source
    end
    if command -sq fzf
        fzf --fish | source
    end

    source ~/.local/share/fzf-git.sh/fzf-git.fish
    source ~/.local/share/fzf-jj.sh/fzf-jj.fish
    source ~/.config/fish/abbr.fish

    abbr -a ash "autossh -M 0 -q"
    abbr -a ch chezmoi
    abbr -a g git
    abbr -a h hx
    abbr -a j jj
    abbr -a lc "jj ci -m 'Periodic checkpoint' && jj push"
    abbr -a lm "jj ci -m 'Log media' && jj push"
    abbr -a le "jj ci -m 'Log expenses' && jj push"
    abbr -a m mise
    abbr -a o open
    abbr -a p pnpm
    abbr -a r 'mise run'

    abbr -a mb "mise bootstrap --self-update --update --upgrade && mise bootstrap packages prune --manager brew && mise bootstrap packages prune --manager brew-cask && mise prune"
    abbr -a cl collapse_layout
    abbr -a jd "jj desc -r"
    abbr -a jjf jj_fork
    abbr -a jjj jj_join
    abbr -a jjw jj_watch
    abbr -a wl workspace_layout

    abbr_subcommand gh pc "pr create -w"
    abbr_subcommand gh pcd "pr create --draft"
    abbr_subcommand gh pm "pr merge"
    abbr_subcommand gh ps "pr status"
    abbr_subcommand gh pv "pr view -w"

    abbr_subcommand jj cp "ci && jj push"
    abbr_subcommand jj de desc
    abbr_subcommand jj di diff
    abbr_subcommand jj dm "diff --from main"
    abbr_subcommand jj e edit
    abbr_subcommand jj g git
    abbr_subcommand jj pl pull
    abbr_subcommand jj ps push
    abbr_subcommand jj n new
    abbr_subcommand jj sh show
    abbr_subcommand jj ss "show --summary"

    abbr_subcommand git b branch
    abbr_subcommand git c switch
    abbr_subcommand git cb "checkout -b"
    abbr_subcommand git cm "switch main"
    abbr_subcommand git d "diff --ignore-all-space"
    abbr_subcommand git ds "diff HEAD --ignore-all-space"
    abbr_subcommand git dm "diff main --ignore-all-space"
    abbr_subcommand git m "merge --no-edit"
    abbr_subcommand git ma "merge --abort"
    abbr_subcommand git mc "merge --continue"
    abbr_subcommand git mm "merge main --no-edit"
    abbr_subcommand git mt mergetool
    abbr_subcommand git s status
    abbr_subcommand git st stash
end
