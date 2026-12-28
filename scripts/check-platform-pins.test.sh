#!/usr/bin/env bash
set -euo pipefail

chart=charts/platform
checker=scripts/check-platform-pins.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp -R "$chart" "$tmp/platform"
copy="$tmp/platform"

reject_pin() {
	local expected="$1" output
	if output=$(bash "$checker" "$copy" 2>&1) || [[ "$output" != *"$expected"* ]]; then
		printf 'Expected failure: %s\nActual output: %s\n' "$expected" "$output" >&2
		exit 1
	fi
}

sed -i 's/^appVersion:.*/appVersion: "latest"/' "$copy/charts/town/Chart.yaml"
reject_pin 'town: appVersion must name a release version'
cp "$chart/charts/town/Chart.yaml" "$copy/charts/town/Chart.yaml"

sed -i '/- {name: town, version:/d' "$copy/Chart.yaml"
reject_pin 'town: platform dependency must match chart version'
cp "$chart/Chart.yaml" "$copy/Chart.yaml"

sed -i '/^town:$/a\  image:\n    tag: "0.0.0"' "$copy/values.yaml"
reject_pin 'town: rendered image must be'
cp "$chart/values.yaml" "$copy/values.yaml"

sed -i '/^pestilence:$/a\  workspaceImages:\n    broker: ghcr.io/gobackto-work/scarab-broker:latest' "$copy/values.yaml"
reject_pin 'pestilence: rendered PESTILENCE_BROKER_IMAGE must be'
cp "$chart/values.yaml" "$copy/values.yaml"

# A chart-only bump must not require a new image.
sed -i 's/^version:.*/version: 99.0.0/' "$copy/charts/town/Chart.yaml"
sed -i 's/name: town, version: [0-9.]*/name: town, version: 99.0.0/' "$copy/Chart.yaml"
bash "$checker" "$copy"
