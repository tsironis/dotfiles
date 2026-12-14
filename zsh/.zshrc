# Fast completion init: skip full compaudit scan when ~/.zcompdump is <24h old.
# Guarded so it doesn't double-run if /etc/zshrc already initialized completions.
if (( ! ${#_comps} )); then
  () {
    setopt local_options extended_glob
    autoload -Uz compinit
    if [[ ! -f ${HOME}/.zcompdump || -n ${HOME}/.zcompdump(#qN.mh+24) ]]; then
      compinit
    else
      compinit -C
    fi
    if [[ -s ${HOME}/.zcompdump && ( ! -s ${HOME}/.zcompdump.zwc || ${HOME}/.zcompdump -nt ${HOME}/.zcompdump.zwc ) ]]; then
      zcompile "${HOME}/.zcompdump" &!
    fi
  }
fi

# Cache static shell-init scripts on disk (regenerated automatically whenever
# the tool's resolved binary path or mtime changes, e.g. after upgrades).
_zsh_cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
[[ -d $_zsh_cache_dir ]] || mkdir -p "$_zsh_cache_dir"

_source_cached() {
  local name="$1" bin="$2"; shift 2
  local bin_path="${commands[$bin]}"
  [[ -n $bin_path ]] || return 0
  local resolved="${bin_path:A}"
  local cache="$_zsh_cache_dir/${name}.zsh"
  local hdr=""
  [[ -r $cache ]] && IFS= read -r hdr < "$cache"
  if [[ $hdr != "# $resolved" || $resolved -nt $cache ]]; then
    { print -r -- "# $resolved"; "$@"; } >| "$cache"
    zcompile -R -- "$cache" 2>/dev/null
  fi
  source "$cache"
}

# starship — bake PROMPT2 into the cache so we don't fork `starship prompt --continuation`
# on every shell startup, and clear RPROMPT since starship.toml has no right_format.
_gen_starship_init() {
  local p2 line
  p2="$(starship prompt --continuation)"
  starship init zsh | while IFS= read -r line; do
    if [[ $line == PROMPT2=* ]]; then
      print -r -- "PROMPT2=${(qq)p2}"
    else
      print -r -- "$line"
    fi
  done
}
_source_cached starship starship _gen_starship_init
RPROMPT=""

# fzf — ctrl+t (file search) and alt+c (dir navigation), but NOT ctrl+r
if [[ -n ${commands[fzf-share]} ]]; then
  _fzf_share_dir="${commands[fzf-share]:A:h:h}/share/fzf"
  [[ -d $_fzf_share_dir ]] || _fzf_share_dir="$(fzf-share)"
  source "$_fzf_share_dir/key-bindings.zsh"
  source "$_fzf_share_dir/completion.zsh"
  unset _fzf_share_dir
fi

# atuin — takes ctrl+r last so it wins over fzf's binding
_source_cached atuin atuin atuin init zsh

# zoxide — smarter `cd`; `z <partial>` jumps to frequent dirs, `zi` for interactive
_source_cached zoxide zoxide zoxide init zsh

# direnv — per-project env via .envrc (hook added manually since zsh isn't HM-managed)
_source_cached direnv direnv direnv hook zsh

unset -f _source_cached _gen_starship_init
unset _zsh_cache_dir

# fzf previews — richer ctrl+t / alt+c (uses ripgrep + bat when present)
if command -v rg &>/dev/null; then
  export FZF_DEFAULT_COMMAND='rg --files --hidden --glob "!.git"'
fi
export FZF_CTRL_T_OPTS="--preview 'bat --color=always --style=numbers {} 2>/dev/null || cat {}'"
export FZF_ALT_C_OPTS="--preview 'ls -la {}'"
# Tango Dark colors for fzf (transparent bg) + bat inherits the terminal palette
export FZF_DEFAULT_OPTS="\
  --color=bg+:#2e3436,bg:-1,spinner:#34e2e2,hl:#729fcf \
  --color=fg:#d3d7cf,header:#729fcf,info:#fce94f,pointer:#34e2e2 \
  --color=marker:#8ae234,fg+:#eeeeec,prompt:#fce94f,hl+:#729fcf"
export BAT_THEME="ansi"

# hdiff — side-by-side diff of two files, rendered to HTML and opened in the browser.
# Defaults to a temp dir so nothing is left behind in the working tree; -o pins
# the output path. Override the render width with HDIFF_COLS (default 200).
hdiff() {
  local -a o_flag
  zparseopts -D -E -- o:=o_flag || return 1

  if (( $# != 2 )); then
    print -u2 'usage: hdiff [-o out.html] <file-a> <file-b>'
    return 1
  fi

  local f
  for f in "$1" "$2"; do
    if [[ ! -f $f ]]; then
      print -u2 "hdiff: not a file: $f"
      return 1
    fi
  done

  if cmp -s -- "$1" "$2"; then
    print "hdiff: files are identical"
    return 0
  fi

  local out=${o_flag[2]:-"$(mktemp -d)/${1:t:r}-vs-${2:t:r}.html"}
  if [[ ! -d ${out:h} ]]; then
    print -u2 "hdiff: no such directory: ${out:h}"
    return 1
  fi
  icdiff --cols="${HDIFF_COLS:-200}" --highlight --line-numbers -- "$1" "$2" \
    | aha --black --title "${1:t} vs ${2:t}" > "$out"
  open "$out"
}

# dir aliases
alias ..='cd ..'
alias ...='cd ../..'
alias ~='cd ~'

# git aliases
alias ga='git add'
alias gco='git checkout'
alias gc='git commit'
alias gfo='git fetch origin'
alias gpr='git pull --rebase'
alias gst='git status'
alias glol="git log --pretty=oneline --abbrev-commit --graph --decorate"
alias gd='git diff'
alias gds='git diff --staged'
