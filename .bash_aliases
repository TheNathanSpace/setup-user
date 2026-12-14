if [ -f ~/.debian_bash ]; then
    . ~/.debian_bash
fi

export RED='\033[0;31m'
export GREEN='\033[0;32m'
export YELLOW='\033[0;33m'
export BLUE='\033[0;34m'
export NC='\033[0m' # No Color

alias cls='clear'
alias la='ls -Alh'
function cda() {
    local target="${1:-$HOME}"
    cd "$target" && la
}

alias logs='docker logs -f'
alias dps='docker ps'
alias dstopall='docker ps -a -q | xargs -r docker stop'
alias dremoveall='docker ps -a -q | xargs -r docker rm; docker network prune -f'

alias bashrc='vim ~/.bash_aliases; source ~/.bashrc'

function disk-usage() (
    shopt -s dotglob nullglob
    local excludes=()
    for pattern in "$@"; do
        excludes+=(--exclude="$pattern")
    done
    local items=(./*)
    (( ${#items[@]} == 0 )) && return 0
    if command -v sudo >/dev/null 2>&1; then
        sudo du -sh "${excludes[@]}" -- "${items[@]}" 2>/dev/null | sort -hr
    else
        du -sh "${excludes[@]}" -- "${items[@]}" 2>/dev/null | sort -hr
    fi
)

function find-file() {
    if [ -z "$1" ]; then
        echo "Usage: find-file <phrase> [directory]"
        return 1
    fi

    local search_dir="${2:-.}"
    find "$search_dir" -iname "*$1*"
}

function denter() {
    if [[ -z "$1" ]]; then
        echo "Usage: denter <container-id>"
        return 1
    fi
    docker exec -it "$1" /bin/bash || docker exec -it "$1" /bin/sh
}

function dfind_process() {
    if [[ -z "$1" ]]; then
        echo "Usage: dfind_process <container-id>"
        return 1
    fi

    local container_id
    container_id=$(docker container ls | grep -F -- "$1" | awk '{print $1}' | head -n 1)
    if [[ -z "$container_id" ]]; then
        echo "No container found for name '$1'"
        return 1
    fi

    pgrep -f "$container_id"
}

alias new-password='openssl rand -base64 32'

alias ga='git status'
alias gb='git branch -a'
alias gl='git log --oneline'

for dir in /sbin "$HOME/bin" "$HOME/.local/bin"; do
    case ":$PATH:" in
        *":$dir:"*) ;;
        *) export PATH="$PATH:$dir" ;;
    esac
done
unset dir

function grep-children() {
    if [[ -z "$1" ]]; then
        echo "Usage: grep-children <pattern>"
        return 1
    fi
    grep -rn -- "$1" ./
}
alias rmdir-children='find . -type d -empty -delete'

alias lc='la --color=never'

alias oops='sudo $(fc -ln -1)'
