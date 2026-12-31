PROFILE ?= rails
IMAGE = rails-base-local:$(PROFILE)
.PHONY: help policy build smoke local ci
help:
	@echo 'make local PROFILE=rails|rails-slim|rex|turtle|wfb|n2r; make ci checks all profiles'
policy:
	sh -n install-gems
	sh -n test/smoke.sh
	python3 test/policy.py
build:
	docker buildx build --load --platform linux/amd64 --target $(PROFILE) -t $(IMAGE) .
smoke:
	sh test/smoke.sh $(PROFILE) $(IMAGE)
local: policy build
	$(MAKE) smoke PROFILE=$(PROFILE)
ci: policy
	set -e; for p in rails rails-slim rex turtle wfb n2r; do $(MAKE) local PROFILE=$$p; done
