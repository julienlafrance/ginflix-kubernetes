#!/usr/bin/env python3
"""Rules that schema validation does not cover, on rendered manifests.

Reads a stream of JSON objects on standard input. Usage: check_manifests.py <overlay name>
"""
import json
import sys

UNITS = {"m": 1e-3, "Ki": 2**10, "Mi": 2**20, "Gi": 2**30}


def quantity(text):
    for suffix, factor in UNITS.items():
        if str(text).endswith(suffix):
            return float(str(text)[: -len(suffix)]) * factor
    return float(text)


def read_objects(stream):
    decoder, text, position = json.JSONDecoder(), stream.read(), 0
    while position < len(text):
        if text[position].isspace():
            position += 1
            continue
        obj, position = decoder.raw_decode(text, position)
        yield obj


def blocks_deletion(ingress):
    """The backend erases the whole bucket when one video is deleted (docs/image-defects.md)."""
    denied = ingress["metadata"].get("annotations", {}).get("nginx.ingress.kubernetes.io/denylist-source-range", "")
    paths = [path["path"] for rule in ingress["spec"]["rules"] for path in rule["http"]["paths"]]
    return denied == "0.0.0.0/0,::/0" and paths == ["/api/video/delete"]


def check(objects, overlay):
    errors = []
    workloads = {}
    for obj in objects:
        kind, name = obj["kind"], obj["metadata"]["name"]
        where = f"{kind}/{name}"
        if kind == "Secret":
            errors.append(f"{where}: credentials do not belong in the manifests")
        if kind == "Service" and obj["spec"].get("type", "ClusterIP") != "ClusterIP":
            errors.append(f"{where}: only the Ingress may be exposed")
        if kind not in ("Deployment", "StatefulSet"):
            continue
        workloads[name] = obj
        for container in obj["spec"]["template"]["spec"]["containers"]:
            image = container["image"]
            if "@sha256:" not in image:
                errors.append(f"{where}: {image} is not pinned by digest")
            resources = container.get("resources", {})
            for resource, limit in resources.get("limits", {}).items():
                request = resources.get("requests", {}).get(resource)
                if request is not None and quantity(request) > quantity(limit):
                    errors.append(f"{where}: {resource} request {request} is above its limit {limit}")
            for probe in ("readinessProbe", "livenessProbe"):
                if probe not in container and overlay != "fixture":
                    errors.append(f"{where}: no {probe}")

    if overlay != "fixture" and not any(blocks_deletion(obj) for obj in objects if obj["kind"] == "Ingress"):
        errors.append(f"{overlay}: no Ingress refuses /api/video/delete")

    scalers = [obj for obj in objects if obj["kind"] == "HorizontalPodAutoscaler"]
    if (overlay == "hpa") != bool(scalers):
        errors.append(f"{overlay}: found {len(scalers)} autoscaler(s)")
    for scaler in scalers:
        target = scaler["spec"]["scaleTargetRef"]["name"]
        if target not in workloads:
            errors.append(f"autoscaler of {target}: no such workload")
            continue
        spec = workloads[target]["spec"]
        if "replicas" in spec:
            errors.append(f"{target}: a fixed replica count conflicts with its autoscaler")
        for container in spec["template"]["spec"]["containers"]:
            if "cpu" not in container.get("resources", {}).get("requests", {}):
                errors.append(f"{target}: CPU autoscaling needs a CPU request")
    return errors


def main():
    overlay = sys.argv[1]
    objects = list(read_objects(sys.stdin))
    if not objects:
        sys.exit(f"{overlay}: nothing to check")
    errors = check(objects, overlay)
    for error in errors:
        print(f"    FAIL {error}")
    if errors:
        sys.exit(1)
    print(f"    ok   {overlay}: {len(objects)} objects")


if __name__ == "__main__":
    main()
