#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
chart="$root/helm-charts/falcon-image-analyzer"

failed=0
for mode in deployment daemonset; do
    settings=(--set deployment.enabled=true)
    if [[ "$mode" == daemonset ]]; then
        settings=(--set deployment.enabled=false --set daemonset.enabled=true --set crowdstrikeConfig.agentRuntime=containerd)
    fi
    manifest=$(helm template dns-config "$chart" -f "$chart/ci/cid-values.yaml" \
        --show-only "templates/$mode.yaml" "${settings[@]}" \
        --set 'dnsConfig.options[0].name=ndots' --set-string 'dnsConfig.options[0].value=2')

    if ! grep -Eq '^      dnsConfig:$' <<< "$manifest" ||
       ! grep -Eq '^[[:space:]]+- name: ndots$' <<< "$manifest" ||
       ! grep -Eq '^[[:space:]]+value: "2"$' <<< "$manifest"; then
        printf '%s omitted the requested DNS configuration\n' "$mode" >&2
        failed=1
    else
        printf '%s rendered dnsConfig with the ndots option\n' "$mode"
    fi
done
exit "$failed"
