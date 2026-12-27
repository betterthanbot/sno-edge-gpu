# Cluster identity. Works unchanged on any isolated machine; edit only if you want to.
CLUSTER_NAME := sno
BASE_DOMAIN  := edge.lab
NODE_IP      := 192.168.50.10
PREFIX       := 24
SUBNET       := 192.168.50.0/24
# Must be set, but nothing needs to answer on it.
GATEWAY      := 192.168.50.1
SSH_KEY_FILE := $(HOME)/.ssh/id_rsa.pub
# Console password for user "core" (demo only). Baked into the payload ISO: after changing
# it, run `touch templates/appliance-config.yaml` before `make iso`.
CORE_PASSWORD := redhat
# Redis password (demo only). Like CORE_PASSWORD it is baked into the payload ISO.
REDIS_PASSWORD := redis-demo
