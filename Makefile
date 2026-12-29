# Shortcuts: each target runs the script of the same name in scripts/ (install runs two).
SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help

.PHONY: help install demo deploy-hpa smoke-test persistence-test s3-check load-test test test-server lint clean

help:             ## List the targets
	@grep -E '^[a-z0-9_-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-17s %s\n", $$1, $$2}'

install:          ## Create the kind cluster "ginflix" and load the images into it
	@scripts/create-cluster.sh
	@scripts/load-images.sh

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

test:             ## Check the rendered manifests, without a cluster
	@scripts/test.sh

test-server:      ## Check the manifests and the storage on a real cluster, without the application
	@scripts/test-server.sh

lint:             ## YAML style, ShellCheck, Kubernetes schemas
	@scripts/lint.sh

clean:            ## Delete the "ginflix" kind cluster
	@scripts/clean.sh
