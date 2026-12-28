#!/usr/bin/env bash
set -euo pipefail

fixture=docs/examples/town-accounts-deployment.json
checker=scripts/check-accounts-transport.jq
jq -esf "$checker" "$fixture"

reject_config() {
	local change="$1" expected="$2" deployment output
	deployment=$(jq "$change" "$fixture")
	if output=$(jq -esf "$checker" <<< "$deployment" 2>&1) || [[ "$output" != *"$expected"* ]]; then
		printf 'Expected failure: %s\nActual output: %s\n' "$expected" "$output" >&2
		exit 1
	fi
}

env='.spec.template.spec.containers[0].env'
url="${env}[] | select(.name == \"PESTILENCE_URL\")"
reject_config "($url).value = \"http://accounts-api.example.com:8080\"" 'require an explicit HTTPS PESTILENCE_URL'
reject_config "($url).value = \"https://\$(ACCOUNTS_HOST)\"" 'require an explicit HTTPS PESTILENCE_URL'
reject_config "del($url)" 'requires one explicit PESTILENCE_URL value'
reject_config "($url) |= {name, valueFrom: {configMapKeyRef: {name: \"endpoint\", key: \"url\"}}}" 'requires one explicit PESTILENCE_URL value'
reject_config "$env += [{name: \"PESTILENCE_URL\", value: \"https://other.example.com\"}]" 'requires one explicit PESTILENCE_URL value'
reject_config "(${env}[] | select(.name == \"TOWN_AUTH_MODE\")).value = \"legacy\"" 'Supply the opt-in account workspace configuration'
