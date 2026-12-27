# Disconnected Single Node OpenShift + NFD + NVIDIA GPU Operator, as one bootable ISO.
# Swap versions with V=, e.g. `make iso V=4.22.26` (see versions/).
V ?= 4.22.27

include versions/$(V).mk
include site.mk

OCP_MINOR := $(basename $(OCP_VERSION))
OS        := $(shell uname -s)
ROOT      := $(CURDIR)
B         := $(ROOT)/build/$(V)
ASSETS    := $(B)/appliance
CFG       := $(B)/config
OUT       := $(B)/out
BIN       := $(ROOT)/bin/$(V)
ISO       := $(OUT)/sno-$(OCP_VERSION).iso
MIRROR    := https://mirror.openshift.com/pub/openshift-v4/x86_64/clients/ocp/$(OCP_VERSION)

VM := sno-builder
ifeq ($(OS),Darwin)
PODMAN := podman --connection $(VM)-root
PLAT   := mac$(if $(filter arm64,$(shell uname -m)),-arm64)
CLONE  := cp -c
else
PODMAN := sudo podman
PLAT   := linux
CLONE  := cp --reflink=auto
endif
BUILDER := $(PODMAN) run --rm --platform linux/amd64 --privileged --net=host

# Fills in @VARS@. The pull secret is compacted to one line.
RENDER = PS="$$(jq -c . pull-secret.json 2>/dev/null)" SSH="$$(cat $(SSH_KEY_FILE))" \
  perl -pe 'BEGIN{%v=(PULL_SECRET=>$$ENV{PS},SSH_KEY=>$$ENV{SSH},OCP_VERSION=>"$(OCP_VERSION)",OCP_MINOR=>"$(OCP_MINOR)",OCP_MINOR_DASHED=>"$(subst .,-,$(OCP_MINOR))",OCP_CHANNEL=>"$(OCP_CHANNEL)",NFD_CHANNEL=>"$(NFD_CHANNEL)",GPU_CHANNEL=>"$(GPU_CHANNEL)",GPU_VERSION=>"$(GPU_VERSION)",LVMS_CHANNEL=>"$(LVMS_CHANNEL)",KAFKA_CHANNEL=>"$(KAFKA_CHANNEL)",PG_CHANNEL=>"$(PG_CHANNEL)",NGINX_CHANNEL=>"$(NGINX_CHANNEL)",NGINX_VERSION=>"$(NGINX_VERSION)",NGINX_IMAGE_TAG=>"$(NGINX_IMAGE_TAG)",REDIS_PASSWORD=>q($(REDIS_PASSWORD)),CLUSTER_NAME=>"$(CLUSTER_NAME)",BASE_DOMAIN=>"$(BASE_DOMAIN)",NODE_IP=>"$(NODE_IP)",PREFIX=>"$(PREFIX)",SUBNET=>"$(SUBNET)",GATEWAY=>"$(GATEWAY)",CORE_PASSWORD=>q($(CORE_PASSWORD)))} s/\@([A-Z_]+)\@/exists $$v{$$1}?$$v{$$1}:die("unknown var $$1")/ge'

.PHONY: help versions vm check tools payload config iso usb hosts status clean distclean
.DELETE_ON_ERROR:

help: ## Show this help
	@echo "Version: $(V)   (available: $(basename $(notdir $(wildcard versions/*.mk))))"
	@grep -hE '^[a-z]+:.*##' Makefile | awk -F':.*## ' '{printf "  make %-10s %s\n",$$1,$$2}'

versions: ## Show the newest releases Red Hat and NVIDIA currently publish
	@for c in stable fast; do printf '%-7s OCP ' $$c; curl -sfL https://mirror.openshift.com/pub/openshift-v4/x86_64/clients/ocp/$$c-$(OCP_MINOR)/release.txt | awk '/^Name:/{print $$2}'; done
	@for p in nfd gpu-operator-certified; do curl -sf "https://catalog.redhat.com/api/containers/v1/operators/bundles?filter=package==$$p;ocp_version==$(OCP_MINOR);latest_in_channel==true;is_default_channel==true&page_size=50" | jq -r '.data[]|"\(.package)  channel=\(.channel_name)  version=\(.version_original)"'; done

