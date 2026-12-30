# Shortcuts: each target runs a script of scripts/.
SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help

.PHONY: help cluster demo smoke-test persistence-test s3-check deploy-hpa load-test gomaxprocs-test \
  browser-test delete-block-test delete-bug test test-server \
  check-third-party lint clean

help:             ## List the targets
	@grep -E '^[a-z0-9_-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-17s %s\n", $$1, $$2}'

cluster:          ## Create the kind cluster "ginflix" and its Ingress controller, nothing else
	@scripts/create-cluster.sh

demo:             ## From nothing to a working application with a video (HTTP_PORT=8080)
	@scripts/demo.sh

smoke-test:       ## Upload a generated video and check it end to end
	@scripts/smoke-test.sh

persistence-test: ## Delete the MongoDB and storage pods, find the videos again
	@scripts/persistence-test.sh

s3-check:         ## Write and read back an object in the in-cluster S3 storage
	@scripts/s3-check.sh

deploy-hpa:       ## Switch the running demo to the autoscaled variant
	@scripts/deploy.sh hpa

load-test:        ## Load the backend and the streamer, record the autoscaling (about 10 minutes)
	@scripts/load-test.sh

gomaxprocs-test:  ## Show how the CPU limit throttles a single backend pod (about 3 minutes)
	@scripts/gomaxprocs-test.sh

browser-test:     ## Upload and play a video in a headless Chromium, take screenshots
	@scripts/browser-test.sh

delete-block-test: ## Try to delete a video through the Ingress, check that nothing is erased
	@scripts/delete-block-test.sh

delete-bug:       ## Show the defect behind that block: ERASES the videos of the demo
	@scripts/delete-bug.sh

test:             ## Check the rendered manifests, without a cluster
	@scripts/test.sh

test-server:      ## Check the manifests and the storage on a real cluster, without the application
	@scripts/test-server.sh

check-third-party: ## Compare the vendored manifests with the files published upstream
	@scripts/check-third-party.sh

lint:             ## YAML style, ShellCheck, Kubernetes schemas
	@scripts/lint.sh

clean:            ## Delete the "ginflix" kind cluster
	@scripts/clean.sh
