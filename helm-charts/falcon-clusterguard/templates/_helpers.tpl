{{/*
Expand the name of the chart.
*/}}
{{- define "falcon-clusterguard.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "falcon-clusterguard.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Cluster Guard controller Deployment name: <name>-controller.
Follows nameOverride; defaults to falcon-clusterguard-controller. The name is truncated before
the suffix is added so the result always ends in -controller and stays within 63 characters.
*/}}
{{- define "falcon-clusterguard.controllerName" -}}
{{- printf "%s-controller" (include "falcon-clusterguard.name" . | trunc 52 | trimSuffix "-") }}
{{- end }}

{{/*
Node sensor DaemonSet name: "<nameOverride>-sensor" when nameOverride is set, otherwise falcon-sensor.
*/}}
{{- define "falcon-clusterguard.nodeDaemonsetName" -}}
{{- if .Values.nameOverride }}
    {{- printf "%s-sensor" (.Values.nameOverride | trunc 56 | trimSuffix "-") }}
{{- else }}
    {{- "falcon-sensor" }}
{{- end }}
{{- end -}}

{{/*
gRPC API service name for the central metadata service.
Hardcoded — always api.<release-namespace>.svc, not user-configurable.
*/}}
{{- define "falcon-clusterguard.apiServiceName" -}}
{{- printf "api.%s.svc" (include "falcon-clusterguard.namespace" .) }}
{{- end -}}

{{/*
Set the webhook name (used in ValidatingWebhookConfiguration)
*/}}
{{- define "falcon-clusterguard.webhookName" -}}
{{ "falcon-kac.crowdstrike.com" }}
{{- end }}

{{/*
DNS names for the admission webhook TLS certificate, as a YAML list (use with fromYamlArray).
Shared by the Helm-generated certificate and the cert-manager Certificate.
*/}}
{{- define "falcon-clusterguard.webhookDNSNames" -}}
{{- $ns := include "falcon-clusterguard.namespace" . -}}
{{- $fullName := printf "webhook.%s.svc" $ns -}}
{{- if .Values.clusterguardController.domainName -}}
{{- $fullName = printf "webhook.%s.svc.%s" $ns .Values.clusterguardController.domainName -}}
{{- end -}}
{{- list $fullName (printf "%s.cluster.local" $fullName) (printf "webhook.%s" $ns) "webhook" | toYaml -}}
{{- end -}}

{{/*
Common name of the node sensor gRPC client certificate (falcon-node-sensor-tls). Shared by the
Helm-generated certificate and the cert-manager Certificate.
*/}}
{{- define "falcon-clusterguard.grpcClientCommonName" -}}
falcon-sensor-client
{{- end -}}

{{/*
SPIFFE ID of the node sensor gRPC client certificate, naming the node sensor ServiceAccount.
*/}}
{{- define "falcon-clusterguard.grpcClientSpiffeID" -}}
{{- printf "spiffe://cluster.local/ns/%s/sa/%s" (include "falcon-clusterguard.namespace" .) (include "falcon-clusterguard.nodeServiceAccountName" .) -}}
{{- end -}}

