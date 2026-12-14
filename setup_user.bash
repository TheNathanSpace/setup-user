#!/usr/bin/env bash

export BLUE='\033[0;34m'    # Info
export GREEN='\033[0;32m'   # Action required
export YELLOW='\033[0;33m'  # Warning
export RED='\033[0;31m'     # Error
export NC='\033[0m'         # No Color

if [ "$(id -u)" -ne 0 ]; then
    echo -e "${RED}Please run as root.${NC}" >&2
    exit 1
fi

APT_UPDATED=false
ensure_apt_updated() {
    if [[ "${APT_UPDATED}" == "false" ]]; then
        apt-get update
        APT_UPDATED=true
    fi
}

join_comma() {
    (( $# == 0 )) && return
    local first="$1"
    shift
    printf '%s' "$first"
    printf ', %s' "$@"
}

prompt_yes_no() {
    local question="$1"
    local variable_name="$2"
    local details="${3:-}"
    local response

    echo -e "${GREEN}${question} (y/n): ${NC}"
    if [[ -n "$details" ]]; then
        echo -e "  ${details}"
    fi
    read -r -p "(y/n): " response </dev/tty

    if [[ "$response" == "y" || "$response" == "Y" ]]; then
        printf -v "$variable_name" '%s' "true"
    else
        printf -v "$variable_name" '%s' "false"
    fi
}

give_to_user() {
    local target="$1"
    local mode="${2:-}"

    chown "$USERNAME:$USERNAME" "$target"
    if [[ -n "$mode" ]]; then
        chmod "$mode" "$target"
    elif [[ -d "$target" ]]; then
        chmod 755 "$target"
    else
        chmod 644 "$target"
    fi
}

# Only change directory if script is being run from an actual file
PIPED=false
SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]}" && -f "${BASH_SOURCE[0]}" ]]; then
    SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
    cd "$SCRIPT_DIR" || { echo -e "${RED}Could not cd to script directory: ${SCRIPT_DIR}${NC}" >&2; exit 1; }
    echo -e "${BLUE}Changed to script directory: ${SCRIPT_DIR}${NC}"
else
    PIPED=true
    echo -e "${BLUE}Script is piped - staying in current directory: $(pwd)${NC}"
fi

USER_CLONED=false
if [[ "${PIPED}" == "false" && -f ".gitignore" ]]; then
    echo -e "${GREEN}We're running from a file, and a .gitignore was detected in the same directory.${NC}"
    prompt_yes_no "Did you clone the https://github.com/TheNathanSpace/setup-user repository?" USER_CLONED
    if [[ "${USER_CLONED}" == "false" ]]; then
        echo -e "${RED}Please clone the repo and run via that.${NC}" >&2
        echo -e "${RED}Or, ensure you're running in a directory without a .gitignore, and that /home/<user>/setup-user/ is not used.${NC}" >&2
        exit 1
    fi
else
    echo -e "${BLUE}Repo not detected locally. We'll clone https://github.com/TheNathanSpace/setup-user if needed and clean it up at the end.${NC}"
fi

USERNAME=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --username)
            if [[ -z "${2:-}" || "$2" == -* ]]; then
                echo -e "${RED}Error: --username requires a value.${NC}" >&2
                exit 1
            fi
            USERNAME="$2"
            shift 2
            ;;
        --username=*)
            USERNAME="${1#*=}"
            shift
            ;;
        *)
            echo -e "${YELLOW}Unknown parameter: $1${NC}"
            shift
            ;;
    esac
done
if [[ -z "$USERNAME" ]]; then
    echo -e "${YELLOW}Warning: --username parameter not provided. Using 'nathan'.${NC}"
    USERNAME="nathan"
fi

prompt_yes_no "Do you want to create the user '$USERNAME'?" CREATE_USER
USER_PASSWORD=""
if [[ "${CREATE_USER}" == "true" ]]; then
    if id -u "$USERNAME" &>/dev/null; then
        echo -e "${YELLOW}User '$USERNAME' already exists; skipping password prompt and user creation (will still ensure sudo group).${NC}"
    else
        echo -e "${GREEN}Enter ${USERNAME}'s password: ${NC}"
        read -r -s -p "Password: " USER_PASSWORD </dev/tty
        echo ""
    fi
fi

PREFERRED_APT_PACKAGES=(
    sudo vim curl wget git ack tree jq rsync
    python3 pipx python3-pip python-is-python3 zip unzip
)
HOMELAB_APT_PACKAGES=(
    openssh-server avahi-daemon avahi-utils sshfs qemu-guest-agent nfs-common
)

