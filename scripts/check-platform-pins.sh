#!/usr/bin/env bash
set -euo pipefail

chart="${1:?usage: bash scripts/check-platform-pins.sh CHART}"
registry=ghcr.io/gobackto-work

fail() { printf '%s\n' "$*" >&2; exit 1; }

# Helm can render a local subchart without a dependency declaration.
dependencies=$(helm dependency list "$chart")
for component in town pestilence scarab; do
	metadata=$(helm show chart "$chart/charts/$component")
	version=$(awk '$1 == "version:" {print $2}' <<< "$metadata")
	app_version=$(awk '$1 == "appVersion:" {print $2}' <<< "$metadata")
	[[ "$app_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
		fail "$component: appVersion must name a release version"
	awk -v component="$component" -v version="$version" '
		$1 == component { count++; if ($2 == version && $3 == "unpacked") matched++ }
		END { exit !(count == 1 && matched == 1) }
	' <<< "$dependencies" || fail "$component: platform dependency must match chart version $version"
	case "$component" in
	town) town_version=$app_version ;;
	pestilence) pestilence_version=$app_version ;;
	scarab) scarab_version=$app_version ;;
	esac
done
awk 'NR > 1 && NF && $NF != "unpacked" { exit 1 }' <<< "$dependencies" ||
	fail "platform dependency declarations must match unpacked subcharts"

rendered=$(helm template platform "$chart")
check_pin() {
	local component="$1" field="$2" expected="$3" actual
	actual=$(awk -v source="platform/charts/$component/templates/deployment.yaml" -v field="$field" '
		/^---$/ { deployment = 0 }
		/^# Source:/ { deployment = ($3 == source) }
		!deployment { next }
		field == "image" && $1 == "image:" { print $2 }
		$1 == "-" && $2 == "name:" && $3 == field {
			if (getline && $1 == "value:") print $2
		}
	' <<< "$rendered")
	[[ "$actual" == "$expected" || "$actual" == "\"$expected\"" ]] ||
		fail "$component: rendered $field must be $expected"
}

check_pin town image "$registry/town:$town_version"
check_pin pestilence image "$registry/pestilence-control-plane:$pestilence_version"
check_pin pestilence PESTILENCE_AGENT_IMAGE "$registry/scarab-agent:$scarab_version"
check_pin pestilence PESTILENCE_BROKER_IMAGE "$registry/scarab-broker:$scarab_version"

while read -r ref; do
	case "${ref##*/}" in
	*:latest | *:) fail "image is not pinned to a version: $ref" ;;
	*:*) ;;
	*) fail "image is not pinned to a version: $ref" ;;
	esac
done < <(grep -oE "$registry/[A-Za-z0-9._/-]+(:[A-Za-z0-9._-]*)?" <<< "$rendered" | sort -u)