vm: ## macOS only: create/start the podman VM used for the build
ifeq ($(OS),Darwin)
	@podman machine inspect $(VM) >/dev/null 2>&1 || podman machine init $(VM) --rootful --cpus 6 --memory 8192 --disk-size 100
	@[ "$$(podman machine inspect $(VM) --format '{{.State}}')" = running ] || podman machine start $(VM)
endif

check: ## Verify prerequisites
	@for t in podman jq curl perl; do command -v $$t >/dev/null || { echo "missing: $$t"; exit 1; }; done
	@jq -e '.auths["registry.redhat.io"] and .auths["quay.io"] and .auths["registry.connect.redhat.com"]' pull-secret.json >/dev/null 2>&1 \
	  || { echo "Save your pull secret as ./pull-secret.json (https://console.redhat.com/openshift/install/pull-secret)"; exit 1; }
	@[ -f "$(SSH_KEY_FILE)" ] || { echo "missing SSH key $(SSH_KEY_FILE) (set SSH_KEY_FILE in site.mk)"; exit 1; }
	@free=$$(df -Pk . | awk 'NR==2{print int($$4/1048576)}'); echo "Free disk: $${free} GiB"; [ $$free -ge 150 ] || echo "WARNING: 150 GiB free is recommended for the build"

tools: $(BIN)/openshift-install $(BIN)/oc ## Download openshift-install and oc
$(BIN)/openshift-install:
	@mkdir -p $(BIN)
	curl -fL# $(MIRROR)/openshift-install-$(PLAT).tar.gz | tar xz -C $(BIN) openshift-install
	@touch $@
$(BIN)/oc:
	@mkdir -p $(BIN)
	curl -fL# $(MIRROR)/openshift-client-$(PLAT).tar.gz | tar xz -C $(BIN) oc
	@touch $@

