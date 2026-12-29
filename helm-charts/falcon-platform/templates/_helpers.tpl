{{/* Expand the name of the chart */}}
{{- define "falcon-platform.name" -}}
{{- .Chart.Name }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "falcon-platform.fullname" -}}
{{- $name := .Chart.Name }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}

{{/* Create chart name and version as used by the chart label */}}
{{- define "falcon-platform.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/* Common labels */}}
{{- define "falcon-platform.labels" -}}
helm.sh/chart: {{ include "falcon-platform.chart" . }}
{{ include "falcon-platform.selectorLabels" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
crowdstrike.com/provider: crowdstrike
{{- end }}

{{/* Selector labels */}}
{{- define "falcon-platform.selectorLabels" -}}
app.kubernetes.io/name: {{ include "falcon-platform.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/* Component namespaces */}}
{{- define "falcon-platform.componentNamespaces" -}}
{{- $namespaces := list -}}
{{- if and (index .Values "falcon-clusterguard").enabled (index .Values "falcon-clusterguard").namespaceOverride -}}
{{- $namespaces = append $namespaces (index .Values "falcon-clusterguard").namespaceOverride -}}
{{- end -}}
{{- if and (index .Values "falcon-sensor").enabled (index .Values "falcon-sensor").namespaceOverride -}}
{{- $namespaces = append $namespaces (index .Values "falcon-sensor").namespaceOverride -}}
{{- end -}}
{{- $namespaces | uniq | join "," -}}
{{- end }}

{{/* Returns "true" when the clusterguard controller Deployment is disabled via the acknowledgement string */}}
{{- define "falcon-platform.clusterGuardDisabled" -}}
{{- $fcg := index .Values "falcon-clusterguard" -}}
{{- if eq (($fcg.clusterguardController).disableClusterGuardController | default "") "I understand this disables K8s metadata collection and degrades node sensor visibility" -}}
true
{{- else -}}
false
{{- end -}}
{{- end }}

{{/*
Full name of the falcon-clusterguard subchart, for NOTES.txt. Matches falcon-clusterguard.fullname.
*/}}
{{- define "falcon-platform.fcgFullname" -}}
{{- $fcg := index .Values "falcon-clusterguard" -}}
{{- if $fcg.fullnameOverride -}}
{{- $fcg.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := $fcg.nameOverride | default "falcon-clusterguard" -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Fail when the values configure a sensor LTS component, which falcon-platform 2.0.0 does not support.
This stops an unintended upgrade so the LTS sensors aren't removed without warning.
*/}}
{{- define "falcon-platform.validateNoLTSComponents" -}}
{{- $problems := list -}}
{{- range $chart := list "falcon-kac" "falcon-image-analyzer" -}}
  {{- if hasKey $.Values $chart -}}
    {{- $problems = append $problems (printf "Remove the entire %s block, including %s.enabled" $chart $chart) -}}
  {{- end -}}
{{- end -}}
{{- if ((index .Values "falcon-sensor").node).enabled -}}
  {{- $problems = append $problems "Remove falcon-sensor.node.enabled, or set it to false. FCG runs the node sensor" -}}
{{- end -}}
{{- if $problems -}}
{{- fail (printf `

falcon-platform 2.0.0 no longer deploys falcon-kac, falcon-image-analyzer, or the falcon-sensor node sensor, so your values can't contain them:
  - %s
To keep the LTS sensors instead, stay on falcon-platform 1.5.x:
  helm upgrade %s crowdstrike/falcon-platform --version "~1.5" -n %s ...
To move to Falcon Cluster Guard, migrate your values with scripts/migration/migrate-to-fcg.py.
See "Migrating to Falcon Cluster Guard (FCG)" in the falcon-platform README.` (join "\n  - " $problems) .Release.Name .Release.Namespace) -}}
{{- end -}}
{{- end }}

{{/*
Fail when falcon-sensor is enabled without the Falcon Container sensor. Node mode isn't supported, so
falcon-sensor.enabled=true deploys nothing unless falcon-sensor.container.enabled is also true. Runs
after validateNoLTSComponents, so node mode gets the LTS error.
*/}}
{{- define "falcon-platform.validateContainerSensorEnabled" -}}
{{- $sensor := index .Values "falcon-sensor" -}}
{{- if and $sensor.enabled (not ($sensor.container).enabled) -}}
{{- fail "falcon-sensor.enabled=true deploys no sensor: set falcon-sensor.container.enabled=true to deploy the Falcon Container sensor, or set falcon-sensor.enabled=false." -}}
{{- end -}}
{{- end }}

{{/*
Fail when the values set a Falcon or registry credential. falcon-platform only reads them from self-managed
secrets (global.falconSecret, global.secretsStore, global.containerRegistry.pullSecret), because Helm
stores release values unencrypted.
*/}}
{{- define "falcon-platform.validateNoPlainTextCredentials" -}}
{{- $fcg := index .Values "falcon-clusterguard" | default dict -}}
{{- $sensor := index .Values "falcon-sensor" | default dict -}}
{{- $set := list -}}
{{- if ((.Values.global).falcon).cid -}}{{- $set = append $set "global.falcon.cid: put FALCONCTL_OPT_CID in the global.falconSecret Secret, or use global.secretsStore" -}}{{- end -}}
{{- if ((.Values.global).containerRegistry).configJSON -}}{{- $set = append $set "global.containerRegistry.configJSON: create a docker-registry Secret and set global.containerRegistry.pullSecret" -}}{{- end -}}
{{- if ($fcg.falcon).cid -}}{{- $set = append $set "falcon-clusterguard.falcon.cid: use global.falconSecret" -}}{{- end -}}
{{- if ($fcg.falcon).provisioning_token -}}{{- $set = append $set "falcon-clusterguard.falcon.provisioning_token: use global.falconSecret" -}}{{- end -}}
{{- if (($fcg.imageAnalyzer).crowdstrikeConfig).clientID -}}{{- $set = append $set "falcon-clusterguard.imageAnalyzer.crowdstrikeConfig.clientID: use global.falconSecret" -}}{{- end -}}
{{- if (($fcg.imageAnalyzer).crowdstrikeConfig).clientSecret -}}{{- $set = append $set "falcon-clusterguard.imageAnalyzer.crowdstrikeConfig.clientSecret: use global.falconSecret" -}}{{- end -}}
{{- if ($fcg.image).registryConfigJSON -}}{{- $set = append $set "falcon-clusterguard.image.registryConfigJSON: use global.containerRegistry.pullSecret" -}}{{- end -}}
{{- if ($sensor.falcon).cid -}}{{- $set = append $set "falcon-sensor.falcon.cid: use global.falconSecret" -}}{{- end -}}
{{- if ($sensor.falcon).provisioning_token -}}{{- $set = append $set "falcon-sensor.falcon.provisioning_token: use global.falconSecret" -}}{{- end -}}
{{- if (($sensor.container).image).pullSecrets -}}{{- if ((($sensor.container).image).pullSecrets).registryConfigJSON -}}{{- $set = append $set "falcon-sensor.container.image.pullSecrets.registryConfigJSON: use global.containerRegistry.pullSecret" -}}{{- end -}}{{- end -}}
{{- if (($sensor.container).aitap).aidrCollectorApiToken -}}{{- $set = append $set "falcon-sensor.container.aitap.aidrCollectorApiToken: create the AI-DR Secret in each AITap namespace and set falcon-sensor.container.aitap.useExistingSecret=true" -}}{{- end -}}
{{- if $set -}}
{{- fail (printf `

falcon-platform doesn't accept credentials as Helm values, because Helm stores release values unencrypted. Remove these values:
  - %s
See "Using Existing Kubernetes Secrets" in the falcon-platform README.` (join "\n  - " $set)) -}}
{{- end -}}
{{- end }}