prompt_yes_no "Do you want to add all the Bash aliases?" ADD_BASH
prompt_yes_no "Do you want to install preferred programs?" INSTALL_PROGRAMS "$(join_comma "${PREFERRED_APT_PACKAGES[@]}" yq Pygments)"
prompt_yes_no "Do you want to install homelab programs?" INSTALL_HOMELAB "$(join_comma "${HOMELAB_APT_PACKAGES[@]}")"
prompt_yes_no "Do you want to install Docker?" INSTALL_DOCKER "Docker Engine, CLI, containerd, Buildx, Compose (via get.docker.com)"
prompt_yes_no "Do you want to add NAS utilities?" ADD_NAS
prompt_yes_no "Do you want to copy gaming-laptop.local's SSH key to this machine?" ADD_PROXMOX_KEY

echo -e "${BLUE}Here we go!${NC}"

if [[ "${CREATE_USER}" == "true" ]]; then
    echo -e "${BLUE}Adding user $USERNAME and installing sudo...${NC}"
    if ! command -v sudo &>/dev/null; then
        ensure_apt_updated
        apt-get install -y sudo
    fi
    if ! id -u "$USERNAME" &>/dev/null; then
        useradd -m -d "/home/$USERNAME" -s /bin/bash "$USERNAME"
        echo "${USERNAME}:${USER_PASSWORD}" | chpasswd
    fi
    groupadd -f sudo
    usermod -aG sudo "$USERNAME"
fi

if ! id -u "$USERNAME" &>/dev/null; then
    echo -e "${RED}User '$USERNAME' does not exist. Re-run and choose to create the user first.${NC}" >&2
    exit 1
fi

if [[ "${INSTALL_PROGRAMS}" == "true" ]]; then
    echo -e "${BLUE}Installing other programs...${NC}"
    ensure_apt_updated
    apt-get upgrade -y
    apt-get install -y "${PREFERRED_APT_PACKAGES[@]}"

    # Install yq - https://github.com/mikefarah/yq
    ARCH="$(dpkg --print-architecture)"
    case "$ARCH" in
        amd64|arm64) YQ_ARCH="$ARCH" ;;
        *) YQ_ARCH="amd64" ;;
    esac
    curl -fsSL "https://github.com/mikefarah/yq/releases/latest/download/yq_linux_${YQ_ARCH}" -o /usr/local/bin/yq
    chmod +x /usr/local/bin/yq

    su -s /bin/bash - "$USERNAME" -c 'pipx install Pygments'

    su -s /bin/bash - "$USERNAME" -c '
        git config --global --type bool push.autoSetupRemote true
        git config --global credential.helper store
        git config --global core.editor "vim"
        git config --global user.name "TheNathanSpace"
        git config --global user.email "46632454+TheNathanSpace@users.noreply.github.com"
    '
fi

REPO_DIR="$SCRIPT_DIR"
CLONED_REPO=false
if [[ "${USER_CLONED}" == "false" && ( "${ADD_NAS}" == "true" || "${ADD_BASH}" == "true" ) ]]; then
    if ! command -v git &>/dev/null; then
        ensure_apt_updated
        apt-get install -y git
    fi
    REPO_DIR="/home/${USERNAME}/setup-user"
    if [[ -e "$REPO_DIR" ]]; then
        echo -e "${RED}Directory ${REPO_DIR} already exists. Please remove it or run setup_user.bash from inside it.${NC}" >&2
        exit 1
    fi
    echo -e "${BLUE}Cloning https://github.com/TheNathanSpace/setup-user to ${REPO_DIR}${NC}"
    if ! git clone https://github.com/TheNathanSpace/setup-user "$REPO_DIR"; then
        echo -e "${RED}Failed to clone repository to ${REPO_DIR}${NC}" >&2
        exit 1
    fi
    CLONED_REPO=true
    if ! cd "$REPO_DIR"; then
        echo -e "${RED}Could not cd to cloned repo: ${REPO_DIR}${NC}" >&2
        exit 1
    fi
fi

if [[ "${INSTALL_HOMELAB}" == "true" ]]; then
    echo -e "${BLUE}Installing homelab utilities...${NC}"
    ensure_apt_updated
    apt-get install -y "${HOMELAB_APT_PACKAGES[@]}"
fi

