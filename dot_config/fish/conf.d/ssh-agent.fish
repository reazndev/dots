# systemd ssh-agent; unlock the key with ssh-unlock
set -gx SSH_AUTH_SOCK $XDG_RUNTIME_DIR/ssh-agent.socket
