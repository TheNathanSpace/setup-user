# 'Setup User'

A centralized collection of my Bash aliases, custom scripts, etc. Basically, everything I need to make a Linux system
feel like home 🥰.

Run as `root`:

```bash
apt update && apt install -y wget && \
wget -qO- setup.thenathan.space | bash
```

Or clone the repo and run locally:

```bash
apt update && apt install -y git && \
git clone "https://github.com/TheNathanSpace/setup-user" && \
bash setup-user/setup_user.bash
```

To use a username other than `nathan`, pass `--username <name>`:

```bash
# Piped:
wget -qO- setup.thenathan.space | bash -s -- --username <name>

# Cloned:
bash setup-user/setup_user.bash --username <name>
```
