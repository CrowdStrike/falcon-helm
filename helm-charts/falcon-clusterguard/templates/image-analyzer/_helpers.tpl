{{/* ============================
     IAR (Image Analyzer) helpers
     ============================ */}}

{{/*
IAR-specific name
*/}}
{{- define "falcon-clusterguard.iarName" -}}
{{ printf "%s-iar" (include "falcon-clusterguard.name" . | trunc 59 | trimSuffix "-") }}
{{- end -}}

{{/*
IAR common labels
*/}}
{{- define "falcon-clusterguard.iarLabels" -}}
app.kubernetes.io/component: iar
crowdstrike.com/provider: crowdstrike
helm.sh/chart: {{ include "falcon-clusterguard.chart" . }}
{{ include "falcon-clusterguard.iarSelectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{/*
IAR selector labels — matches the standalone falcon-image-analyzer chart for compatibility
*/}}
{{- define "falcon-clusterguard.iarSelectorLabels" -}}
app: falcon-image-analyzer
app.kubernetes.io/name: {{ include "falcon-clusterguard.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
crowdstrike.com/provider: crowdstrike
{{- end -}}

{{/*
IAR service name — hardcoded to match what the IAR binary expects
*/}}
{{- define "falcon-clusterguard.iarAgentService" -}}
{{- printf "iar-agent-service" -}}
{{- end -}}

{{/*
DNS names for the IAR agent service TLS certificate, as a YAML list (use with fromYamlArray).
Shared by the Helm-generated certificate and the cert-manager Certificate.
*/}}
{{- define "falcon-clusterguard.iarDNSNames" -}}
{{- $ns := include "falcon-clusterguard.namespace" . -}}
{{- $svcName := include "falcon-clusterguard.iarAgentService" . -}}
{{- $fullSvcName := printf "%s.%s.svc" $svcName $ns -}}
{{- $names := list $fullSvcName (printf "%s.cluster.local" $fullSvcName) (printf "%s.%s" $svcName $ns) $svcName -}}
{{- with .Values.imageAnalyzer.iarAgentService.domainName -}}
{{- $names = append $names (printf "%s.%s" $fullSvcName .) -}}
{{- end -}}
{{- $names | toYaml -}}
{{- end -}}

{{/*
ServiceAccount name for the image analyzer. values.yaml sets a fixed default; an empty name falls back
to "<release-fullname>-iar-sa", like the node sensor and clusterguard controller.
*/}}
{{- define "falcon-clusterguard.iarServiceAccountName" -}}
{{- default (printf "%s-iar-sa" (include "falcon-clusterguard.fullname" .)) .Values.imageAnalyzer.serviceAccount.name -}}
{{- end -}}

{{/*
Name of the image analyzer's ClusterRole and ClusterRoleBinding: "<release-fullname>-iar", like the
node sensor and clusterguard controller. They're cluster-scoped, so the release name keeps two FCG
releases from colliding.
*/}}
{{- define "falcon-clusterguard.iarClusterRoleName" -}}
{{- printf "%s-iar" (include "falcon-clusterguard.fullname" .) -}}
{{- end -}}

{{/*
Name of the image analyzer's Azure SecretProviderClass: "<release-fullname>-iar-csi", like the node
sensor and clusterguard controller's "<release-fullname>-csi".
*/}}
{{- define "falcon-clusterguard.iarSecretProviderClassName" -}}
{{- printf "%s-iar-csi" (include "falcon-clusterguard.fullname" .) -}}
{{- end -}}

{{/*
Get the name of the Kubernetes secret created by the CSI driver for IAR.
Derived from secretsStore.secretName when set, so it never collides with the node/controller
secret (falcon-clusterguard.csiSecretName) in the shared namespace. Otherwise
"<release-fullname>-iar-csi", like the node/controller default "<release-fullname>-csi".
*/}}
{{- define "falcon-clusterguard.iarCsiSecretName" -}}
{{- $csiSecretName := .Values.secretsStore.secretName | default .Values.global.secretsStore.secretName -}}
{{- if $csiSecretName -}}
{{- printf "%s-iar" $csiSecretName -}}
{{- else -}}
{{- printf "%s-iar-csi" (include "falcon-clusterguard.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
Returns true when both IAR clientID and clientSecret are provided (chart creates the secret).
*/}}
{{- define "falcon-clusterguard.iarShouldCreateClientCredsInSecret" -}}
{{- $hasClientId := .Values.imageAnalyzer.crowdstrikeConfig.clientID | default "" | trim -}}
{{- $hasClientSecret := .Values.imageAnalyzer.crowdstrikeConfig.clientSecret | default "" | trim -}}
{{- if and $hasClientId $hasClientSecret -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{/*
IAR tmp-volume size from volumes list
*/}}
{{- define "falcon-clusterguard.iarTempVolSize" -}}
{{- range $v := .Values.imageAnalyzer.volumes }}
{{- if eq $v.name "tmp-volume" }}
{{- printf $v.emptyDir.sizeLimit }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Returns true when IAR runs as a socket-mode DaemonSet instead of a watcher Deployment.
*/}}
{{- define "falcon-clusterguard.iarDaemonsetEnabled" -}}
{{- eq (toString .Values.imageAnalyzer.mode) "daemonset" -}}
{{- end -}}

{{/*
IAR container runtime socket (DaemonSet mode). Uses crowdstrikeConfig.agentRuntimeSocket if set,
otherwise the standard socket for crowdstrikeConfig.agentRuntime.
*/}}
{{- define "falcon-clusterguard.iarAgentRuntimeSocket" -}}
{{- $config := .Values.imageAnalyzer.crowdstrikeConfig -}}
{{- if $config.agentRuntimeSocket -}}
{{- $config.agentRuntimeSocket -}}
{{- else -}}
{{- get (dict
      "docker" "unix:///run/docker.sock"
      "containerd" "unix:///run/containerd/containerd.sock"
      "crio" "unix:///run/crio/crio.sock"
      "podman" "unix:///run/podman/podman.sock") ($config.agentRuntime | default "") -}}
{{- end -}}
{{- end -}}

{{/*
IAR host volume mounts for reading images from the container runtime (DaemonSet mode).
CRI-O also needs the node's container storage and configuration.
*/}}
{{- define "falcon-clusterguard.iarRuntimeVolumeMounts" -}}
- name: var-run
  mountPath: {{ include "falcon-clusterguard.iarAgentRuntimeSocket" . | trimPrefix "unix://" }}
{{- if eq .Values.imageAnalyzer.crowdstrikeConfig.agentRuntime "crio" }}
- name: storage
  mountPath: /run/containers/storage
- name: containers
  mountPath: /var/lib/containers
- name: fuse-overlay
  mountPath: /usr/bin/fuse-overlayfs
- name: crio-conf
  mountPath: /etc/containers
{{- end }}
{{- end -}}

{{/*
IAR host volumes backing iarRuntimeVolumeMounts (DaemonSet mode).
*/}}
{{- define "falcon-clusterguard.iarRuntimeVolumes" -}}
- name: var-run
  hostPath:
    path: {{ include "falcon-clusterguard.iarAgentRuntimeSocket" . | trimPrefix "unix://" }}
    type: Socket
{{- if eq .Values.imageAnalyzer.crowdstrikeConfig.agentRuntime "crio" }}
- name: storage
  hostPath:
    path: /run/containers/storage
    type: Directory
- name: containers
  hostPath:
    path: /var/lib/containers
    type: Directory
- name: crio-conf
  hostPath:
    path: /etc/containers
    type: Directory
- name: fuse-overlay
  hostPath:
    path: /usr/bin/fuse-overlayfs
    type: File
{{- end }}
{{- end -}}

{{/*
IAR container security context (DaemonSet mode). Same four keys as the standalone
falcon-image-analyzer chart, with the privileged defaults the runtime socket requires.
Unlike the standalone chart's `| default`, hasKey lets an explicit false take effect.
*/}}
{{- define "falcon-clusterguard.iarDaemonsetSecurityContext" -}}
{{- $securityContext := .Values.imageAnalyzer.securityContext | default dict -}}
privileged: {{ ternary $securityContext.privileged true (hasKey $securityContext "privileged") }}
allowPrivilegeEscalation: {{ ternary $securityContext.allowPrivilegeEscalation true (hasKey $securityContext "allowPrivilegeEscalation") }}
runAsUser: {{ ternary $securityContext.runAsUser 0 (hasKey $securityContext "runAsUser") }}
runAsGroup: {{ ternary $securityContext.runAsGroup 0 (hasKey $securityContext "runAsGroup") }}
{{- end -}}

{{/*
OpenShift createSCC for IAR — false if either chart-level or global disables it.
*/}}
{{- define "falcon-clusterguard.openshiftIARCreateSCC" -}}
{{- and .Values.openshift.createSCC .Values.global.openshift.createSCC -}}
{{- end -}}

{{/*
OpenShift SCC name for IAR. Uses openshift.iarSCCName if set, otherwise "<release-fullname>-iar",
matching the node sensor and clusterguard controller SCCs.
*/}}
{{- define "falcon-clusterguard.iarSCCName" -}}
{{- if .Values.openshift.iarSCCName -}}
{{- .Values.openshift.iarSCCName -}}
{{- else -}}
{{- printf "%s-iar" (include "falcon-clusterguard.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
Validate IAR credential configuration.
The client ID, client secret, and CID must all come from the same source:
  - Helm values: imageAnalyzer.crowdstrikeConfig.clientID/clientSecret + falcon.cid
  - falconSecret: AGENT_CLIENT_ID, AGENT_CLIENT_SECRET, AGENT_CID keys in the existing secret
  - secretsStore: falcon-client-id, falcon-client-secret, falcon-cid secrets in the store
CID-in-values with falconSecret/secretsStore is rejected by validateOneOfFalconCidOrFalconSecret
and the SecretProviderClasses; this helper rejects client credentials in values with either.
*/}}
{{- define "falcon-clusterguard.validateIarCredentials" -}}
{{- $errors := list -}}

{{- /* Exactly one source supplies all IAR credentials: Helm values, falconSecret, or secretsStore. */ -}}
{{- $secretEnabled := include "falcon-clusterguard.falconSecretEnabled" . | eq "true" -}}
{{- $csiEnabled := include "falcon-clusterguard.csiEnabled" . | eq "true" -}}
{{- $hasClientId := ne (.Values.imageAnalyzer.crowdstrikeConfig.clientID | default "" | trim) "" -}}
{{- $hasClientSecret := ne (.Values.imageAnalyzer.crowdstrikeConfig.clientSecret | default "" | trim) "" -}}

{{- if or $secretEnabled $csiEnabled -}}
  {{- $source := ternary "secretsStore (falcon-client-id, falcon-client-secret, falcon-cid)" "falconSecret (AGENT_CLIENT_ID, AGENT_CLIENT_SECRET, AGENT_CID)" $csiEnabled -}}
  {{- if or $hasClientId $hasClientSecret -}}
    {{- $errors = append $errors (printf "imageAnalyzer.crowdstrikeConfig.clientID/clientSecret cannot be set when the IAR credentials come from %s" $source) -}}
  {{- end -}}
{{- else -}}
  {{- if not $hasClientId -}}
    {{- $errors = append $errors "imageAnalyzer.crowdstrikeConfig.clientID is required when falconSecret and secretsStore are not used" -}}
  {{- end -}}
  {{- if not $hasClientSecret -}}
    {{- $errors = append $errors "imageAnalyzer.crowdstrikeConfig.clientSecret is required when falconSecret and secretsStore are not used" -}}
  {{- end -}}
  {{- if not (include "falcon-clusterguard.falconCid" . | trim) -}}
    {{- $errors = append $errors "falcon.cid (or global.falcon.cid) is required when falconSecret and secretsStore are not used" -}}
  {{- end -}}
{{- end -}}

{{- if $errors -}}
{{- fail (printf "IAR credential validation failed:\n  - %s" (join "\n  - " $errors)) -}}
{{- end -}}
{{- end -}}