payload: $(ASSETS)/appliance.iso ## Mirror everything and build the generic ISO (slow, cached)
$(ASSETS)/appliance.iso: templates/appliance-config.yaml $(wildcard manifests/*.yaml manifests/crs/*.yaml) versions/$(V).mk
	@$(MAKE) --no-print-directory check vm
	@rm -rf $(ASSETS)/openshift && mkdir -p $(ASSETS)/openshift/crs
	@umask 077; $(RENDER) templates/appliance-config.yaml > $(ASSETS)/appliance-config.yaml
	@# The builder caches mirrored images per OCP version only, so note when the image list changes.
	@grep -vE '^(#|(pullSecret|sshKey|userCorePass|useDefaultSourceNames):)' $(ASSETS)/appliance-config.yaml > $(ASSETS)/images.new
	@for f in manifests/*.yaml manifests/crs/*.yaml; do $(RENDER) $$f > $(ASSETS)/openshift/$${f#manifests/} || exit 1; done
	$(BUILDER) --pull newer -v $(ASSETS):/assets $(BUILDER_IMAGE) clean $$(cmp -s $(ASSETS)/images.new $(ASSETS)/images.built || echo --cache)
	$(BUILDER) -v $(ASSETS):/assets $(BUILDER_IMAGE) build live-iso --log-level debug
	@mv $(ASSETS)/images.new $(ASSETS)/images.built && rm -rf $(ASSETS)/temp

config: tools ## Generate the cluster config and credentials
	@rm -rf $(CFG) && mkdir -p $(CFG)/openshift
	@$(RENDER) templates/install-config.yaml > $(CFG)/install-config.yaml
	@$(RENDER) templates/agent-config.yaml > $(CFG)/agent-config.yaml
	@$(RENDER) templates/static.nmconnection > $(CFG)/static.nmconnection
	@# Same network profile and hostname for the installed system.
	@jq -n --arg nm "$$(base64 < $(CFG)/static.nmconnection | tr -d '\n')" --arg h "$(CLUSTER_NAME)" \
	  '{apiVersion:"machineconfiguration.openshift.io/v1",kind:"MachineConfig",metadata:{name:"99-master-sno-network",labels:{"machineconfiguration.openshift.io/role":"master"}},spec:{config:{ignition:{version:"3.2.0"},storage:{files:[{path:"/etc/NetworkManager/system-connections/sno-static.nmconnection",mode:384,overwrite:true,contents:{source:("data:;base64,"+$$nm)}},{path:"/etc/hostname",mode:420,overwrite:true,contents:{source:("data:,"+$$h)}}]}}}}' \
	  > $(CFG)/openshift/99-master-sno-network.yaml
	$(BIN)/openshift-install agent create config-image --dir $(CFG)

iso: payload config ## Build the final single-file ISO (run this)
	@mkdir -p $(OUT) && rm -f $(ISO)
	$(CLONE) $(ASSETS)/appliance.iso $(ISO)
	$(BUILDER) -v $(OUT):/out --entrypoint coreos-installer $(BUILDER_IMAGE) iso ignition show /out/$(notdir $(ISO)) > $(CFG)/live.ign
	@./customize.sh $(CFG)/live.ign $(CFG)/static.nmconnection $(CFG)/agentconfig.noarch.iso $(CLUSTER_NAME) > $(OUT)/live.ign
	$(BUILDER) -v $(OUT):/out --entrypoint coreos-installer $(BUILDER_IMAGE) iso ignition embed --force -i /out/live.ign /out/$(notdir $(ISO))
	@rm -f $(OUT)/live.ign
	@cp -f $(CFG)/auth/kubeconfig $(CFG)/auth/kubeadmin-password $(OUT)/
	@$(MAKE) --no-print-directory -s hosts > $(OUT)/hosts
	@echo; echo "Done. Take this folder to the edge PC:"; ls -lh $(OUT)

usb: ## Write the ISO to a USB stick: make usb DISK=/dev/diskN (ERASES IT)
	@[ -n "$(DISK)" ] && [ -f $(ISO) ] || { echo "usage: make usb DISK=/dev/diskN (after make iso)"; exit 1; }
ifeq ($(OS),Darwin)
	@diskutil info $(DISK) | grep -qE 'Device Location: +External' || { echo "$(DISK) is not an external disk, refusing"; exit 1; }
	@diskutil list $(DISK)
else
	@[ "$$(lsblk -dno TRAN $(DISK))" = usb ] || { echo "$(DISK) is not a USB disk, refusing"; exit 1; }
	@lsblk $(DISK)
endif
	@read -p "ERASE $(DISK)? Type yes: " a && [ "$$a" = yes ]
ifeq ($(OS),Darwin)
	diskutil unmountDisk $(DISK)
	sudo dd if=$(ISO) of=$(subst /dev/disk,/dev/rdisk,$(DISK)) bs=4m
	sync; diskutil eject $(DISK)
else
	sudo dd if=$(ISO) of=$(DISK) bs=4M oflag=direct status=progress conv=fsync
endif

hosts: ## Print the /etc/hosts line for a laptop plugged into the node
	@echo "$(NODE_IP) $(foreach h,api console-openshift-console.apps oauth-openshift.apps,$(h).$(CLUSTER_NAME).$(BASE_DOMAIN))"

status: ## Show cluster, operator and GPU status (from a connected laptop)
	@export KUBECONFIG=$(OUT)/kubeconfig; oc=$(BIN)/oc; \
	$$oc get clusterversion,nodes; $$oc get csv -n openshift-nfd; $$oc get csv,pods -n nvidia-gpu-operator; $$oc get clusterpolicy; \
	echo "GPUs allocatable: $$($$oc get node -o jsonpath='{.items[0].status.allocatable.nvidia\.com/gpu}')"

clean: ## Delete build output for this version
	rm -rf $(B) $(BIN)

distclean: ## Delete all build output, tools and the build VM
	rm -rf build bin
	-[ "$(OS)" != Darwin ] || podman machine rm -f $(VM)