{{/*
Name of the chart-owned self-signed ClusterIssuer that issues the gRPC mTLS CA when
certManager.enabled=true (cg-controller/certificate.yaml).
*/}}
{{- define "falcon-clusterguard.grpcSelfSignedIssuerName" -}}
{{- printf "%s-grpc-selfsigned" (include "falcon-clusterguard.fullname" .) -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "falcon-clusterguard.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "falcon-clusterguard.labels" -}}
helm.sh/chart: {{ include "falcon-clusterguard.chart" . }}
app.kubernetes.io/component: falcon-clusterguard
app.kubernetes.io/name: {{ include "falcon-clusterguard.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
crowdstrike.com/provider: crowdstrike
{{- end }}

{{/*
Common Node labels
*/}}
{{- define "falcon-clusterguard.nodeLabels" -}}
helm.sh/chart: {{ include "falcon-clusterguard.chart" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
{{ include "falcon-clusterguard.nodeSelectorLabels" . }}
{{- end }}

{{/*
Node specific selector labels (used by the node sensor workloads)
*/}}
{{- define "falcon-clusterguard.nodeSelectorLabels" -}}
app.kubernetes.io/name: {{ include "falcon-clusterguard.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: kernel_sensor
crowdstrike.com/provider: crowdstrike
{{- end }}

{{/*
Node sensor pod label used by the Guardian proxy Service selector.
*/}}
{{- define "falcon-clusterguard.falconSensorAppLabel" -}}
app: falcon-sensor
{{- end }}

{{/*
CG Controller labels with the kac discovery label.
*/}}
{{- define "falcon-clusterguard.cgControllerLabelsWithKacDiscovery" -}}
helm.sh/chart: {{ include "falcon-clusterguard.chart" . }}
{{ include "falcon-clusterguard.kacDiscoveryLabel" . }}
app.kubernetes.io/component: fcg-controller
app.kubernetes.io/name: {{ include "falcon-clusterguard.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
{{- end }}

{{/*
KAC discovery label. The `app: falcon-kac` label is necessary for IAR to discover the KAC webhook service and cert.
*/}}
{{- define "falcon-clusterguard.kacDiscoveryLabel" -}}
app: falcon-kac
{{- end }}

{{/*
Common CG Controller labels
*/}}
{{- define "falcon-clusterguard.cgControllerLabels" -}}
helm.sh/chart: {{ include "falcon-clusterguard.chart" . }}
app.kubernetes.io/name: {{ include "falcon-clusterguard.name" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
{{ include "falcon-clusterguard.cgControllerSelectorLabels" . }}
{{- end }}

{{/*
CG Controller specific selector labels (used by the cg-controller workloads)
*/}}
{{- define "falcon-clusterguard.cgControllerSelectorLabels" -}}
app: falcon-clusterguard-controller
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: fcg-controller
crowdstrike.com/provider: crowdstrike
{{- end }}

{{/*
ServiceAccount name for the node sensor DaemonSet (privileged; bound to node SCC on OpenShift)
*/}}
{{- define "falcon-clusterguard.nodeServiceAccountName" -}}
{{- default (printf "%s-node-sensor-sa" (include "falcon-clusterguard.fullname" .)) .Values.nodeSensor.serviceAccount.name }}
{{- end }}

{{/*
ServiceAccount name for the clusterguard controller Deployment (restricted; no host access)
*/}}
{{- define "falcon-clusterguard.clusterServiceAccountName" -}}
{{- default (printf "%s-controller-sa" (include "falcon-clusterguard.fullname" .)) .Values.clusterguardController.serviceAccount.name }}
{{- end }}

{{/*
Build the unified FCG image reference. Digest takes precedence over tag.
*/}}
{{- define "falcon-clusterguard.image" -}}
{{- if .Values.image.digest -}}
{{- printf "%s@%s" .Values.image.repository .Values.image.digest -}}
{{- else -}}
{{- printf "%s:%s" .Values.image.repository .Values.image.tag -}}
{{- end -}}
{{- end -}}

{{/*
PriorityClass name for the node DaemonSet
*/}}
{{- define "falcon-clusterguard.priorityClassName" -}}
{{- printf "%s" .Values.nodeSensor.daemonset.priorityClassName -}}
{{- if not .Values.nodeSensor.daemonset.priorityClassName -}}
{{- printf "%s" "falcon-clusterguard-node-security-critical" -}}
{{- end -}}
{{- end -}}

{{/*
DaemonSet resource block (GKE Autopilot enforces minimum defaults)
*/}}
{{- define "falcon-clusterguard.daemonsetResources" -}}
{{- if .Values.gke.autopilot -}}
resources:
  {{- if (.Values.nodeSensor.daemonset.resources | default dict).limits }}
  limits:
    cpu: {{ (.Values.nodeSensor.daemonset.resources.limits | default dict).cpu | default "750m" }}
    memory: {{ (.Values.nodeSensor.daemonset.resources.limits | default dict).memory | default "1.5Gi" }}
    ephemeral-storage: {{ (index (.Values.nodeSensor.daemonset.resources.limits | default dict) "ephemeral-storage") | default "100Mi" }}
  {{- else }}
  limits:
    cpu: 750m
    memory: 1.5Gi
    ephemeral-storage: 100Mi
  {{- end }}
  {{- if (.Values.nodeSensor.daemonset.resources | default dict).requests }}
  requests:
    cpu: {{ (.Values.nodeSensor.daemonset.resources.requests | default dict).cpu | default "750m" }}
    ephemeral-storage: {{ (index (.Values.nodeSensor.daemonset.resources.requests | default dict) "ephemeral-storage") | default "100Mi" }}
    memory: {{ (.Values.nodeSensor.daemonset.resources.requests | default dict).memory | default "1.5Gi" }}
  {{- else }}
  requests:
    cpu: 750m
    memory: 1.5Gi
    ephemeral-storage: 100Mi
  {{- end }}
{{- else -}}
{{- if .Values.nodeSensor.daemonset.resources -}}
resources:
{{- toYaml .Values.nodeSensor.daemonset.resources | trim | nindent 2 -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Convert a Kubernetes CPU quantity (250m, 1, 1.5, or a number) to millicores.
Takes a dict with "quantity" and "path" (the values path, used in error messages).
*/}}
{{- define "falcon-clusterguard.cpuMillicores" -}}
{{- $q := .quantity -}}
{{- if kindIs "string" $q -}}
  {{- if not (regexMatch "^([0-9]+(\\.[0-9]+)?|\\.[0-9]+)m?$" $q) -}}
  {{- fail (printf "%s: invalid CPU quantity %q. Use millicores (e.g. 250m) or cores (e.g. 1)." .path $q) -}}
  {{- end -}}
  {{- if hasSuffix "m" $q -}}
  {{- trimSuffix "m" $q | float64 -}}
  {{- else -}}
  {{- mulf ($q | float64) 1000 -}}
  {{- end -}}
{{- else -}}
{{- mulf ($q | float64) 1000 -}}
{{- end -}}
{{- end -}}

{{/*
Convert a Kubernetes memory quantity (512Mi, 1.5Gi, 600M, or a number of bytes) to bytes.
Takes a dict with "quantity" and "path" (the values path, used in error messages).
*/}}
{{- define "falcon-clusterguard.memoryBytes" -}}
{{- $q := .quantity -}}
{{- if kindIs "string" $q -}}
  {{- $units := dict "" 1 "k" 1000 "M" 1000000 "G" 1000000000 "T" 1000000000000 "P" 1000000000000000 "E" 1000000000000000000 "Ki" 1024 "Mi" 1048576 "Gi" 1073741824 "Ti" 1099511627776 "Pi" 1125899906842624 "Ei" 1152921504606846976 -}}
  {{- $num := regexFind "^([0-9]+(\\.[0-9]+)?|\\.[0-9]+)" $q -}}
  {{- $unit := trimPrefix $num $q -}}
  {{- if or (not $num) (not (hasKey $units $unit)) -}}
  {{- fail (printf "%s: invalid memory quantity %q. Use a number with an optional unit (e.g. 512Mi, 1.5Gi)." .path $q) -}}
  {{- end -}}
  {{- mulf ($num | float64) (get $units $unit) -}}
{{- else -}}
{{- $q | float64 -}}
{{- end -}}
{{- end -}}

{{/*
Validate that nodeSensor.daemonset.resources requests and limits meet the node sensor minimums:
250m CPU and 512Mi memory. Unset values are not checked.
*/}}
{{- define "falcon-clusterguard.validateDaemonsetResources" -}}
{{- $resources := .Values.nodeSensor.daemonset.resources | default dict -}}
{{- range $type := list "requests" "limits" -}}
{{- $r := index $resources $type | default dict -}}
{{- $cpu := index $r "cpu" -}}
{{- if not (kindIs "invalid" $cpu) -}}
  {{- $path := printf "nodeSensor.daemonset.resources.%s.cpu" $type -}}
  {{- $millicores := include "falcon-clusterguard.cpuMillicores" (dict "quantity" $cpu "path" $path) | float64 -}}
  {{- if lt $millicores 250.0 -}}
  {{- fail (printf "%s must be at least 250m, got %v" $path $cpu) -}}
  {{- end -}}
{{- end -}}
{{- $memory := index $r "memory" -}}
{{- if not (kindIs "invalid" $memory) -}}
  {{- $path := printf "nodeSensor.daemonset.resources.%s.memory" $type -}}
  {{- $bytes := include "falcon-clusterguard.memoryBytes" (dict "quantity" $memory "path" $path) | float64 -}}
  {{- if lt $bytes 536870912.0 -}}
  {{- fail (printf "%s must be at least 512Mi, got %v" $path $memory) -}}
  {{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Validate the node sensor values that the GKE Autopilot WorkloadAllowlist lists with fixed values. Any other
value fails the install, instead of GKE Autopilot rejecting the DaemonSet.
*/}}
{{- define "falcon-clusterguard.validateGkeAutopilotValues" -}}
{{- if .Values.gke.autopilot -}}
  {{- $falconSecretName := include "falcon-clusterguard.falconSecretName" . -}}
  {{- if and (include "falcon-clusterguard.falconSecretEnabled" . | eq "true") (not (has $falconSecretName (list "falcon-clusterguard-secret" "falcon-node-sensor-secret"))) -}}
  {{- fail "falconSecret.secretName must be \"falcon-clusterguard-secret\" when GKE Autopilot is enabled" -}}
  {{- end -}}
  {{- if .Values.nodeSensor.guardian.proxy.enabled -}}
    {{- if ne .Values.nodeSensor.guardian.proxy.tlsSecretName "falcon-proxy-tls" -}}
    {{- fail "nodeSensor.guardian.proxy.tlsSecretName must be \"falcon-proxy-tls\" when GKE Autopilot is enabled" -}}
    {{- end -}}
    {{- if ne (toString .Values.nodeSensor.guardian.proxy.port) "48080" -}}
    {{- fail "nodeSensor.guardian.proxy.port must be 48080 when GKE Autopilot is enabled" -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- end -}}

{{/*
Init container args for the node daemonset (falconstore setup + cluster-id configure)
*/}}
{{- define "falcon-clusterguard.nodeInitArgs" -}}
args:
  - '-c'
  - >-
      set -e;
      if [ ! -f /opt/CrowdStrike/falcon-daemonset-init ]; then
      echo "Error: This is not a falcon cluster guard image";
      exit 1;
      fi;
      echo "Running /opt/CrowdStrike/falcon-daemonset-init -i";
      /opt/CrowdStrike/falcon-daemonset-init -i;
      echo "Running /opt/CrowdStrike/configure-cluster-id";
      /opt/CrowdStrike/configure-cluster-id;
{{- end -}}

{{/*
ConfigMap name for the node sensor DaemonSet.
Fixed name — required by GKE Autopilot WorkloadAllowlist and matches the reference manifest.
*/}}
{{- define "falcon-clusterguard.nodeConfigMapName" -}}
{{- printf "falcon-sensor-config" -}}
{{- end -}}

{{/*
ConfigMap name for the clusterguard controller Deployment.
*/}}
{{- define "falcon-clusterguard.cgControllerConfigMapName" -}}
{{- printf "falcon-clusterguard-config" -}}
{{- end -}}

{{/*
GKE WorkloadAllowlist label for the deploy DaemonSet
*/}}
{{- define "falcon-clusterguard.workloadDeployAllowlistLabel" -}}
{{- if and .Values.gke.autopilot .Values.nodeSensor.enabled .Values.gke.deployAllowListVersion -}}
{{- printf "cloud.google.com/matching-allowlist: \"crowdstrike-falconsensor-deploy-allowlist-%s\"" .Values.gke.deployAllowListVersion -}}
{{- end -}}
{{- end -}}

{{/*
GKE WorkloadAllowlist label for the cleanup DaemonSet
*/}}
{{- define "falcon-clusterguard.workloadCleanupAllowlistLabel" -}}
{{- if and .Values.gke.autopilot .Values.nodeSensor.enabled .Values.gke.cleanupAllowListVersion -}}
{{- printf "cloud.google.com/matching-allowlist: \"crowdstrike-falconsensor-cleanup-allowlist-%s\"" .Values.gke.cleanupAllowListVersion -}}
{{- end -}}
{{- end -}}

{{/*
Service account name used by the node cleanup DaemonSet (cleanupOnly)
*/}}
{{- define "falcon-clusterguard.cleanupServiceAccountName" -}}
{{- printf "%s-node-cleanup" (include "falcon-clusterguard.nodeServiceAccountName" .) -}}
{{- end -}}

{{/*
Return namespace based on .Values.namespaceOverride or Release.Namespace
namespaceOverride should only be used when installing falcon-clusterguard as a subchart.
*/}}
{{- define "falcon-clusterguard.namespace" -}}
{{- if .Values.namespaceOverride -}}
{{- .Values.namespaceOverride -}}
{{- else -}}
{{- .Release.Namespace -}}
{{- end -}}
{{- end -}}

{{/*
On OpenShift, the comma-separated names of the cluster's namespaces that start with "openshift"
(excluded from the webhooks by webhookExcludedNamespaces). Empty elsewhere, and in helm template.
*/}}
{{- define "falcon-clusterguard.openshiftNamespaces" -}}
{{- $names := list -}}
{{- if .Capabilities.APIVersions.Has "security.openshift.io/v1" -}}
{{- range $namespace := (lookup "v1" "Namespace" "" "").items -}}
{{- if hasPrefix "openshift" $namespace.metadata.name -}}
{{- $names = append $names $namespace.metadata.name -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- join "," $names -}}
{{- end -}}

{{/*
Namespaces the admission webhooks skip, as a YAML list: the install namespace, the Kubernetes and
Falcon system namespaces, clusterguardController.webhook.disableNamespaces, and the OpenShift system
namespaces. Duplicates and empty entries are removed, keeping the first occurrence's position.
*/}}
{{- define "falcon-clusterguard.webhookExcludedNamespaces" -}}
{{- $namespaces := list (include "falcon-clusterguard.namespace" .) "kube-system" "kube-public" "falcon-system" "falcon-kubernetes-protection" "falcon-platform" -}}
{{- range splitList "," (.Values.clusterguardController.webhook.disableNamespaces | default "") -}}
{{- $namespaces = append $namespaces (trim .) -}}
{{- end -}}
{{- range splitList "," (include "falcon-clusterguard.openshiftNamespaces" .) -}}
{{- $namespaces = append $namespaces . -}}
{{- end -}}
{{- without $namespaces "" | uniq | toYaml -}}
{{- end -}}

{{/*
Generate the __CS_* env vars for the watcher/metadata containers.
Reads .Values.clusterguardController.visibility.* with safe defaults if values are missing.
*/}}
{{- define "falcon-clusterguard.generateWatcherEnvVars" -}}
{{- $snapshotsEnabled := true -}}
{{- $snapshotInterval := "22h" -}}
{{- $watcherEnabled := true -}}
{{- $configMapEnabled := true -}}
{{- if .Values.clusterguardController.visibility -}}
{{- if .Values.clusterguardController.visibility.resourceSnapshots -}}
  {{- if ne .Values.clusterguardController.visibility.resourceSnapshots.enabled nil -}}
  {{ $snapshotsEnabled = .Values.clusterguardController.visibility.resourceSnapshots.enabled -}}
  {{- end -}}
  {{- if .Values.clusterguardController.visibility.resourceSnapshots.interval -}}
  {{ $snapshotInterval = .Values.clusterguardController.visibility.resourceSnapshots.interval -}}
  {{- end -}}
{{- end -}}
{{- if .Values.clusterguardController.visibility.resourceWatcher -}}
  {{- if ne .Values.clusterguardController.visibility.resourceWatcher.enabled nil -}}
  {{ $watcherEnabled = .Values.clusterguardController.visibility.resourceWatcher.enabled -}}
  {{- end -}}
{{- end -}}
{{- if .Values.clusterguardController.visibility.resourceConfigMap -}}
  {{- if ne .Values.clusterguardController.visibility.resourceConfigMap.enabled nil -}}
  {{ $configMapEnabled = .Values.clusterguardController.visibility.resourceConfigMap.enabled -}}
  {{- end -}}
{{- end -}}
{{- end -}}
__CS_SNAPSHOTS_ENABLED: {{ $snapshotsEnabled | toString | quote }}
__CS_SNAPSHOT_INTERVAL: {{ $snapshotInterval | toString | quote }}
__CS_WATCH_EVENTS_ENABLED: {{ $watcherEnabled | toString | quote }}
__CS_VISIBILITY_CONFIGMAPS_ENABLED: {{ $configMapEnabled | toString | quote }}
{{- end -}}

{{/*
Disable the cluster guard controller, which disables K8s metadata collection and degrades node sensor visibility.
Always true with cleanupOnly, which deploys only the node cleanup DaemonSet.
*/}}
{{- define "falcon-clusterguard.clusterGuardDisabled" -}}
{{- if or .Values.cleanupOnly (eq .Values.clusterguardController.disableClusterGuardController "I understand this disables K8s metadata collection and degrades node sensor visibility") -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{/*
Node sensor enabled: true when nodeSensor.enabled is set, and false with cleanupOnly.
*/}}
{{- define "falcon-clusterguard.nodeSensorEnabled" -}}
{{- and .Values.nodeSensor.enabled (not .Values.cleanupOnly) -}}
{{- end -}}

{{/*
Helm tests enabled: true when testing.enabled is set, and false with cleanupOnly. The tests check FCG workloads,
which cleanupOnly does not deploy.
*/}}
{{- define "falcon-clusterguard.testingEnabled" -}}
{{- and .Values.testing.enabled (not .Values.cleanupOnly) -}}
{{- end -}}

{{/*
Image analyzer enabled: true when imageAnalyzer.enabled is set, and false with cleanupOnly.
*/}}
{{- define "falcon-clusterguard.imageAnalyzerEnabled" -}}
{{- and .Values.imageAnalyzer.enabled (not .Values.cleanupOnly) -}}
{{- end -}}

{{/*
Admission control enabled? True if both cluster AND admissionControl are enabled.
*/}}
{{- define "falcon-clusterguard.admissionControlEnabled" -}}
{{- if and (eq (include "falcon-clusterguard.clusterGuardDisabled" .) "false") .Values.clusterguardController.admissionControl.enabled -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{/*
Validate high level FCG components are configured properly
*/}}
{{- define "falcon-clusterguard.validateValues" -}}
{{- if and (eq (include "falcon-clusterguard.clusterGuardDisabled" .) "true") (not .Values.nodeSensor.enabled) }}
    {{ fail "Error: at least one of Node Sensor or Cluster Guard must be enabled." }}
{{- end }}

{{- if and (eq (include "falcon-clusterguard.clusterGuardDisabled" .) "true") .Values.clusterguardController.admissionControl.enabled }}
    {{ fail "Error: clusterguardController.admissionControl.enabled cannot be true when cluster guard is disabled. Cluster Guard is required for the admission controller." }}
{{- end }}

{{- if and (not .Values.image.tag) (not .Values.image.digest) }}
    {{ fail "Error: image.tag or image.digest must be set." }}
{{- end }}

{{- if lt (int .Values.clusterguardController.certExpiration) 1 }}
    {{ fail "Error: clusterguardController.certExpiration must be at least 1 day. A value of 0 renders certificates that are already expired." }}
{{- end }}

{{- if and .Values.imageAnalyzer.enabled (lt (int .Values.imageAnalyzer.iarAgentService.certExpiration) 1) }}
    {{ fail "Error: imageAnalyzer.iarAgentService.certExpiration must be at least 1 day. A value of 0 renders certificates that are already expired." }}
{{- end }}
{{- end -}}

{{/*
Get Falcon CID from the deprecated inline values (falcon.cid or global.falcon.cid). These values are not in
values.yaml, so every lookup is nil-safe.
*/}}
{{- define "falcon-clusterguard.falconCid" -}}
{{- $cid := (.Values.falcon).cid -}}
{{- $globalCid := ((.Values.global).falcon).cid -}}
{{- if and $globalCid (not $cid) -}}
{{- $globalCid -}}
{{- else -}}
{{- $cid | default "" -}}
{{- end -}}
{{- end -}}

{{/*
Name of the Secret the chart creates for the Falcon credentials set with the deprecated inline values. The node
sensor DaemonSet loads it, so on GKE Autopilot it takes the name the WorkloadAllowlist accepts.
*/}}
{{- define "falcon-clusterguard.inlineFalconSecretName" -}}
{{- if .Values.gke.autopilot -}}
falcon-clusterguard-secret
{{- else -}}
{{- printf "%s-falcon-secret" (include "falcon-clusterguard.fullname" . | trunc 49 | trimSuffix "-") -}}
{{- end -}}
{{- end -}}

{{/*
Returns true when the chart creates the inline Falcon Secret: falconSecret is not used, and the deprecated
falcon.cid, global.falcon.cid, or falcon.provisioning_token is set. With secretsStore, the CSI env entries
take precedence over the Secret's keys.
*/}}
{{- define "falcon-clusterguard.inlineFalconSecretEnabled" -}}
{{- if and (or (include "falcon-clusterguard.falconCid" .) (.Values.falcon).provisioning_token) (not (include "falcon-clusterguard.falconSecretEnabled" . | eq "true")) -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{/*
Deprecated inline credential values that are set, one "<value>: <replacement>" line each. NOTES.txt warns about
each one. The values still work, but Helm stores release values unencrypted.
*/}}
{{- define "falcon-clusterguard.deprecatedInlineCredentials" -}}
{{- $set := list -}}
{{- if (.Values.falcon).cid -}}{{- $set = append $set "falcon.cid: set FALCONCTL_OPT_CID in the falconSecret Secret, or use secretsStore" -}}{{- end -}}
{{- if (.Values.falcon).provisioning_token -}}{{- $set = append $set "falcon.provisioning_token: set FALCONCTL_OPT_PROVISIONING_TOKEN in the falconSecret Secret, or use secretsStore" -}}{{- end -}}
{{- if ((.Values.global).falcon).cid -}}{{- $set = append $set "global.falcon.cid: set FALCONCTL_OPT_CID in the global.falconSecret Secret, or use global.secretsStore" -}}{{- end -}}
{{- if (.Values.imageAnalyzer.crowdstrikeConfig).clientID -}}{{- $set = append $set "imageAnalyzer.crowdstrikeConfig.clientID: set AGENT_CLIENT_ID in the falconSecret Secret, or use secretsStore" -}}{{- end -}}
{{- if (.Values.imageAnalyzer.crowdstrikeConfig).clientSecret -}}{{- $set = append $set "imageAnalyzer.crowdstrikeConfig.clientSecret: set AGENT_CLIENT_SECRET in the falconSecret Secret, or use secretsStore" -}}{{- end -}}
{{- if .Values.image.registryConfigJSON -}}{{- $set = append $set "image.registryConfigJSON: create a docker-registry Secret and set image.pullSecret" -}}{{- end -}}
{{- if ((.Values.global).containerRegistry).configJSON -}}{{- $set = append $set "global.containerRegistry.configJSON: create a docker-registry Secret and set global.containerRegistry.pullSecret" -}}{{- end -}}
{{- join "\n" $set -}}
{{- end -}}

{{/*
FALCONCTL_OPT_* ConfigMap entries for a given FCG component. falcon.trace, falcon.feature, and
falcon.tags can be overridden per component in <component>.falcon; the other falcon.* options are shared.
Usage: include "falcon-clusterguard.falconctlOptions" (dict "root" . "component" .Values.nodeSensor)
*/}}
{{- define "falcon-clusterguard.falconctlOptions" -}}
{{- /* The CID and provisioning token are credentials, so they never reach a ConfigMap. */ -}}
{{- $options := omit .root.Values.falcon "cid" "provisioning_token" -}}
{{- range $key, $value := pick ((.component).falcon | default dict) "trace" "feature" "tags" -}}
{{- if or $value (eq ($value | toString) "false") -}}
{{- $_ := set $options $key $value -}}
{{- end -}}
{{- end -}}
{{- range $key, $value := $options }}
{{- if or $value (eq ($value | toString) "false") }}
FALCONCTL_OPT_{{ $key | upper }}: {{ $value | quote }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Check if Falcon secret is enabled — true if either chart-level or global is true.
*/}}
{{- define "falcon-clusterguard.falconSecretEnabled" -}}
{{- or .Values.global.falconSecret.enabled .Values.falconSecret.enabled -}}
{{- end -}}

{{/*
Get Falcon secret name
*/}}
{{- define "falcon-clusterguard.falconSecretName" -}}
{{- if and .Values.global.falconSecret.secretName (not .Values.falconSecret.secretName) -}}
{{- .Values.global.falconSecret.secretName -}}
{{- else -}}
{{- .Values.falconSecret.secretName | default "" -}}
{{- end -}}
{{- end -}}

{{/*
Validate the Falcon credentials have exactly one source. The error names only falconSecret and secretsStore:
the inline falcon.cid still works but is deprecated.
*/}}
{{- define "falcon-clusterguard.validateOneOfFalconCidOrFalconSecret" -}}
{{- $hasCid := include "falcon-clusterguard.falconCid" . -}}
{{- $secretEnabled := (include "falcon-clusterguard.falconSecretEnabled" . | eq "true") -}}
{{- $hasSecret := include "falcon-clusterguard.falconSecretName" . -}}
{{- $csiEnabled := (include "falcon-clusterguard.csiEnabled" . | eq "true") -}}

{{- if and (not $hasCid) (or (not $secretEnabled) (not $hasSecret)) (not $csiEnabled) -}}
{{- fail "Falcon credentials must come from a self-managed secret. Set falconSecret.enabled=true and falconSecret.secretName to an existing Secret with FALCONCTL_OPT_CID, or configure secretsStore. See \"Using Existing Kubernetes Secrets\" in the chart README." }}
{{- end -}}

{{- if and ($hasCid) ($secretEnabled) -}}
{{- fail "Cannot use both falcon.cid and falconSecret" }}
{{- end -}}
{{- end -}}

{{/*
Get container registry pull secret name
*/}}
{{- define "falcon-clusterguard.imagePullSecret" -}}
{{- if and .Values.global.containerRegistry.pullSecret (not .Values.image.pullSecret) -}}
{{- .Values.global.containerRegistry.pullSecret -}}
{{- else -}}
{{- .Values.image.pullSecret | default "" -}}
{{- end -}}
{{- end -}}

{{/*
Get container registry config JSON from the deprecated image.registryConfigJSON or
global.containerRegistry.configJSON. These values are not in values.yaml, so every lookup is nil-safe.
*/}}
{{- define "falcon-clusterguard.registryConfigJson" -}}
{{- $globalConfigJson := ((.Values.global).containerRegistry).configJSON -}}
{{- if and $globalConfigJson (not .Values.image.registryConfigJSON) -}}
{{- $globalConfigJson -}}
{{- else -}}
{{- .Values.image.registryConfigJSON | default "" -}}
{{- end -}}
{{- end -}}

{{/*
Name of the image pull Secret the chart creates from the registry config JSON.
Used by the Secret itself and by every workload that pulls the FCG image.
*/}}
{{- define "falcon-clusterguard.pullSecretName" -}}
{{- printf "%s-pull-secret" (include "falcon-clusterguard.fullname" .) -}}
{{- end -}}

{{/*
Validate IAR workload mode settings.
*/}}
{{- define "falcon-clusterguard.validateIarMode" -}}
{{- $imageAnalyzer := .Values.imageAnalyzer }}
{{- $errors := list -}}

{{- if not (has $imageAnalyzer.mode (list "deployment" "daemonset")) -}}
    {{- $errors = append $errors (printf "imageAnalyzer.mode must be deployment or daemonset, got %q" (toString $imageAnalyzer.mode)) -}}
{{- else if eq (toString $imageAnalyzer.mode) "daemonset" -}}
    {{- if not (has $imageAnalyzer.crowdstrikeConfig.agentRuntime (list "docker" "containerd" "crio" "podman")) -}}
        {{- $errors = append $errors "imageAnalyzer.crowdstrikeConfig.agentRuntime must be docker, containerd, crio, or podman when imageAnalyzer.mode is daemonset" -}}
    {{- end -}}
{{- end -}}

{{- if $errors -}}
    {{- fail (printf "IAR mode validation failed:\n  - %s" (join "\n  - " $errors)) -}}
{{- end -}}
{{- end -}}

{{/*
Get the name of the Kubernetes secret created by the CSI driver.
*/}}
{{- define "falcon-clusterguard.csiSecretName" -}}
{{- $csiSecretName := .Values.secretsStore.secretName | default .Values.global.secretsStore.secretName -}}
{{- if $csiSecretName -}}
{{- $csiSecretName -}}
{{- else -}}
{{- printf "%s-csi" (include "falcon-clusterguard.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
Returns true when Secrets Store CSI is enabled.
Component-level setting overrides global.
*/}}
{{- define "falcon-clusterguard.csiEnabled" -}}
{{- if eq .Values.secretsStore.enabled false -}}
{{- /* Explicitly disabled at chart level — don't check global */ -}}
{{- else if or .Values.secretsStore.enabled .Values.global.secretsStore.enabled -}}
true
{{- end -}}
{{- end -}}

{{/*
Returns the effective CSI provider (chart-level overrides global).
*/}}
{{- define "falcon-clusterguard.csiProvider" -}}
{{- .Values.secretsStore.provider | default .Values.global.secretsStore.provider -}}
{{- end -}}

{{/*
Container env entries that read FALCONCTL_OPT_* from the CSI-synced secret.
Used by every node sensor and clusterguard controller container when Secrets Store CSI is enabled.
*/}}
{{- define "falcon-clusterguard.csiEnvVars" -}}
- name: FALCONCTL_OPT_CID
  valueFrom:
    secretKeyRef:
      name: {{ include "falcon-clusterguard.csiSecretName" . }}
      key: FALCONCTL_OPT_CID
      optional: true
{{- if .Values.secretsStore.provisioningTokenSecretName }}
- name: FALCONCTL_OPT_PROVISIONING_TOKEN
  valueFrom:
    secretKeyRef:
      name: {{ include "falcon-clusterguard.csiSecretName" . }}
      key: FALCONCTL_OPT_PROVISIONING_TOKEN
      optional: true
{{- end }}
{{- end -}}

{{/*
OpenShift SCC name for the node sensor DaemonSet (privileged SCC)
*/}}
{{- define "falcon-clusterguard.nodeSccName" -}}
{{- if .Values.openshift.nodeSCCName -}}
{{- .Values.openshift.nodeSCCName -}}
{{- else -}}
{{- printf "%s-node-sensor" (include "falcon-clusterguard.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
OpenShift SCC name for the clusterguard controller Deployment (hostNetwork SCC)
*/}}
{{- define "falcon-clusterguard.cgControllerSccName" -}}
{{- if .Values.openshift.cgControllerSCCName -}}
{{- .Values.openshift.cgControllerSCCName -}}
{{- else -}}
{{- printf "%s-controller" (include "falcon-clusterguard.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
OpenShift mode enabled — true if either chart-level or global is true.
*/}}
{{- define "falcon-clusterguard.openshiftEnabled" -}}
{{- or .Values.openshift.enabled .Values.global.openshift.enabled -}}
{{- end -}}

{{/*
OpenShift node createSCC — false if either chart-level or global disables it.
*/}}
{{- define "falcon-clusterguard.openshiftNodeCreateSCC" -}}
{{- and (or .Values.openshift.enabled .Values.global.openshift.enabled) .Values.openshift.createSCC .Values.global.openshift.createSCC -}}
{{- end -}}

{{/*
OpenShift clusterguard controller createSCC — requires openshift enabled, createSCC, and clusterguardController.hostNetwork.
*/}}
{{- define "falcon-clusterguard.openshiftCgControllerCreateSCC" -}}
{{- and (or .Values.openshift.enabled .Values.global.openshift.enabled) .Values.openshift.createSCC .Values.global.openshift.createSCC .Values.clusterguardController.hostNetwork -}}
{{- end -}}

{{/*
HELM_CHART value
Use global.helmChart (set by a parent umbrella chart) when present so the value reflects the
top-level chart identity rather than this subchart.
*/}}
{{- define "falcon-clusterguard.helmChart" -}}
{{- if .Values.global.helmChart -}}
{{- .Values.global.helmChart -}}
{{- else -}}
{{- include "falcon-clusterguard.chart" . -}}
{{- end -}}
{{- end -}}

{{/*
Labels for test pods/resources
*/}}
{{- define "falcon-clusterguard.testLabels" -}}
helm.sh/chart: {{ include "falcon-clusterguard.chart" . }}
app.kubernetes.io/component: test
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
{{- end -}}