if [[ "${INSTALL_DOCKER}" == "true" ]]; then
    echo -e "${BLUE}Installing Docker...${NC}"
    if ! command -v curl &>/dev/null; then
        ensure_apt_updated
        apt-get install -y curl
    fi

    mapfile -t old_docker_pkgs < <(dpkg --get-selections docker.io docker-compose docker-doc podman-docker containerd runc 2>/dev/null | awk '$2 == "install" {print $1}')
    if (( ${#old_docker_pkgs[@]} > 0 )); then
        apt-get remove -y "${old_docker_pkgs[@]}"
    fi

    mapfile -t docker_ce_pkgs < <(dpkg --get-selections docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin docker-ce-rootless-extras 2>/dev/null | awk '$2 != "deinstall" && NF {print $1}')
    if (( ${#docker_ce_pkgs[@]} > 0 )); then
        apt-get purge -y "${docker_ce_pkgs[@]}"
    fi

    if [[ -d /var/lib/docker || -d /var/lib/containerd ]]; then
        prompt_yes_no "Existing Docker data found in /var/lib/docker or /var/lib/containerd. Wipe it for a clean install?" WIPE_DOCKER_DATA
        if [[ "${WIPE_DOCKER_DATA}" == "true" ]]; then
            rm -rf /var/lib/docker /var/lib/containerd
        fi
    fi

    rm -f /etc/apt/sources.list.d/docker.sources /etc/apt/keyrings/docker.asc

    DOCKER_SCRIPT="$(mktemp)"
    curl -fsSL https://get.docker.com -o "$DOCKER_SCRIPT"
    sh "$DOCKER_SCRIPT"
    rm -f "$DOCKER_SCRIPT"

    groupadd -f docker
    usermod -aG docker "$USERNAME"
fi

echo -e "${BLUE}Installing Tailscale...${NC}"
if ! command -v curl &>/dev/null; then
    ensure_apt_updated
    apt-get install -y curl
fi

TAILSCALE_INSTALLED=false
TAILSCALE_SCRIPT="$(mktemp)"
if curl -fsSL https://tailscale.com/install.sh -o "$TAILSCALE_SCRIPT" && sh "$TAILSCALE_SCRIPT"; then
    TAILSCALE_INSTALLED=true
else
    echo -e "${RED}Failed to install Tailscale.${NC}" >&2
fi
rm -f "$TAILSCALE_SCRIPT"

mkdir -p "/home/$USERNAME/bin"
give_to_user "/home/$USERNAME/bin"

if [[ "${ADD_NAS}" == "true" ]]; then
    cp "${REPO_DIR}/bin/mount-nas.bash.template" "/home/$USERNAME/bin/mount-nas.bash.template"
    give_to_user "/home/$USERNAME/bin/mount-nas.bash.template" 755

    echo -e "${GREEN}You will want to change the NAS directories mounted in ~/bin/mount-nas.bash.template.${NC}"
fi

if [[ "${ADD_BASH}" == "true" ]]; then
    echo -e "${BLUE}Setting up Bash aliases...${NC}"

    touch "/home/$USERNAME/.bashrc"
    if ! grep -q '\.bash_aliases' "/home/$USERNAME/.bashrc"; then
        cat << 'BASHRC' >> "/home/$USERNAME/.bashrc"

if [ -f ~/.bash_aliases ]; then
    . ~/.bash_aliases
fi
BASHRC
    fi

    cp "${REPO_DIR}/.bash_aliases" "/home/$USERNAME/.bash_aliases"
    cp "${REPO_DIR}/.debian_bash" "/home/$USERNAME/.debian_bash"
    cp "${REPO_DIR}/.vimrc" "/home/$USERNAME/.vimrc"

    give_to_user "/home/$USERNAME/.bashrc"
    give_to_user "/home/$USERNAME/.bash_aliases"
    give_to_user "/home/$USERNAME/.debian_bash"
    give_to_user "/home/$USERNAME/.vimrc"
fi

if [[ "${ADD_PROXMOX_KEY}" == "true" ]]; then
    if ! command -v ssh &>/dev/null; then
        ensure_apt_updated
        apt-get install -y openssh-client
    fi
    echo -e "${BLUE}Copying SSH key from gaming-laptop.local to this machine...${NC}"
    echo -e "${GREEN}You will be prompted for root@gaming-laptop.local's password (and ${USERNAME}'s password on this machine).${NC}"
    MACHINE_A_IP="$(hostname -I | awk '{print $1}')"
    if [[ -z "$MACHINE_A_IP" ]]; then
        echo -e "${RED}Could not determine this machine's IP address; skipping SSH key copy.${NC}" >&2
    else
        ssh -t root@gaming-laptop.local "ssh-copy-id ${USERNAME}@${MACHINE_A_IP}" </dev/tty
        echo -e "${BLUE}SSH key copied${NC}"
    fi
fi

if [[ "${CLONED_REPO}" == "true" ]]; then
    cd / || true
    echo -e "${BLUE}Deleting ${REPO_DIR}${NC}"
    rm -rf "$REPO_DIR"
fi

if [[ "${TAILSCALE_INSTALLED}" == "true" ]]; then
    echo -e "${GREEN}Running 'tailscale up' — open the URL below to authenticate this machine.${NC}"
    tailscale up </dev/tty
fi

echo -e "${GREEN}All done! Run 'su - $USERNAME' when ready.${NC}"

if [[ "${USER_CLONED}" == "true" ]]; then
    echo -e "${GREEN}Since you cloned the setup-user repo, you'll probably want to delete it: ${REPO_DIR}${NC}"
fi
