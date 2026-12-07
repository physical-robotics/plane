#!/usr/bin/env bash
# Install Docker Engine + Compose v2 from Docker's official apt repo (Ubuntu 24.04)
set -euo pipefail
sudo apt-get update
sudo apt-get install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# Log rotation: without this, container logs grow forever on the OS disk
sudo install -m 0644 "$(dirname "$0")/docker-daemon.json" /etc/docker/daemon.json
sudo systemctl enable --now docker
sudo systemctl restart docker
sudo usermod -aG docker "$USER"
echo "Done. Log out and back in (or run 'newgrp docker') to use docker without sudo."
docker --version; docker compose version
