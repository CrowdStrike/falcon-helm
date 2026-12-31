# CrowdStrike Falcon Cluster Guard Helm Chart

[Falcon](https://www.crowdstrike.com/) is the [CrowdStrike](https://www.crowdstrike.com/)
platform purpose-built to stop breaches via a unified set of cloud-delivered technologies
that prevent all types of attacks — including malware and much more.

Falcon Cluster Guard (FCG) is a unified Kubernetes security service that replaces the
separate `falcon-sensor` (node mode) and `falcon-kac` charts with a single deployment
built around a single container image.

## Table of Contents

- [What is FCG?](#what-is-fcg)
- [Migrating from falcon-sensor and falcon-kac](#migrating-from-falcon-sensor-and-falcon-kac)
- [Kubernetes Cluster Compatibility](#kubernetes-cluster-compatibility)
- [Dependencies](#dependencies)
  - [Helm Chart Support for FCG Versions](#helm-chart-support-for-fcg-versions)
- [Installation](#installation)
  - [Add the CrowdStrike Falcon Helm repository](#add-the-crowdstrike-falcon-helm-repository)
  - [Minimal install](#minimal-install-node-sensor--clusterguard-controller)
  - [Full install](#full-install-node-sensor--clusterguard-controller--admission-control)
  - [Deploying with `helm template`](#deploying-with-helm-template)
- [Image Configuration](#image-configuration)
- [Cluster Name](#cluster-name)
- [Falcon Configuration Options](#falcon-configuration-options)
  - [Per-Component Falcon Options](#per-component-falcon-options)
  - [Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets)
  - [Secrets Store CSI Driver Integration](#secrets-store-csi-driver-integration)
- [Cloud Provider Configuration](#cloud-provider-configuration)
- [Certificate Management](#certificate-management)
  - [Certificates Used by FCG](#certificates-used-by-fcg)
  - [Certificate Parameters](#certificate-parameters)
  - [Helm-Generated Certificates](#helm-generated-certificates)
  - [Using cert-manager](#using-cert-manager)
- [Pod Scheduling](#pod-scheduling)
  - [Scheduling Behavior](#scheduling-behavior)
  - [Resource Requests](#resource-requests)
  - [Priority Class](#priority-class)
  - [Verify Scheduling](#verify-scheduling)
- [Node Sensor Configuration](#node-sensor-configuration)
  - [Deployment Considerations](#deployment-considerations)
  - [Sensor Uninstall and Maintenance Protection](#sensor-uninstall-and-maintenance-protection)
  - [Uninstall Protection: Workload Labels](#uninstall-protection-workload-labels)
  - [Pod Security Standards](#pod-security-standards)
  - [Node Configuration](#node-configuration)
  - [Guardian Local Proxy](#guardian-local-proxy)
    - [Verifying upstream endpoints (TLS)](#verifying-upstream-endpoints-tls)
    - [Custom DNS for the node sensor](#custom-dns-for-the-node-sensor)
  - [GKE Autopilot Configuration](#gke-autopilot-configuration)
- [Cluster Guard Controller Configuration](#cluster-guard-controller-configuration)
  - [Cluster Guard Controller and Admission Control](#cluster-guard-controller-and-admission-control)
  - [Cluster Visibility](#cluster-visibility)
  - [Webhook Configuration](#webhook-configuration)
  - [Resource Limits](#resource-limits)
- [Image Analyzer Configuration](#image-analyzer-configuration)
  - [Enabling Image Analyzer](#enabling-image-analyzer)
  - [DaemonSet Mode](#daemonset-mode)
  - [Image Analyzer Credentials](#image-analyzer-credentials)
  - [Image Analyzer Options](#image-analyzer-options)
- [Network Requirements](#network-requirements)
- [OpenShift Compatibility](#openshift-compatibility)
  - [Security Context Constraints](#security-context-constraints)
  - [OpenShift Values](#openshift-values)
  - [Installing on OpenShift](#installing-on-openshift)
- [Uninstall Helm Chart](#uninstall-helm-chart)
  - [Delete the Custom Resource Definitions](#delete-the-custom-resource-definitions)
  - [Objects Left After Uninstall](#objects-left-after-uninstall)
  - [Remove FCG Permanently](#remove-fcg-permanently)
- [Troubleshooting](#troubleshooting)
  - [`no matches for kind "InstallGuardOwner"`](#no-matches-for-kind-installguardowner)
  - [Node Sensor Cleanup Does Not Complete](#node-sensor-cleanup-does-not-complete)
  - [Admission Webhook Not Receiving Requests](#admission-webhook-not-receiving-requests)
  - [Image Analyzer Not Starting](#image-analyzer-not-starting)
  - [Upgrade Errors](#upgrade-errors)
    - [`CREDENTIALS SET AS HELM VALUES`](#credentials-set-as-helm-values)
- [Chart Layout](#chart-layout)

## What is FCG?

FCG replaces the separate `falcon-sensor` (node-only), `falcon-kac`, and `falcon-image-analyzer` charts with a
unified installer built around a single container image. FCG provides:

- **Node-level protection**: eBPF/kernel-based sensor deployed as a DaemonSet on every cluster node
- **Cluster Guard controller**: central gRPC metadata service that supplies Kubernetes context to node sensors
- **Admission control**: optional ValidatingWebhookConfiguration that inspects Kubernetes API requests
- **Resource visibility**: periodic snapshots + live event watchers for cluster-wide resource discovery
- **Image assessment** (optional): a Falcon Image Analyzer (IAR) Deployment that assesses the container images running in the cluster. Disabled by default; see [Image Analyzer Configuration](#image-analyzer-configuration)

> **Note:** FCG does not currently support container sidecar injection. If you need the
> Falcon Container sensor (sidecar mode), continue using the `falcon-sensor` chart with
> `container.enabled=true`.

## Migrating from falcon-sensor and falcon-kac

If you are currently using `falcon-sensor` (node mode), `falcon-kac`, and/or `falcon-image-analyzer`,
use the migration script to generate a new values file:

```bash
# From individual chart values files
python3 scripts/migration/migrate-to-fcg.py \
  --sensor-values my-sensor-values.yaml \
  --kac-values my-kac-values.yaml \
  --iar-values my-iar-values.yaml \
  --fcg-image-repo <fcg-repo> \
  --fcg-image-tag <fcg-tag>

# From a falcon-platform umbrella values file
python3 scripts/migration/migrate-to-fcg.py --platform-values my-platform-values.yaml --fcg-image-repo <fcg-repo> --fcg-image-tag <fcg-tag>

# Interactive guided wizard
python3 scripts/migration/migrate-to-fcg.py --interactive
```

> [!NOTE]
> The script has no default FCG image repository, tag, or digest yet. Pass `--fcg-image-repo`
> and `--fcg-image-tag` (or `--fcg-image-digest`), or enter them when the script prompts.
> Default values will be added once FCG is generally available.

If the generated values file sets credentials, such as `falcon.cid`, move them to a `falconSecret`
Secret before you install. See [Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets).

> [!IMPORTANT]
> Helm won't install FCG over objects that belong to another Helm release. If you installed any of
> these charts as their own releases, rather than through `falcon-platform`, deal with them first:
>
> | Standalone release          | Objects shared with FCG                                                                                                                                                   | What to do                                 |
> |:----------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:-------------------------------------------|
> | `falcon-sensor` (node mode) | DaemonSet `falcon-sensor` and ConfigMap `falcon-sensor-config`, if it's in the FCG namespace                                                                              | Uninstall it. FCG runs the node sensor.    |
> | `falcon-kac`                | ValidatingWebhookConfiguration `validating.falcon-kac.crowdstrike.com` (cluster-wide), and Service `webhook` and ConfigMap `falcon-kac-meta` if it's in the FCG namespace | Uninstall it. FCG runs admission control.  |
> | `falcon-image-analyzer`     | Service `iar-agent-service`, if it's in the FCG namespace                                                                                                                 | Uninstall it. FCG runs the image analyzer. |
>
> Uninstall these even when nothing is shared, because a second node sensor, admission webhook, or
> image analyzer would run alongside FCG's.
>
> To keep each node's agent ID (AID), so hosts keep their identity in the Falcon console, skip the
> `falcon-sensor` cleanup when you uninstall it. The cleanup DaemonSet removes the sensor from every
> node, including its AID:
>
> ```bash
> helm uninstall <falcon-sensor-release> -n <namespace> --no-hooks
> ```
>
> FCG's node sensor then reuses the AID stored on each node. If you let the cleanup run instead,
> wait until its `*-node-cleanup` pods are gone before you install FCG.
>
> Upgrading `falcon-platform` should not need this step: the FCG subchart replaces the old subcharts'
> objects in the same release. Namespaces labeled `falcon-kac.crowdstrike.com/admission-review=disabled`
> stay excluded from admission control.

> [!IMPORTANT]
> When you upgrade an existing `falcon-platform` release to FCG, apply the `InstallGuardOwner` CRD first.
> `helm upgrade` doesn't install CRDs, so the upgrade fails without it. See
> [Step 4 — Apply the upgrade](../falcon-platform/README.md#step-4--apply-the-upgrade) in the `falcon-platform` README.

See `scripts/migration/README.md` for full documentation.

Key differences from non-fcg charts:

| Behavior                                       | falcon-sensor + falcon-kac + falcon-image-analyzer | falcon-clusterguard                                            |
|:-----------------------------------------------|:---------------------------------------------------|:---------------------------------------------------------------|
| Container images                               | Separate per chart                                 | Single unified image                                           |
| Node sensor                                    | `falcon-sensor` chart                              | `nodeSensor.*` values                                          |
| KAC                                            | `falcon-kac` chart                                 | `clusterguardController.*` values                              |
| `admissionControl.enabled` default             | `true`                                             | **`false`**                                                    |
| Image Analyzer                                 | `falcon-image-analyzer` chart                      | `imageAnalyzer.*` values                                       |
| Container sidecar sensor                       | Supported (`container.enabled=true`)               | Not supported — use `falcon-sensor`                            |
| gRPC metadata service                          | Not available                                      | Built-in (always enabled)                                      |
| Controller Deployment name                     | `falcon-kac` (`<nameOverride>`)                    | `falcon-clusterguard-controller` (`<nameOverride>-controller`) |
| Controller pod `app` label                     | `falcon-kac`                                       | `falcon-clusterguard-controller`                               |
| Controller `app.kubernetes.io/component` label | `kac`                                              | `fcg-controller`                                               |

## Kubernetes Cluster Compatibility

FCG has been tested on the following Kubernetes distributions:

- Amazon Elastic Kubernetes Service (EKS)
- Azure Kubernetes Service (AKS)
- Google Kubernetes Engine (GKE), including GKE Autopilot
- Rancher K3s

> **OpenShift:** OpenShift is **not a recommended** configuration for this Helm chart. The
> [official Red Hat certified CrowdStrike Falcon Operator](https://catalog.redhat.com/en/software/container-stacks/detail/62f2d38f76d039249424703d)
> is the recommended installation method for OpenShift clusters. A best-effort
> compatibility mode is available (see [OpenShift Compatibility](#openshift-compatibility) below).

## Dependencies

1. Requires an x86_64 or ARM64 Kubernetes cluster
1. Must be a CrowdStrike customer with access to the Falcon Cluster Guard image from the CrowdStrike Container Registry
1. Kubernetes nodes must be Linux distributions supported by CrowdStrike
1. Before deploying, ensure the FCG image is available in a registry accessible to your cluster
1. Helm 3.x is installed and supported by your Kubernetes vendor

### Helm Chart Support for FCG Versions

| Helm Chart Version | FCG Sensor Version | Notes                                    |
|:-------------------|:-------------------|:-----------------------------------------|
| `1.0.0`            | `>= 8.14`          | Initial release for Falcon Cluster Guard |

## Installation

### Add the CrowdStrike Falcon Helm repository

```bash
helm repo add crowdstrike https://crowdstrike.github.io/falcon-helm
helm repo update
```

### Minimal install (node sensor + clusterguard controller)

Create the namespace, the Falcon credentials Secret, and the image pull Secret, then install the chart.
See [Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets).

```bash
kubectl create namespace falcon-system

# Write FALCONCTL_OPT_CID=<your-cid> to a file only you can read, then create the Secret from it.
umask 077; ${EDITOR:-vi} falcon.env
kubectl create secret generic falcon-secret -n falcon-system --from-env-file=falcon.env
rm falcon.env

# Create the image pull Secret from a Docker config.json that is logged in to the registry.
kubectl create secret docker-registry crowdstrike-pull-secret -n falcon-system \
  --from-file=.dockerconfigjson=$HOME/.docker/config.json

helm upgrade --install falcon-clusterguard crowdstrike/falcon-clusterguard \
  -n falcon-system \
  --set falconSecret.enabled=true \
  --set falconSecret.secretName=falcon-secret \
  --set image.pullSecret=crowdstrike-pull-secret
```

### Full install (node sensor + clusterguard controller + admission control)

```yaml
# falcon-clusterguard-values.yaml
clusterName: "my-cluster"     # required for self-hosted K8s; auto-discovered on EKS/GKE/AKS

image:
  repository: registry.crowdstrike.com/falcon-clusterguard/release/falcon-clusterguard
  digest: sha256:ffdc91f66ef8570bd7612cf19145563a787f552656f5eec43cd80ef9caca0398
  pullSecret: crowdstrike-pull-secret

falconSecret:
  enabled: true
  secretName: falcon-secret   # created as in the minimal install

falcon:
  trace: info
  billing: default

nodeSensor:
  enabled: true
  daemonset:
    updateStrategy: RollingUpdate

clusterguardController:
  admissionControl:
    enabled: true             # default is false — set true to enable the webhook
  webhook:
    failurePolicy: Ignore
  visibility:
    resourceSnapshots:
      enabled: true
      interval: 22h
    resourceWatcher:
      enabled: true
```

```bash
helm upgrade --install falcon-clusterguard crowdstrike/falcon-clusterguard \
  -n falcon-system --create-namespace \
  -f falcon-clusterguard-values.yaml
```

For a complete listing of configurable parameters:

```bash
helm show values crowdstrike/falcon-clusterguard
```

### Deploying with `helm template`

FCG includes the `installguardowners.falcon.crowdstrike.com` CustomResourceDefinition (CRD). `helm install` creates
it, but `helm template` leaves it out of the rendered manifests. Apply the CRD before you apply the manifests:

```bash
helm show crds crowdstrike/falcon-clusterguard --version <chart-version> | kubectl apply --server-side -f -
helm template falcon-clusterguard crowdstrike/falcon-clusterguard --version <chart-version> \
  -n falcon-system -f falcon-clusterguard-values.yaml | kubectl apply -n falcon-system -f -
```

Without the CRD, `kubectl apply` fails with
[`no matches for kind "InstallGuardOwner"`](#no-matches-for-kind-installguardowner).

## Image Configuration

A single FCG container image is used by the node sensor, the clusterguard controller, and the image
analyzer. These values apply to all three.

| Parameter          | Description                                                                                                          |
|:-------------------|:---------------------------------------------------------------------------------------------------------------------|
| `image.repository` | FCG container image repository (Default: `registry.crowdstrike.com/falcon-clusterguard/release/falcon-clusterguard`) |
| `image.tag`        | Image tag. Prefer `image.digest` for immutability. (Default: `8.14.0-1303-1`)                                        |
| `image.digest`     | Image digest (`sha256:...`). Overrides `image.tag` when set.                                                         |
| `image.pullPolicy` | Kubernetes image pull policy (Default: `Always`)                                                                     |
| `image.pullSecret` | Name of an existing docker-registry Secret in the FCG namespace.                                                     |

## Cluster Name

FCG usually discovers the cluster name on managed Kubernetes (EKS, GKE, AKS). Set `clusterName` when it
can't be discovered, for example on self-hosted clusters such as MicroK8s. The node sensor, clusterguard
controller, and image analyzer all use this value.

| Parameter     | Description                                  | Default                    |
|:--------------|:---------------------------------------------|:---------------------------|
| `clusterName` | Cluster name reported by every FCG component | None (auto-discovery used) |

## Falcon Configuration Options

The following table lists the Falcon sensor options shared by both the node sensor and
the clusterguard controller. These are passed to `falconctl` as `FALCONCTL_OPT_*` environment
variables in both the node and clusterguard controller ConfigMaps. To set `falcon.trace`,
`falcon.feature`, or `falcon.tags` differently for one of them, see
[Per-Component Falcon Options](#per-component-falcon-options).

> [!NOTE]
> The CID and provisioning token aren't Helm values. They come from `falconSecret` or `secretsStore`.
> See [Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets).

| Parameter        | Description                                                                       | Default |
|:-----------------|:----------------------------------------------------------------------------------|:--------|
| `falcon.cloud`   | CrowdStrike cloud region (`us-1`, `us-2`, `us-3`, `eu-1`, `us-gov-1`, `us-gov-2`) | None    |
| `falcon.apd`     | App Proxy Disable (APD)                                                           | None    |
| `falcon.aph`     | App Proxy Hostname (APH)                                                          | None    |
| `falcon.app`     | App Proxy Port (APP)                                                              | None    |
| `falcon.trace`   | Set trace level (`none`, `err`, `warn`, `info`, `debug`)                          | `none`  |
| `falcon.feature` | Sensor feature options                                                            | None    |
| `falcon.billing` | Billing mode (`default` or `metered`)                                             | None    |
| `falcon.tags`    | Comma-separated list of tags for sensor grouping                                  | None    |

### Per-Component Falcon Options

`falcon.trace`, `falcon.feature`, and `falcon.tags` apply to both the node sensor and the
clusterguard controller. To change one of them for only one of these, set it under that
component's `falcon` block. A value set there
replaces the shared value for that component only, so per-component `tags` are not added to
`falcon.tags`.

| Parameter                               | Description                                                   | Default          |
|:----------------------------------------|:--------------------------------------------------------------|:-----------------|
| `nodeSensor.falcon.trace`               | Trace level for the node sensor                               | `falcon.trace`   |
| `nodeSensor.falcon.feature`             | Sensor feature options for the node sensor                    | `falcon.feature` |
| `nodeSensor.falcon.tags`                | Comma-separated sensor grouping tags for the node sensor      | `falcon.tags`    |
| `clusterguardController.falcon.trace`   | Trace level for the clusterguard controller                   | `falcon.trace`   |
| `clusterguardController.falcon.feature` | Feature options for the clusterguard controller               | `falcon.feature` |
| `clusterguardController.falcon.tags`    | Comma-separated grouping tags for the clusterguard controller | `falcon.tags`    |

For example, to debug the node sensor while the clusterguard controller keeps the shared trace level:

```yaml
falcon:
  trace: warn
  tags: prod/us-east

nodeSensor:
  falcon:
    trace: debug
```

### Using Existing Kubernetes Secrets

> [!IMPORTANT]
> Credentials must come from a Secret you create and manage (`falconSecret`) or from a secret store
> ([`secretsStore`](#secrets-store-csi-driver-integration)), because Helm stores release values unencrypted.
> Releases that still set credentials as Helm values, such as `falcon.cid`, keep working for now, and the
> install output lists each one to move. Support for them will be removed in a future release.

Use an existing Kubernetes secret to supply the Falcon CID and provisioning token. Set
`falconSecret.enabled=true` and `falconSecret.secretName` unless you use `secretsStore`. On GKE Autopilot,
the secret must be named `falcon-clusterguard-secret` (see [GKE Autopilot Configuration](#gke-autopilot-configuration)).

The secret must be in the same namespace as the FCG deployment and must contain:
- `FALCONCTL_OPT_CID`: Falcon Customer ID (CID) — required
- `FALCONCTL_OPT_PROVISIONING_TOKEN`: Falcon provisioning token — optional

When the image analyzer is enabled (`imageAnalyzer.enabled=true`), the same secret must also contain
its credentials:
- `AGENT_CLIENT_ID`: CrowdStrike Falcon OAuth API client ID — required
- `AGENT_CLIENT_SECRET`: CrowdStrike Falcon OAuth API client secret — required
- `AGENT_CID`: Falcon Customer ID (CID) — required

> [!NOTE]
> `falcon.trace` and other `falcon.*` options are **not** sourced from `falconSecret` —
> they must still be set as Helm values. Only the CID and provisioning token are
> supplied via the secret.

Create the namespace and secret before installing. Read the values from a file rather than the command line,
so they don't end up in your shell history or the process list:

```bash
kubectl create namespace falcon-system

# falcon.env, one KEY=value per line:
#   FALCONCTL_OPT_CID=<your-cid>
#   FALCONCTL_OPT_PROVISIONING_TOKEN=<your-token>   (optional)
# With the image analyzer enabled, also add:
#   AGENT_CLIENT_ID=<api-client-id>
#   AGENT_CLIENT_SECRET=<api-client-secret>
#   AGENT_CID=<your-cid>
umask 077; ${EDITOR:-vi} falcon.env
kubectl create secret generic $FALCON_SECRET_NAME -n falcon-system --from-env-file=falcon.env
rm falcon.env
```

To add or change keys in an existing secret, recreate it from the file and apply it:

```bash
kubectl create secret generic $FALCON_SECRET_NAME -n falcon-system --from-env-file=falcon.env \
  --dry-run=client -o yaml | kubectl apply -f -
```

Then reference the secret during installation:

```bash
helm install falcon-clusterguard crowdstrike/falcon-clusterguard \
  -n falcon-system --create-namespace \
  --set falconSecret.enabled=true \
  --set falconSecret.secretName=$FALCON_SECRET_NAME \
  --set image.repository="<Your_Registry>/falcon-clusterguard"
```

| Parameter                 | Description                                                                                                                                                                                 | Default |
|:--------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:--------|
| `falconSecret.enabled`    | Use an existing Kubernetes secret for the Falcon credentials. Required unless `secretsStore` is used.                                                                                       | `false` |
| `falconSecret.secretName` | Name of the secret. Must be in the same namespace as FCG and must contain `FALCONCTL_OPT_CID`, plus `AGENT_CLIENT_ID`, `AGENT_CLIENT_SECRET`, and `AGENT_CID` when `imageAnalyzer.enabled`. | None    |

### Secrets Store CSI Driver Integration

The chart supports sourcing Falcon credentials from external secret stores via the
[Secrets Store CSI Driver](https://secrets-store-csi-driver.sigs.k8s.io/). The supported
provider is:
- [Azure Key Vault](https://azure.microsoft.com/en-us/products/key-vault) via the [Azure Key Vault provider](https://azure.github.io/secrets-store-csi-driver-provider-azure/)

A single `secretsStore` block configures every FCG workload. It follows the same conventions as the
standalone `falcon-sensor`, `falcon-kac`, and `falcon-image-analyzer` charts:

- `secretsStore.*` (chart level) overrides `global.secretsStore.*`. `secretsStore.enabled` is unset by
  default, so `global.secretsStore.enabled=true` turns CSI on for FCG. Setting `secretsStore.enabled=false`
  explicitly turns it off even when the global value is `true`.
- Each set of credentials gets its own `SecretProviderClass` and CSI-synced Kubernetes secret, so a pod
  only mounts the secrets it uses:

| Workloads                                       | SecretProviderClass          | Synced Kubernetes secret                                              | Keys                                                               |
|:------------------------------------------------|:-----------------------------|:----------------------------------------------------------------------|:-------------------------------------------------------------------|
| Node sensor DaemonSet, Cluster Guard Controller | `<release-fullname>-csi`     | `secretsStore.secretName`, default `<release-fullname>-csi`           | `FALCONCTL_OPT_CID`, `FALCONCTL_OPT_PROVISIONING_TOKEN` (optional) |
| Image Analyzer (when `imageAnalyzer.enabled`)   | `<release-fullname>-iar-csi` | `<secretsStore.secretName>-iar`, default `<release-fullname>-iar-csi` | `AGENT_CLIENT_ID`, `AGENT_CLIENT_SECRET`, `AGENT_CID`              |

The secrets store volume is mounted at `/mnt/secrets-store` in the node sensor container, the
`falcon-client` container of the clusterguard controller, and the image analyzer container. Every
controller container reads `FALCONCTL_OPT_CID` from the synced secret.

#### Configuration Parameters

| Parameter                                  | Description                                                                                               | Default |
|:-------------------------------------------|:----------------------------------------------------------------------------------------------------------|:--------|
| `secretsStore.enabled`                     | Enable Secrets Store CSI Driver integration. Overrides `global.secretsStore.enabled` when set.            | None    |
| `secretsStore.provider`                    | Secrets Store CSI Driver provider (`azure`). Falls back to `global.secretsStore.provider`.                | `""`    |
| `secretsStore.secretName`                  | Name of the node sensor/controller secret synced by the CSI driver.                                       | `""`    |
| `secretsStore.azure.vaultName`             | Azure Key Vault name. Falls back to `global.secretsStore.azure.vaultName`.                                | `""`    |
| `secretsStore.azure.tenantID`              | Azure Tenant ID. Falls back to `global.secretsStore.azure.tenantID`.                                      | `""`    |
| `secretsStore.azure.clientID`              | Azure Workload Identity client ID. Only required if multiple managed identities are assigned to the node. | `""`    |
| `secretsStore.provisioningTokenSecretName` | Name of the Key Vault secret containing `FALCONCTL_OPT_PROVISIONING_TOKEN`. Leave empty to omit.          | `""`    |

> [!NOTE]
> When the Secrets Store CSI Driver is enabled:
> - It cannot be combined with `falconSecret` / `global.falconSecret`. The CID for every component,
>   including the image analyzer, comes from the `falcon-cid` Key Vault secret.

#### Prerequisites

**For Azure Key Vault:**

The following must be installed and configured on your AKS cluster before enabling this feature:

- [Secrets Store CSI Driver](https://secrets-store-csi-driver.sigs.k8s.io/getting-started/installation)
- [Azure Key Vault Provider for Secrets Store CSI Driver](https://azure.github.io/secrets-store-csi-driver-provider-azure/docs/getting-started/installation/)
- [Azure Workload Identity](https://azure.github.io/azure-workload-identity/docs/installation.html) webhook installed on the cluster
- AKS cluster with OIDC issuer enabled (`az aks update --enable-oidc-issuer --name <cluster> --resource-group <rg>`)
- A user-assigned managed identity with `Key Vault Secrets User` role on the vault
- A federated credential binding the managed identity to **each** FCG ServiceAccount that mounts secrets:
  the node sensor (`nodeSensor.serviceAccount.name`), the clusterguard controller (`clusterguardController.serviceAccount.name`),
  and, when enabled, the image analyzer (`imageAnalyzer.serviceAccount.name`, default `falcon-clusterguard-iar-sa`).
  All of them are in the FCG namespace.

#### Required secrets in Azure Key Vault

| Key Vault secret name                        | Used by                              | Required                                  | Value                                      |
|:---------------------------------------------|:-------------------------------------|:------------------------------------------|:-------------------------------------------|
| `falcon-cid`                                 | All components                       | Yes                                       | CrowdStrike Customer ID (CID)              |
| `<secretsStore.provisioningTokenSecretName>` | Node sensor, clusterguard controller | When `provisioningTokenSecretName` is set | Provisioning token                         |
| `falcon-client-id`                           | Image Analyzer                       | When `imageAnalyzer.enabled`              | CrowdStrike Falcon OAuth API client ID     |
| `falcon-client-secret`                       | Image Analyzer                       | When `imageAnalyzer.enabled`              | CrowdStrike Falcon OAuth API client secret |

#### Configuration

**Azure Key Vault example:**

The `secretsStore` block configures the vault connection once. Azure Workload Identity still has to be
enabled per workload, through its ServiceAccount annotation and pod label:

```yaml
secretsStore:
  enabled: true
  provider: azure
  azure:
    vaultName: "my-keyvault"
    tenantID: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
    # clientID is optional - only required if multiple managed identities are assigned
    clientID: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
  # provisioningTokenSecretName: "falcon-provisioning-token"   # optional

nodeSensor:
  serviceAccount:
    annotations:
      azure.workload.identity/client-id: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
  podLabels:
    azure.workload.identity/use: "true"

clusterguardController:
  serviceAccount:
    annotations:
      azure.workload.identity/client-id: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
  podLabels:
    azure.workload.identity/use: "true"

imageAnalyzer:            # only when the image analyzer is enabled
  enabled: true
  serviceAccount:
    annotations:
      azure.workload.identity/client-id: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
  podLabels:
    azure.workload.identity/use: "true"
```

## Cloud Provider Configuration

These settings describe the cluster's platform rather than one component, so they sit at the top
level of the values and apply wherever they are relevant across FCG.

| Parameter                     | Description                                                                                                                                                                                                                                         | Default                      |
|:------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:-----------------------------|
| `gke.enabled`                 | Set on GKE clusters (Standard or Autopilot). Adds `system-node-critical` to the clusterguard ResourceQuota scope and, when the Image Analyzer is enabled, an init container that waits for the GKE metadata server (needed with Workload Identity). | `false`                      |
| `gke.autopilot`               | Set on GKE Autopilot clusters. Applies Autopilot resource defaults to the node sensor DaemonSets and creates their PriorityClass. See [GKE Autopilot Configuration](#gke-autopilot-configuration).                                                  | `false`                      |
| `gke.deployAllowListVersion`  | GKE Autopilot WorkloadAllowlist version for the node sensor DaemonSet, in `vX.Y.Z` form. Required when `gke.autopilot=true`. Adds the `cloud.google.com/matching-allowlist` pod label.                                                              | `""`                         |
| `gke.cleanupAllowListVersion` | GKE Autopilot WorkloadAllowlist version for the node sensor cleanup DaemonSet, in `vX.Y.Z` form. Required when `gke.autopilot=true`.                                                                                                                | `""`                         |
| `azure.enabled`               | Mount the node's Azure config file into the Image Analyzer pod for registry authentication on AKS without a pull token. On OpenShift, the Image Analyzer SCC also allows `hostPath` volumes.                                                        | `false`                      |
| `azure.azureConfig`           | Path to the Azure config file on worker nodes                                                                                                                                                                                                       | `/etc/kubernetes/azure.json` |

GKE Standard:

```yaml
gke:
  enabled: true
```

GKE Autopilot also needs the WorkloadAllowlist versions. Set them to the versions in your cluster;
see [GKE Autopilot Configuration](#gke-autopilot-configuration):

```yaml
# TODO: Make sure allow list versions are correct for GA.
gke:
  enabled: true
  autopilot: true
  deployAllowListVersion: v1.0.1
  cleanupAllowListVersion: v1.0.0
```

## Certificate Management

FCG uses TLS in three places: the clusterguard controller's admission webhook, mutual TLS (mTLS)
on the gRPC API between the node sensor and the clusterguard controller, and, when enabled, the
Image Analyzer agent service. The chart creates these certificates with Helm (default) or has
cert-manager issue them. Either way they are stored in the same Secrets, so workloads mount them
the same way.

### Certificates Used by FCG

| Secret                                    | Used by                                                     | Purpose                                                 | Created by           |
|:------------------------------------------|:------------------------------------------------------------|:--------------------------------------------------------|:---------------------|
| `falcon-cg-controller-tls`                | Clusterguard controller; admission webhook `caBundle`       | Admission webhook server certificate                    | Helm or cert-manager |
| `falcon-api-ca`                           | Clusterguard controller, node sensor                        | CA certificate for gRPC mTLS between them               | Helm                 |
| `falcon-grpc-ca`                          | cert-manager only (not mounted by any pod)                  | gRPC mTLS CA certificate and private key                | cert-manager         |
| `falcon-api-tls`                          | Clusterguard controller                                     | gRPC API server certificate                             | Helm or cert-manager |
| `falcon-node-sensor-tls`                  | Node sensor                                                 | gRPC client certificate                                 | Helm or cert-manager |
| `falcon-clusterguard-iar-tls`             | Image Analyzer (when `imageAnalyzer.enabled=true`)          | Image Analyzer agent service certificate                | Helm or cert-manager |
| `nodeSensor.guardian.proxy.tlsSecretName` | Node sensor (when `nodeSensor.guardian.proxy.enabled=true`) | Optional CA bundle for verifying upstream TLS endpoints | You (optional)       |

### Certificate Parameters

| Parameter                                             | Description                                                                                                                                                                                  | Default |
|:------------------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:--------|
| `certManager.enabled`                                 | Use cert-manager to issue every FCG certificate instead of Helm-generated self-signed certs. Requires cert-manager, including its cainjector. See [Using cert-manager](#using-cert-manager). | `false` |
| `certManager.issuerRef`                               | cert-manager `Issuer` or `ClusterIssuer` reference. `issuerRef.name` is required when `certManager.enabled=true`.                                                                            | `{}`    |
| `clusterguardController.autoCertificateUpdate`        | Regenerate the admission webhook and gRPC mTLS certificates (controller and node sensor) on each `helm upgrade`. Set to `false` to reuse them. Ignored with cert-manager.                    | `true`  |
| `clusterguardController.certExpiration`               | Validity period in days for the admission webhook and gRPC mTLS certificates. Minimum `1`                                                                                                    | `3650`  |
| `clusterguardController.domainName`                   | Custom DNS domain suffix. Also changes the admission webhook certificate's DNS names to `webhook.<namespace>.svc.<domainName>`                                                               | None    |
| `imageAnalyzer.iarAgentService.autoCertificateUpdate` | Regenerate the Image Analyzer certificate on each `helm upgrade`. Set to `false` to reuse it. Ignored with cert-manager.                                                                     | `true`  |
| `imageAnalyzer.iarAgentService.certExpiration`        | Image Analyzer certificate validity period in days. Minimum `1`                                                                                                                              | `3650`  |
| `imageAnalyzer.iarAgentService.domainName`            | Custom DNS domain suffix. Adds `iar-agent-service.<namespace>.svc.<domainName>` to the Image Analyzer certificate's DNS names (e.g., `testing.io` if `svc.testing.io` is required)           | None    |

### Helm-Generated Certificates

By default, Helm generates a self-signed CA and certificates on install, and again on every
`helm upgrade` while `autoCertificateUpdate=true`. The clusterguard controller restarts on upgrade
(`clusterguardController.autoDeploymentUpdate`), so it picks up its new certificates. The node sensor and
image analyzer pods don't restart when their certificates change.

Set `autoCertificateUpdate=false` to keep certificates across upgrades. Each set of certificates is
reused only if all of its Secrets still exist; if any of them is missing, that whole set is
regenerated together so certificates always match their CA:

- **Admission webhook** (`clusterguardController.autoCertificateUpdate`): certificate, key, and CA from `falcon-cg-controller-tls`
- **gRPC mTLS** (`clusterguardController.autoCertificateUpdate`): `falcon-api-ca`, `falcon-api-tls`, and `falcon-node-sensor-tls`
- **Image Analyzer** (`imageAnalyzer.iarAgentService.autoCertificateUpdate`): certificate, key, and CA from `falcon-clusterguard-iar-tls` (`<nameOverride>-iar-tls` if you set `nameOverride`)

### Using cert-manager

With `certManager.enabled=true`, the chart creates a cert-manager `Certificate` for each Secret in
[Certificates Used by FCG](#certificates-used-by-fcg) that cert-manager can create. It doesn't create
`falcon-api-ca`, which only Helm uses, or the Guardian proxy CA bundle, which you always provide:

- The admission webhook and Image Analyzer certificates are issued directly by `issuerRef`.
- The gRPC certificates come from a chart-managed CA so the controller and node sensor share one
  trust root. The chart creates a self-signed `ClusterIssuer` (`<release-fullname>-grpc-selfsigned`)
  that issues this CA (`falcon-grpc-ca`), and a namespaced CA `Issuer` (`falcon-grpc-ca-issuer`)
  that signs `falcon-api-tls` and `falcon-node-sensor-tls` with it. The gRPC CA never uses
  `issuerRef`, so it is never a subordinate of your organization's CA.
- The `falcon-grpc-ca` Secret holds the CA private key and is not mounted by any pod. The
  controller and node sensor read the CA certificate from the `ca.crt` key that cert-manager writes
  into their own certificate Secrets (`falcon-api-tls` and `falcon-node-sensor-tls`).
- The `ValidatingWebhookConfiguration` gets its `caBundle` from cert-manager's cainjector
  (`cert-manager.io/inject-ca-from`).

The issuer must be able to sign certificates for in-cluster service names, so use a self-signed or
CA issuer rather than an ACME issuer.

```yaml
certManager:
  enabled: true
  issuerRef:
    name: selfsigned-cluster-issuer
    kind: ClusterIssuer
```

## Pod Scheduling

By default, the node sensor and image analyzer pods set no resource requests and no PriorityClass. Resourcing depends
on cluster size and workload. The priority of Falcon workloads relative to other workloads is a decision for each
organization. Set these values based on the needs of your cluster.

### Scheduling Behavior

| Configuration                           | Scheduling without free capacity                                  | Behavior under resource pressure                                                                    |
|:----------------------------------------|:------------------------------------------------------------------|:----------------------------------------------------------------------------------------------------|
| No requests, no PriorityClass (default) | Always scheduled. The pods reserve no capacity.                   | Receives CPU only when other pods leave it idle. First to be evicted under memory or disk pressure. |
| Requests only                           | Stuck in `Pending` until capacity frees up.                       | Receives its requested CPU and memory. Evicted after pods that exceed their requests.               |
| Requests and a PriorityClass            | Evicts lower priority pods to schedule.                           | Receives its requested CPU and memory. Evicted after lower priority pods.                           |

A `Pending` or evicted node sensor pod leaves its node unprotected until the pod runs again. A `Pending` or evicted image
analyzer pod pauses image assessment.

### Resource Requests

Resource usage varies by cluster. Use this approach to set requests:

1. Deploy FCG without resource requests.
2. Monitor CPU, memory, and ephemeral storage usage of the node sensor and image analyzer pods for one to two weeks.
3. Set requests reasonably above the observed peak usage.

```yaml
nodeSensor:
  daemonset:
    resources:
      requests:
        cpu: 250m
        memory: 512Mi
        ephemeral-storage: 128Mi

imageAnalyzer:
  resources:
    requests:
      cpu: 500m
      memory: 2Gi
```

Values in the example are starting points. When you set node sensor requests or limits, each must be at least 250m CPU
and 512Mi memory. A CPU limit is not recommended for the node sensor. With `gke.autopilot=true`, the chart sets the node
sensor to 750m CPU, 1.5Gi memory, and 100Mi ephemeral storage unless you set your own values.

Each node must have capacity for the node sensor requests. Before you add or increase requests, confirm that every node
has the free capacity.

### Priority Class

A PriorityClass determines the order of scheduling and eviction relative to other pods. Decide whether Falcon workloads
take priority over your other workloads:

- **Falcon workloads first:** Assign a high priority PriorityClass. The node sensor and image analyzer can evict
  lower priority pods to schedule. Pods with an equal or higher priority are never evicted for Falcon workloads.
- **Your workloads first:** Assign no PriorityClass, or a PriorityClass with a lower value than your workloads.

To create the chart PriorityClass and assign it to the node sensor, set these values. `priorityClassCreate` creates the
PriorityClass. `priorityClassName` assigns it to the node sensor pods.

```yaml
nodeSensor:
  daemonset:
    priorityClassCreate: true
    priorityClassName: falcon-clusterguard-node-security-critical
    priorityClassValue: 1000000000
```

To assign an existing PriorityClass, only set `nodeSensor.daemonset.priorityClassName` or `imageAnalyzer.priorityClassName`.

### Verify Scheduling

After each install or upgrade, verify that every node runs a ready node sensor pod:

```bash
kubectl rollout status daemonset/falcon-sensor -n falcon-system --timeout=10m
```

List node sensor pods that are not running:

```bash
kubectl get pods -n falcon-system -l app=falcon-sensor,app.kubernetes.io/name=falcon-clusterguard \
  --field-selector=status.phase!=Running
```

If the image analyzer is enabled, verify that it is ready. In DaemonSet mode, replace `deployment` with `daemonset`:

```bash
kubectl rollout status deployment/falcon-clusterguard-iar -n falcon-system --timeout=10m
```

## Node Sensor Configuration

### Deployment Considerations

To ensure a successful deployment:

1. The FCG node sensor runs as a privileged DaemonSet. Best practice is to use a dedicated namespace such as `falcon-system`.
1. You must be a cluster administrator to deploy Helm Charts to the cluster.
1. The Falcon Linux Sensor requires privileged access so that it can properly interact with the kernel. This is a requirement for any kernel module deployed to a container-optimized OS.
1. The FCG node sensor creates `/opt/CrowdStrike` on Kubernetes nodes. **Do not delete this directory.**
1. CrowdStrike's Helm Chart is a project, not a product, released to the community as a way to automate sensor deployment to Kubernetes clusters. The upstream repository is [https://github.com/CrowdStrike/falcon-helm](https://github.com/CrowdStrike/falcon-helm).

### Sensor Uninstall and Maintenance Protection

- **Falcon Node sensor for Linux with sensor version 7.33 and earlier:** We do not recommend enabling the **Uninstall and maintenance protection** policy setting for DaemonSet deployments. This setting can cause operational issues that require manual intervention.
- **Falcon Node sensor for Linux with sensor version 7.34 and later:** DaemonSet deployments do not support the **Uninstall and maintenance protection** policy setting and automatically ignore it.

### Uninstall Protection: Workload Labels

When uninstall protection is enabled in the Falcon console, the ClusterGuard controller protects the Falcon workloads in its namespace against deletion and modification. It selects them by the label `crowdstrike.com/install-guard-target`:

| Workload | Label value | Where |
|---|---|---|
| Node sensor DaemonSet | `node-sensor` | DaemonSet metadata and pod template |
| ClusterGuard controller Deployment | `fcg-controller` | pod template |
| Image Analyzer (IAR) Deployment or DaemonSet | `iar` | workload metadata and pod template |

This chart sets these labels. If you deploy from your own manifests or patch the rendered templates, keep the labels: a workload without its label is not protected. Do not add the labels to other workloads. The Image Analyzer is protected only when it runs in the ClusterGuard namespace.

While protection is active, changes to these workloads (image, command, environment, volumes, scheduling, labels, update strategy, reduced resources) and their deletion are denied. `kubectl rollout restart`, resource increases and scaling the controller or the Image Analyzer Deployment to a non-zero replica count are allowed. Controller and Image Analyzer pods can still be deleted (their Deployment or DaemonSet replaces them). To upgrade or uninstall the chart, or to switch the Image Analyzer between Deployment and DaemonSet mode, disable uninstall protection or use a maintenance token first.


### Pod Security Standards

Starting with Kubernetes 1.25, Pod Security Standards are enforced. Apply the required `privileged` labels to the install namespace:

```bash
kubectl label --overwrite ns falcon-system \
  pod-security.kubernetes.io/enforce=privileged

# Optionally silence warnings and adjust auditing:
kubectl label --overwrite ns falcon-system \
  pod-security.kubernetes.io/audit=privileged \
  pod-security.kubernetes.io/warn=privileged
```

In automated testing environments, set `testing.labelNamespace: true` to apply these labels automatically via a pre-install Job. This requires outbound access to `docker.io` and is not suitable for air-gapped or registry-restricted environments.

### Node Configuration

The following table lists the configurable parameters for the FCG node sensor DaemonSet.

| Parameter                                  | Description                                                                                                                                                                                                                                  | Default                                          |
|:-------------------------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|:-------------------------------------------------|
| `nodeSensor.enabled`                       | Enable the node sensor DaemonSet                                                                                                                                                                                                             | `true`                                           |
| `nodeSensor.serviceAccount.name`           | Name of the Kubernetes ServiceAccount used by the node sensor DaemonSet. The `cleanupOnly` DaemonSet uses `<name>-node-cleanup`.                                                                                                             | `falcon-node-sensor-sa`                          |
| `nodeSensor.serviceAccount.annotations`    | Annotations applied to the ServiceAccount (e.g., for IRSA or Workload Identity)                                                                                                                                                              | `{}`                                             |
| `nodeSensor.daemonset.annotations`         | Annotations applied to the DaemonSet resource                                                                                                                                                                                                | `{}`                                             |
| `nodeSensor.daemonset.labels`              | Additional labels applied to the DaemonSet resource                                                                                                                                                                                          | `{}`                                             |
| `nodeSensor.daemonset.podAnnotationKey`    | Annotation key used to control per-pod/per-node sensor injection                                                                                                                                                                             | `sensor.falcon-system.crowdstrike.com/injection` |
| `nodeSensor.daemonset.priorityClassCreate` | Create a PriorityClass for the node sensor pods. See [Pod Scheduling](#pod-scheduling).                                                                                                                                                      | `false`                                          |
| `nodeSensor.daemonset.priorityClassName`   | Assign an existing PriorityClass name to node sensor pods                                                                                                                                                                                    | `""`                                             |
| `nodeSensor.daemonset.priorityClassValue`  | Priority value when `priorityClassCreate` is true                                                                                                                                                                                            | `1000000000`                                     |
| `nodeSensor.daemonset.tolerations`         | Pod tolerations for node scheduling. Defaults include master, control-plane, and Azure spot nodes.                                                                                                                                           | See `values.yaml`                                |
| `nodeSensor.daemonset.nodeAffinity`        | Node affinity rules for the DaemonSet                                                                                                                                                                                                        | `{}`                                             |
| `nodeSensor.daemonset.resources`           | CPU and memory resource requests and limits. Minimum: 250m CPU, 512Mi memory. A CPU limit is not recommended, because the sensor is throttled when it reaches it; GKE Autopilot requires one. GKE Autopilot default: 750m CPU, 1.5Gi memory. | None                                             |
| `nodeSensor.daemonset.updateStrategy`      | DaemonSet update strategy                                                                                                                                                                                                                    | `RollingUpdate`                                  |
| `nodeSensor.daemonset.maxUnavailable`      | Maximum number of unavailable nodes during a rolling update                                                                                                                                                                                  | `1`                                              |
| `nodeSensor.podAnnotations`                | Annotations applied to node sensor pods                                                                                                                                                                                                      | `{}`                                             |
| `nodeSensor.podLabels`                     | Additional labels applied to node sensor pods. Note: may affect WorkloadAllowlists on GKE Autopilot.                                                                                                                                         | `{}`                                             |
| `nodeSensor.terminationGracePeriod`        | Seconds to wait for node sensor pods to stop gracefully                                                                                                                                                                                      | `60`                                             |

GKE and GKE Autopilot settings (`gke.*`) are in [Cloud Provider Configuration](#cloud-provider-configuration).


### Guardian Local Proxy

| Parameter                                 | Description                                                                                         | Default            |
|:------------------------------------------|:----------------------------------------------------------------------------------------------------|:-------------------|
| `nodeSensor.guardian.proxy.enabled`       | Enable the Guardian Local Proxy (`falcon-proxy` Service).                                           | `false`            |
| `nodeSensor.guardian.proxy.port`          | Container port for the proxy (40000–49512). Required when `nodeSensor.guardian.proxy.enabled=true`. | None               |
| `nodeSensor.guardian.proxy.tlsSecretName` | Name of an optional Secret with CA certificate(s) for upstream TLS verification.                    | `falcon-proxy-tls` |
| `nodeSensor.dnsConfig`                    | `dnsConfig` fields appended to the node sensor pod spec                                             | `{}`               |

When `nodeSensor.guardian.proxy.enabled: true`, FCG:

1. Exposes a named `proxy` port (`nodeSensor.guardian.proxy.port`, required) on the sensor container.
2. Creates a `falcon-proxy` Service with `internalTrafficPolicy: Local` so traffic is
   always routed to the proxy pod on the **same node** — no cross-node hops.

```yaml
nodeSensor:
  guardian:
    proxy:
      enabled: true
      port: 48080
```

To enable the proxy on an existing release, upgrade with your values file and the proxy values:

```bash
helm upgrade --install falcon-clusterguard crowdstrike/falcon-clusterguard \
  -n falcon-system \
  -f falcon-clusterguard-values.yaml \
  --set nodeSensor.guardian.proxy.enabled=true \
  --set nodeSensor.guardian.proxy.port=48080
```

#### Verifying upstream endpoints (TLS)

If the proxy needs to verify TLS certificates for upstream endpoints, create a Secret
containing the CA bundle and reference it via `nodeSensor.guardian.proxy.tlsSecretName`:

```bash
kubectl create secret generic falcon-proxy-tls \
  -n falcon-system \
  --from-file=ca.crt=/path/to/ca.crt
```

```yaml
nodeSensor:
  guardian:
    proxy:
      enabled: true
      port: 48080
      tlsSecretName: falcon-proxy-tls
```

The Secret is declared `optional: true`, so the pod will start even if the Secret does not
exist — the proxy simply runs without a custom CA bundle.

#### Custom DNS for the node sensor

The node sensor pod runs with `hostNetwork: true`, which forces `dnsPolicy:
ClusterFirstWithHostNet`. This is not configurable. If you need additional DNS search
domains or custom nameservers for the sensor pod, use `nodeSensor.dnsConfig`:

```yaml
nodeSensor:
  dnsConfig:
    nameservers:
      - "10.0.0.53"
    searches:
      - "corp.internal"
    options:
      - name: ndots
        value: "2"
```

### GKE Autopilot Configuration

Running DaemonSet pods with privileged access on GKE Autopilot requires configuring an
AllowlistSynchronizer. This resource applies CrowdStrike-specific WorkloadAllowlists to
your cluster, which the GKE Autopilot validating webhook uses to approve pod deployments
based on their manifest spec and image digests.

Install FCG with `gke.enabled=true` and `gke.autopilot=true`, and set `gke.deployAllowListVersion` /
`gke.cleanupAllowListVersion` to the WorkloadAllowlist versions you use (see
[Cloud Provider Configuration](#cloud-provider-configuration)).

1. Create a file named `allowlist-synchronizer.yaml`:

```yaml
apiVersion: auto.gke.io/v1
kind: AllowlistSynchronizer
metadata:
  name: crowdstrike-synchronizer
spec:
  allowlistPaths:
  - CrowdStrike/falcon-sensor/*
```

2. Apply it to your cluster:

```bash
kubectl apply -f allowlist-synchronizer.yaml
```

3. Confirm the AllowlistSynchronizer is running:

```bash
kubectl get allowlistsynchronizers
```

4. Confirm the WorkloadAllowlists have been fetched:

```bash
kubectl get workloadallowlists
```

Example output:

```
NAME                                                  AGE
crowdstrike-falconsensor-cleanup-allowlist-v1.0.0     7d
crowdstrike-falconsensor-deploy-allowlist-v1.0.1      7d
crowdstrike-falconsensor-falconctl-allowlist-v1.0.0   7d
```

#### WorkloadAllowlist definitions

- `crowdstrike-falconsensor-cleanup-allowlist-vX.X.X`: Authorizes the cleanup DaemonSet
- `crowdstrike-falconsensor-deploy-allowlist-vX.X.X`: Authorizes the sensor DaemonSet
- `crowdstrike-falconsensor-falconctl-allowlist-vX.X.X`: Authorizes the falconctl Job

> [!NOTE]
> Additional information: [https://cloud.google.com/kubernetes-engine/docs/reference/crds/allowlistsynchronizer](https://cloud.google.com/kubernetes-engine/docs/reference/crds/allowlistsynchronizer)

#### Obtaining an authorized image

WorkloadAllowlists validate container images by digest. To view approved digests:

```bash
kubectl get workloadallowlists <crowdstrike-falconsensor-XXXXXXX-allowlist-vX.X.X> \
  -o=jsonpath='{range .containerImageDigests[*].imageDigests[*]}{@}{"\n"}{end}'
```

To copy an image to a private registry while preserving its digest, use a tool like
[Skopeo](https://github.com/containers/skopeo):

```bash
skopeo copy \
  docker://registry.crowdstrike.com/falcon-clusterguard/release/falcon-clusterguard:<TAG> \
  docker://my-registry.company.com/falcon-clusterguard:<TAG>
```

#### Required values on GKE Autopilot

The WorkloadAllowlist lists these node sensor values with fixed values, so FCG requires them when
`gke.autopilot=true`. Any other value fails the install.

| Value                                     | Required value                                               | Applies when                             |
|:------------------------------------------|:-------------------------------------------------------------|:-----------------------------------------|
| `falconSecret.secretName`                 | `falcon-clusterguard-secret`, or `falcon-node-sensor-secret` | `falconSecret.enabled=true`              |
| `nodeSensor.guardian.proxy.tlsSecretName` | `falcon-proxy-tls`                                           | `nodeSensor.guardian.proxy.enabled=true` |
| `nodeSensor.guardian.proxy.port`          | `48080`                                                      | `nodeSensor.guardian.proxy.enabled=true` |

`falcon-node-sensor-secret` is the name the `falcon-sensor` chart requires on GKE Autopilot. FCG accepts it so an
existing Secret works after you migrate. Use `falcon-clusterguard-secret` for new installs.

## Cluster Guard Controller Configuration

### Cluster Guard Controller and Admission Control

FCG has two independent feature gates for the clusterguard controller:

- **`clusterguardController.admissionControl.enabled`**: creates the ValidatingWebhookConfiguration. The webhook Service exists either way, because the install guard webhook also uses it. The clusterguard controller runs in visibility-only mode by default.
- **`imageAnalyzer.enabled`**: deploys the image analyzer alongside the clusterguard controller for image assessment. This is disabled by default. See [Image Analyzer Configuration](#image-analyzer-configuration).

> **Important:** The FCG default for `clusterguardController.admissionControl.enabled` is `false`, whereas
> the old `falcon-kac` default was `true`. If you are migrating from `falcon-kac`, you must
> explicitly set `clusterguardController.admissionControl.enabled=true` to preserve admission control behavior.

| Parameter                                           | Description                                                                                                                                           | Default                             |
|:----------------------------------------------------|:------------------------------------------------------------------------------------------------------------------------------------------------------|:------------------------------------|
| `clusterguardController.admissionControl.enabled`   | Create the ValidatingWebhookConfiguration. Also selects the `falcon-client` resources; see [Resource Limits](#resource-limits).                       | `false`                             |
| `clusterguardController.serviceAccount.name`        | Name of the Kubernetes ServiceAccount used by the clusterguard controller Deployment                                                                  | `falcon-clusterguard-controller-sa` |
| `clusterguardController.serviceAccount.annotations` | Annotations applied to the clusterguard controller ServiceAccount (e.g., for IRSA or Workload Identity)                                               | `{}`                                |
| `clusterguardController.resourceQuota.pods`         | Maximum pods allowed by the ResourceQuota scoped to the `system-cluster-critical` PriorityClass (plus `system-node-critical` when `gke.enabled=true`) | `2`                                 |
| `clusterguardController.hostNetwork`                | Run clusterguard controller in host network mode. Required when a custom CNI prevents control plane nodes from communicating directly with pods.      | `false`                             |
| `clusterguardController.webhookPort`                | HTTPS port on which the validating webhook backend listens                                                                                            | `4443`                              |
| `clusterguardController.watcherPort`                | HTTP port on which the resource watcher listens (internal)                                                                                            | `4080`                              |
| `clusterguardController.dnsPolicy`                  | Pod DNS policy. Defaults to `ClusterFirstWithHostNet` when `hostNetwork=true`; otherwise follows cluster default.                                     | None                                |
| `clusterguardController.domainName`                 | Custom DNS domain suffix for in-cluster service resolution (e.g., `testing.io` if `svc.testing.io` is required).                                      | None                                |
| `clusterguardController.tlsVersionMinimum`          | Minimum TLS version accepted by the webhook (`TLS1.2` or `TLS1.3`)                                                                                    | None                                |
| `clusterguardController.autoDeploymentUpdate`       | Roll out a new Deployment automatically on `helm upgrade`                                                                                             | `true`                              |
| `clusterguardController.annotations`                | Annotations applied to the clusterguard controller Deployment resource                                                                                | `{}`                                |
| `clusterguardController.labels`                     | Additional labels applied to the clusterguard controller Deployment resource                                                                          | `{}`                                |
| `clusterguardController.podAnnotations`             | Annotations applied to clusterguard controller pods                                                                                                   | `{}`                                |
| `clusterguardController.podLabels`                  | Additional labels applied to clusterguard controller pods                                                                                             | `{}`                                |
| `clusterguardController.tolerations`                | Pod tolerations for node scheduling                                                                                                                   | `[]`                                |
| `clusterguardController.affinity`                   | Pod affinity/anti-affinity rules. Defaults to require `amd64` or `arm64` node architecture.                                                           | `nodeAffinity` (amd64, arm64)       |

The clusterguard controller Deployment is named `<nameOverride>-controller`, which is
`falcon-clusterguard-controller` when `nameOverride` is not set.

### Cluster Visibility

Controls how FCG monitors and reports Kubernetes cluster state to CrowdStrike cloud.

| Parameter                                                      | Description                                                                                                                           | Default |
|:---------------------------------------------------------------|:--------------------------------------------------------------------------------------------------------------------------------------|:--------|
| `clusterguardController.visibility.resourceSnapshots.enabled`  | Periodic snapshots of Kubernetes resources. Disabling may cause long-lived resources to disappear from Falcon UI after ~7 days.       | `true`  |
| `clusterguardController.visibility.resourceSnapshots.interval` | Interval between snapshots. Maximum `22h`, minimum `30m`. Format: `HHhMMm` (e.g., `12h`, `45m`, `1h30m`).                             | `22h`   |
| `clusterguardController.visibility.resourceWatcher.enabled`    | Continuously watch cluster for resource create/update/delete events. Disabling means Falcon UI reflects only the last snapshot state. | `true`  |
| `clusterguardController.visibility.resourceConfigMap.enabled`  | Watch ConfigMap events. FCG redacts known sensitive patterns before sending. Set to `false` to exclude ConfigMaps from visibility.    | `true`  |

### Webhook Configuration

| Parameter                                          | Description                                                                                              | Default  |
|:---------------------------------------------------|:---------------------------------------------------------------------------------------------------------|:---------|
| `clusterguardController.webhook.failurePolicy`     | Webhook failure policy (`Ignore` or `Fail`). `Ignore` allows workloads to proceed if FCG is unavailable. | `Ignore` |
| `clusterguardController.webhook.disableNamespaces` | Comma-separated list of namespaces excluded from webhook validation (e.g., `test1,test2`)                | None     |

### Resource Limits

CPU and memory resource requests and limits for each clusterguard controller container.

| Parameter                                                              | Description                                                           | Default |
|:-----------------------------------------------------------------------|:----------------------------------------------------------------------|:--------|
| `clusterguardController.resources.client.requests.cpu`                 | CPU request for the `falcon-client` (webhook receiver) container      | `250m`  |
| `clusterguardController.resources.client.requests.memory`              | Memory request for the `falcon-client` container                      | `384Mi` |
| `clusterguardController.resources.client.limits.memory`                | Memory limit for the `falcon-client` container                        | `384Mi` |
| `clusterguardController.resources.clientNoWebhook.requests.cpu`        | CPU request for `falcon-client` when admission control is disabled    | `100m`  |
| `clusterguardController.resources.clientNoWebhook.requests.memory`     | Memory request for `falcon-client` when admission control is disabled | `128Mi` |
| `clusterguardController.resources.clientNoWebhook.limits.memory`       | Memory limit for `falcon-client` when admission control is disabled   | `128Mi` |
| `clusterguardController.resources.watcher.requests.cpu`                | CPU request for the `falcon-watcher` (K8s event streamer) container   | `250m`  |
| `clusterguardController.resources.watcher.requests.memory`             | Memory request for the `falcon-watcher` container                     | `512Mi` |
| `clusterguardController.resources.watcher.limits.memory`               | Memory limit for the `falcon-watcher` container                       | `512Mi` |
| `clusterguardController.resources.admissionController.requests.cpu`    | CPU request for the `falcon-ac` (admission controller) container      | `100m`  |
| `clusterguardController.resources.admissionController.requests.memory` | Memory request for the `falcon-ac` container                          | `256Mi` |
| `clusterguardController.resources.admissionController.limits.memory`   | Memory limit for the `falcon-ac` container                            | `256Mi` |

## Image Analyzer Configuration

FCG can optionally deploy the Falcon Image Analyzer (IAR) to assess the container images
running in your cluster. IAR is installed in the same namespace as the rest of FCG.

When `imageAnalyzer.enabled=true`, the chart creates the objects below. Like the node sensor and
clusterguard controller, the cluster-scoped objects include the release name, and the namespaced
workload objects have fixed names (`<nameOverride>-iar` if you set `nameOverride`).

- A `falcon-clusterguard-iar` Deployment or DaemonSet (see `imageAnalyzer.mode`) and ConfigMap
- A ServiceAccount, `imageAnalyzer.serviceAccount.name` (default `falcon-clusterguard-iar`)
- A `<release-fullname>-iar` ClusterRole and ClusterRoleBinding (read access to pods, secrets, services, namespaces, and nodes)
- An `iar-agent-service` Service (port `443` → `imageAnalyzer.iarAgentService.httpPort`) and a `falcon-clusterguard-iar-tls` Secret with a Helm-generated (or cert-manager) certificate
- A `SecretProviderClass` or OpenShift SCC, depending on configuration

IAR runs in one of two modes:

| `imageAnalyzer.mode`   | Workload   | How images are assessed                                                                          | Privileges                                                                                        |
|:-----------------------|:-----------|:-------------------------------------------------------------------------------------------------|:--------------------------------------------------------------------------------------------------|
| `deployment` (default) | Deployment | Watcher mode: discovers running images through the Kubernetes API and pulls them from registries | Root (UID 0), privilege escalation disabled, all capabilities dropped                             |
| `daemonset`            | DaemonSet  | Socket mode: reads images directly from the container runtime socket on each node                | Privileged, with the runtime socket mounted from the host (see [DaemonSet Mode](#daemonset-mode)) |

The `privileged` Pod Security Standards label that the node sensor already requires on the FCG
namespace also covers IAR in both modes (see [Pod Security Standards](#pod-security-standards)).

### Enabling Image Analyzer

The `falconSecret` Secret must also contain the image analyzer credentials (see
[Image Analyzer Credentials](#image-analyzer-credentials)):

```bash
# falcon.env: FALCONCTL_OPT_CID, AGENT_CLIENT_ID, AGENT_CLIENT_SECRET, and AGENT_CID, one KEY=value per line
umask 077; ${EDITOR:-vi} falcon.env
kubectl create secret generic falcon-secret -n falcon-system --from-env-file=falcon.env
rm falcon.env
```

```yaml
# falcon-clusterguard-values.yaml
falconSecret:
  enabled: true
  secretName: falcon-secret

image:
  repository: registry.crowdstrike.com/falcon-clusterguard/release/falcon-clusterguard
  digest: sha256:<FCG_IMAGE_DIGEST>
  pullSecret: crowdstrike-pull-secret

imageAnalyzer:
  enabled: true
  crowdstrikeConfig:
    agentRegion: us-1
```

```bash
helm upgrade --install falcon-clusterguard crowdstrike/falcon-clusterguard \
  -n falcon-system \
  -f falcon-clusterguard-values.yaml
```

### DaemonSet Mode

Set `imageAnalyzer.mode=daemonset` to run IAR on every node in socket mode. Instead of pulling
images from registries, each pod reads them from the node's container runtime, so it also
assesses images that are only present on the node. `crowdstrikeConfig.agentRuntime` is required.
The credentials come from the same `falconSecret` as in [Enabling Image Analyzer](#enabling-image-analyzer):

```yaml
falconSecret:
  enabled: true
  secretName: falcon-secret

imageAnalyzer:
  enabled: true
  mode: daemonset
  crowdstrikeConfig:
    agentRuntime: containerd        # docker, containerd, crio, or podman
    # agentRuntimeSocket: unix:///run/k3s/containerd/containerd.sock   # only for non-standard paths
```

The chart mounts the runtime socket from the host. It defaults to the standard path for
`agentRuntime`: `/run/docker.sock`, `/run/containerd/containerd.sock`, `/run/crio/crio.sock`, or
`/run/podman/podman.sock`. Set `agentRuntimeSocket` if your nodes use a different path. For
CRI-O, the chart also mounts the node's container storage (`/run/containers/storage`,
`/var/lib/containers`), `/etc/containers`, and `/usr/bin/fuse-overlayfs`.

Reading the runtime socket requires a privileged container. `imageAnalyzer.securityContext`
supports `privileged`, `allowPrivilegeEscalation`, `runAsUser`, and `runAsGroup`; any of these not
set default to `true`, `true`, `0`, and `0`. Explicit values, including `false`, take precedence.
Other keys are ignored.

### Image Analyzer Credentials

IAR authenticates to the CrowdStrike API with an OAuth client ID and secret, in addition to
the CID. All three come from the same source as the rest of the Falcon credentials: an existing
Kubernetes secret (`falconSecret`) or the Secrets Store CSI Driver (`secretsStore`). The chart
rejects a configuration that sets both.

| Source                     | Client ID / client secret                                                                                | CID                                |
|:---------------------------|:---------------------------------------------------------------------------------------------------------|:-----------------------------------|
| Existing Kubernetes secret | `AGENT_CLIENT_ID` / `AGENT_CLIENT_SECRET` keys in the `falconSecret` secret (or `global.falconSecret`)   | `AGENT_CID` key in the same secret |
| Secrets Store CSI Driver   | `falcon-client-id` / `falcon-client-secret` in the store (chart-level `secretsStore.*` block, see below) | `falcon-cid` in the store          |

The existing-secret option uses the same `falconSecret` as the node sensor and clusterguard
controller (see [Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets)). The
secret is loaded into every FCG workload with `envFrom`, so the node sensor and controller pods
also receive the `AGENT_*` keys. The Secrets Store CSI Driver keeps the image analyzer credentials
in their own synced secret.

#### Image Analyzer Secrets Store CSI Driver Integration

The image analyzer uses the same chart-level `secretsStore` block as the node sensor and clusterguard
controller. There is no separate `imageAnalyzer.secretsStore` block. See
[Secrets Store CSI Driver Integration](#secrets-store-csi-driver-integration) for the parameters,
prerequisites, and an example.

When `secretsStore` is enabled and `imageAnalyzer.enabled=true`, the chart creates a separate
`<release-fullname>-iar-csi` SecretProviderClass. It syncs these Key Vault secrets into the
`<release-fullname>-iar-csi` Kubernetes secret, or `<secretsStore.secretName>-iar` when a name is set:

| Key Vault secret name  | Synced key            | Value                                      |
|:-----------------------|:----------------------|:-------------------------------------------|
| `falcon-client-id`     | `AGENT_CLIENT_ID`     | CrowdStrike Falcon OAuth API client ID     |
| `falcon-client-secret` | `AGENT_CLIENT_SECRET` | CrowdStrike Falcon OAuth API client secret |
| `falcon-cid`           | `AGENT_CID`           | CrowdStrike Customer ID (CID)              |

The API client credentials are only synced into the image analyzer's own secret and are only mounted by
the image analyzer pod. They are never mounted by the node sensor or clusterguard controller.

### Image Analyzer Options

| Parameter                                                 | Description                                                                                                                                 | Default                                    |
|:----------------------------------------------------------|:--------------------------------------------------------------------------------------------------------------------------------------------|:-------------------------------------------|
| `imageAnalyzer.enabled`                                   | Deploy the image analyzer                                                                                                                   | `false`                                    |
| `imageAnalyzer.mode`                                      | Workload type: `deployment` (watcher mode) or `daemonset` (socket mode, privileged). See [DaemonSet Mode](#daemonset-mode).                 | `deployment`                               |
| `imageAnalyzer.serviceAccount.name`                       | IAR ServiceAccount name. If empty, defaults to `<release-fullname>-iar-sa`                                                                  | `falcon-clusterguard-iar-sa`               |
| `imageAnalyzer.serviceAccount.annotations`                | Annotations applied to the IAR ServiceAccount (e.g., for IRSA or Workload Identity)                                                         | `{}`                                       |
| `imageAnalyzer.crowdstrikeConfig.agentRegion`             | CrowdStrike API region (`us-1`, `us-2`, `eu-1`, `gov1`, `gov2`), or `autodiscovery`                                                         | `autodiscovery`                            |
| `imageAnalyzer.crowdstrikeConfig.agentMaxConsumerThreads` | Maximum number of image-processing consumer threads                                                                                         | `"1"`                                      |
| `imageAnalyzer.crowdstrikeConfig.agentRuntime`            | DaemonSet mode only, required. Node container runtime: `docker`, `containerd`, `crio`, or `podman`.                                         | `""`                                       |
| `imageAnalyzer.crowdstrikeConfig.agentRuntimeSocket`      | DaemonSet mode only. Runtime socket, e.g. `unix:///run/containerd/containerd.sock`. Defaults to the standard socket for `agentRuntime`.     | `""`                                       |
| `imageAnalyzer.crowdstrikeConfig.enableKlogs`             | Enable Kubernetes client (klog) logging. Use only for troubleshooting.                                                                      | `"false"`                                  |
| `imageAnalyzer.log.output`                                | Log output stream: `1` = stdout, `2` = stderr                                                                                               | `2`                                        |
| `imageAnalyzer.log.verbosity`                             | Log verbosity (`info`, `debug`, `warn`, `error`)                                                                                            | `info`                                     |
| `imageAnalyzer.watcher.listPageSize`                      | Page size used when listing pods in watcher mode                                                                                            | `500`                                      |
| `imageAnalyzer.privateRegistries.credentials`             | Comma-separated `namespace:secretname` list of docker-registry secrets for private registries. Ignored when `autoDiscoverCredentials=true`. | `""`                                       |
| `imageAnalyzer.privateRegistries.autoDiscoverCredentials` | Discover docker-registry secrets in all namespaces at startup. Secrets added later require an IAR restart.                                  | `true`                                     |
| `imageAnalyzer.exclusions.namespaces`                     | Comma-separated list of namespaces to exclude from image assessment                                                                         | `""`                                       |
| `imageAnalyzer.exclusions.registries`                     | Comma-separated list of registries (without `http(s)://`) to exclude                                                                        | `""`                                       |
| `imageAnalyzer.exclusions.imageNames`                     | Comma-separated list of fully qualified image names to exclude                                                                              | `""`                                       |
| `imageAnalyzer.iarAgentService.httpPort`                  | Container port for the IAR agent service                                                                                                    | `8001`                                     |
| `imageAnalyzer.volumes`                                   | Pod volumes. Must include the `tmp-volume` emptyDir used as image working space; size it to your largest image.                             | `tmp-volume` emptyDir, `sizeLimit: 20Gi`   |
| `imageAnalyzer.volumeMounts`                              | Container volume mounts                                                                                                                     | `tmp-volume` at `/tmp`                     |
| `imageAnalyzer.hostNetwork`                               | Run IAR on the host network. Sets `dnsPolicy: ClusterFirstWithHostNet` unless `imageAnalyzer.dnsPolicy` is set.                             | `false`                                    |
| `imageAnalyzer.dnsPolicy`                                 | Pod DNS policy                                                                                                                              | None                                       |
| `imageAnalyzer.podAnnotations`                            | Annotations applied to IAR pods                                                                                                             | `{}`                                       |
| `imageAnalyzer.podLabels`                                 | Additional labels applied to IAR pods                                                                                                       | `{}`                                       |
| `imageAnalyzer.podSecurityContext`                        | Pod-level security context                                                                                                                  | `{}`                                       |
| `imageAnalyzer.securityContext`                           | DaemonSet mode only. `privileged`, `allowPrivilegeEscalation`, `runAsUser`, `runAsGroup`; unset keys default to privileged root.            | `{}`                                       |
| `imageAnalyzer.resources`                                 | CPU and memory requests and limits. See [Pod Scheduling](#pod-scheduling).                                                                  | `{}`                                       |
| `imageAnalyzer.nodeSelector`                              | Node selector for IAR pods                                                                                                                  | `{}`                                       |
| `imageAnalyzer.tolerations`                               | Pod tolerations                                                                                                                             | `[]`                                       |
| `imageAnalyzer.affinity`                                  | Pod affinity rules. Defaults to require Linux nodes.                                                                                        | `nodeAffinity` (`kubernetes.io/os: linux`) |
| `imageAnalyzer.priorityClassName`                         | PriorityClass for IAR pods. See [Pod Scheduling](#pod-scheduling).                                                                          | `""`                                       |
| `imageAnalyzer.proxyConfig.HTTP_PROXY`                    | HTTP proxy for IAR outbound traffic                                                                                                         | `""`                                       |
| `imageAnalyzer.proxyConfig.HTTPS_PROXY`                   | HTTPS proxy for IAR outbound traffic                                                                                                        | `""`                                       |
| `imageAnalyzer.proxyConfig.NO_PROXY`                      | Comma-separated list of hosts that bypass the proxy                                                                                         | `""`                                       |

The Image Analyzer TLS certificate settings (`imageAnalyzer.iarAgentService.autoCertificateUpdate`,
`certExpiration`, and `domainName`) are documented in [Certificate Management](#certificate-management).
AKS registry authentication (`azure.*`) and the GKE metadata-server init container (`gke.enabled`) are in
[Cloud Provider Configuration](#cloud-provider-configuration).

## Network Requirements

FCG components run in one namespace (`falcon-system` by default). If network
policies restrict these components, allow the flows below. All listed ports
use TCP unless otherwise specified.

> **Note:**
> Upgrading from `falcon-sensor`: the node sensor now connects to the
> clusterguard controller. A policy that denies ingress to the FCG namespace
> cuts off the node sensors on nodes other than the controller's. They keep
> running and protecting their nodes but lose Kubernetes visibility, so nothing
> reports a failure. Test from a sensor on another node: the sensor on the
> controller's own node usually connects even when the others are blocked.

### Ingress

| Destination pod | Port | From | Purpose |
|:---|:---|:---|:---|
| clusterguard controller | `50051` | Node sensor on every node | Kubernetes metadata over gRPC with mutual TLS |
| clusterguard controller | `4443` | kube-apiserver, image analyzer, kubelet | Admission webhook, install guard, scan results, probes |
| clusterguard controller | `4080` | kubelet | Watcher health probes |
| image analyzer | `8001` | clusterguard controller | Image scan requests |

Allow the destination pod ports, not the Service ports. The ports `4443`,
`4080`, and `8001` follow `clusterguardController.webhookPort`,
`clusterguardController.watcherPort`, and `imageAnalyzer.iarAgentService.httpPort`,
respectively. Adjust your policies if these values are overridden.

#### Node-originated traffic

The node sensor uses `hostNetwork: true`. Handling of host-network traffic
depends on the CNI; do not rely on pod and namespace selectors alone to
identify it. Verify the source address or identity seen at the controller.

| CNI | Source to verify | Policy approach |
|:---|:---|:---|
| Amazon VPC CNI, Azure CNI without Cilium dataplane, GKE without Dataplane V2 | Node IP, subject to routing and SNAT configuration | Allow the observed node addresses or node subnets |
| Calico with IPIP or VXLAN | Node IP or tunnel address, depending on traffic path | Allow the observed source addresses |
| Upstream Cilium, Azure CNI powered by Cilium | Host or remote-node identity; `ipBlock` does not match node IPs by default | A `CiliumNetworkPolicy` with `fromEntities: [host, remote-node]` |
| GKE Dataplane V2 | GKE-managed host-traffic handling | Follow [GKE's Cilium policy documentation](https://cloud.google.com/kubernetes-engine/docs/how-to/configure-cilium-network-policy) |

Allowing an entire node subnet or IP pool can also admit other workloads
using that range. For narrower address-based rules, allow individual observed
source addresses using `/32` for IPv4 or `/128` for IPv6.

To inspect Calico IPv4 tunnel-address annotations:

```bash
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.metadata.annotations.projectcalico\.org/IPv4IPIPTunnelAddr}{"\t"}{.metadata.annotations.projectcalico\.org/IPv4VXLANTunnelAddr}{"\n"}{end}'
```

These annotations identify candidate addresses; verify which source addresses
actually reach the controller.

With [security groups for pods](https://docs.aws.amazon.com/eks/latest/userguide/security-groups-for-pods.html)
on EKS, also ensure the controller's security group permits TCP `50051` from
the nodes, using the appropriate source security group or CIDRs for your
network configuration.

#### Admission webhook traffic

The kube-apiserver calls the admission webhook from the control plane, which
usually cannot be matched using pod or namespace selectors. Allow TCP `4443`
from the control-plane source addresses or a supported CNI identity. The same
port must also admit the kubelet, which runs the controller's health probes
on it, and the image analyzer pods, which send scan results to it.

If the control-plane sources cannot be reliably identified, allowing TCP `4443`
from any source is a broader fallback. Consider the additional exposure before
using it. If the webhook is unreachable, admission requests are not evaluated
against FCG policy. `clusterguardController.webhook.failurePolicy` decides
whether pod requests are then admitted or rejected.

### Egress

The chart creates no NetworkPolicies. If another policy restricts egress from
these pods, for example a namespace default-deny, create and maintain a policy
allowing the traffic below. Required destinations vary by cloud region,
registry, and credential provider, and their IP addresses can change. An
incomplete or outdated allowlist can interrupt cloud communication, image
analysis, or updates.

| Source | Destination | Port |
|:---|:---|:---|
| clusterguard controller, image analyzer | Cluster DNS, or the configured DNS resolver | `53` TCP/UDP |
| clusterguard controller, image analyzer | kube-apiserver endpoint addresses—not only the Service ClusterIP | Usually `443` or `6443` TCP |
| clusterguard controller, image analyzer | Cloud metadata and credential endpoints required by the configured authentication method | Provider-specific |
| clusterguard controller | CrowdStrike cloud endpoints for your region, or the proxy configured through `falcon.aph` | `443` TCP, or the proxy port configured through `falcon.app` |
| image analyzer | CrowdStrike API and upload servers for your region, or the proxy configured through `imageAnalyzer.proxyConfig` | `443` TCP, or the configured proxy port |
| image analyzer | Registries hosting images being analyzed, including their authentication and redirected image-download endpoints | Usually `443` TCP, or the configured endpoint port |
| image analyzer | clusterguard controller pod | `4443` TCP |
| clusterguard controller | image analyzer pod | `8001` TCP |

Adjust pod-to-pod destination ports if the corresponding chart values are
overridden. Where both ingress and egress are restricted, both sides must
permit the connection.

> **Note:**
> Standard Kubernetes NetworkPolicy does not support FQDN-based rules.
> For external destinations, use a maintained IP/CIDR allowlist or your CNI's
> FQDN-policy feature, if supported. Use CrowdStrike's current Cloud IP
> Addresses and FQDNs documentation for your region; a one-time DNS lookup
> is not a complete or durable allowlist.

## OpenShift Compatibility

> **Note:** OpenShift is **not a recommended** configuration for this Helm chart. The
> [official Red Hat certified CrowdStrike Falcon Operator](https://catalog.redhat.com/en/software/container-stacks/detail/62f2d38f76d039249424703d)
> is the recommended installation method for OpenShift clusters.

This chart provides a best-effort compatibility mode for deploying FCG on OpenShift clusters.

### Security Context Constraints

OpenShift uses Security Context Constraints (SCC) to control pod privileges. FCG uses up to
three separate SCCs:

- **Node sensor SCC**: grants privileged host access (`hostPID`, `hostIPC`, `hostNetwork`,
  and a privileged container) required by the node DaemonSet
- **Cluster Guard Controller SCC**: grants host network access required by the clusterguard controller when
  `clusterguardController.hostNetwork=true`
- **Image Analyzer SCC**: allows the IAR Deployment to run as root (UID 0) when
  `imageAnalyzer.enabled=true`. No host access is granted unless `imageAnalyzer.hostNetwork` or `azure.enabled`
  is set. With `imageAnalyzer.mode=daemonset`, it also allows privileged containers, privilege
  escalation, and `hostPath` volumes for the runtime socket.

When `openshift.enabled=true` and `openshift.createSCC=true`, the chart creates the SCCs
that apply and binds them to the appropriate service accounts automatically.

**Helm User Permissions:** When `openshift.createSCC: true`, the user or service account
running Helm must have permission to create, update, and delete `SecurityContextConstraints`
resources at the cluster level.

To use existing SCCs instead, set `openshift.createSCC=false` and provide names via
`openshift.nodeSCCName`, `openshift.cgControllerSCCName`, and (for IAR) `openshift.iarSCCName`.
The SCCs must exist before installing. The chart grants each component's service account `use` on its SCC.

OpenShift runs Pod Security Admission in warn/audit mode alongside SCCs. To suppress PSA warnings:

```bash
kubectl label namespace falcon-system \
  pod-security.kubernetes.io/enforce=privileged \
  pod-security.kubernetes.io/warn=privileged \
  pod-security.kubernetes.io/audit=privileged
```

### OpenShift Values

| Parameter                       | Description                                                                             | Default               |
|:--------------------------------|:----------------------------------------------------------------------------------------|:----------------------|
| `openshift.enabled`             | Enable OpenShift compatibility mode                                                     | `false`               |
| `openshift.createSCC`           | Create SCCs for all FCG components, and bind them to their respective service accounts. | `true`                |
| `openshift.nodeSCCName`         | Name of the node sensor SCC. Defaults to `<release-fullname>-node-sensor`               | `""` (auto-generated) |
| `openshift.cgControllerSCCName` | Name of the clusterguard controller SCC. Defaults to `<release-fullname>-controller`    | `""` (auto-generated) |
| `openshift.iarSCCName`          | Name of the image analyzer SCC. Defaults to `<release-fullname>-iar`                    | `""` (auto-generated) |

### Installing on OpenShift

Create the `falcon-secret` Secret in the `falcon-system` namespace first, as shown in
[Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets).

```bash
helm upgrade --install falcon-clusterguard crowdstrike/falcon-clusterguard \
  -n falcon-system \
  --set falconSecret.enabled=true \
  --set falconSecret.secretName=falcon-secret \
  --set image.repository="<Your_Registry>/falcon-clusterguard" \
  --set image.tag="<FCG_VERSION>" \
  --set openshift.enabled=true
```

## Uninstall Helm Chart

```bash
helm uninstall falcon-clusterguard -n falcon-system
```

`helm uninstall` removes the FCG workloads. It does not remove `/opt/CrowdStrike` from the nodes, so a later
reinstall or upgrade reuses each node's agent ID (AID).

### Delete the Custom Resource Definitions

`helm uninstall` leaves the `InstallGuardOwner` CRD in the cluster. If no other release uses it, delete it:

```bash
kubectl delete crd installguardowners.falcon.crowdstrike.com
```

### Objects Left After Uninstall

The clusterguard controller creates these objects in the FCG namespace while it runs. Helm doesn't manage them, so
`helm uninstall` leaves them in place:

| Object                       | Contents                                                                                                                                 |
|:-----------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------|
| ConfigMap `falcon-kac-aid`   | The controller's agent ID (AID)                                                                                                          |
| ConfigMap `falcon-kac-pol`   | The cached admission control policy                                                                                                      |
| ConfigMap `falcon-kac-state` | Controller state                                                                                                                         |
| ConfigMap `falcon-kac-meta`  | Cluster metadata. When `clusterName` is set, the chart creates it and `helm uninstall` removes it. Otherwise the controller creates it. |
| Lease `falcon-kac-lock`      | Leader election lock                                                                                                                     |

When you reinstall FCG into the same namespace, the controller reuses these objects, so it keeps its AID. Only
`falcon-kac-meta` can block a reinstall or upgrade; see
[`exists and cannot be imported into the current release`](#exists-and-cannot-be-imported-into-the-current-release).
To remove FCG permanently, delete the namespace, as shown in [Remove FCG Permanently](#remove-fcg-permanently).

### Remove FCG Permanently

To remove FCG from the cluster permanently, remove `/opt/CrowdStrike` from every node after the uninstall. Install a
separate release with `cleanupOnly=true` and the values file that you used for FCG. This release deploys only the
node cleanup DaemonSet. No other FCG workload is deployed, and no Falcon CID is required.

> [!WARNING]
> Run the cleanup only to remove FCG permanently. The cleanup removes the sensor and its AID from every node.

1. Uninstall FCG:

   ```bash
   helm uninstall falcon-clusterguard -n falcon-system
   ```

2. Install the cleanup release:

   ```bash
   helm install falcon-clusterguard-cleanup crowdstrike/falcon-clusterguard -n falcon-system \
     -f falcon-clusterguard-values.yaml \
     --set cleanupOnly=true
   ```

   With the `falcon-platform` chart, set `falcon-clusterguard.cleanupOnly=true` instead.

3. Wait for the cleanup to complete on every node:

   ```bash
   kubectl rollout status daemonset/falcon-clusterguard-cleanup-node-cleanup \
     -n falcon-system --timeout=10m
   ```

   The command succeeds only when the cleanup completed on every node. A node that fails the cleanup keeps retrying,
   and the command fails when the timeout expires. See
   [Node Sensor Cleanup Does Not Complete](#node-sensor-cleanup-does-not-complete).

4. Optionally, confirm that `/opt/CrowdStrike` is gone from every node:

   ```bash
   for node in $(kubectl get nodes -o name); do
     echo -n "${node#node/}: "
     kubectl debug "$node" -n falcon-system --image=busybox -q --attach=true --profile=general -- \
       /bin/sh -c 'if test -d /host/opt/CrowdStrike; then echo "still present"; else echo "removed"; fi'
   done
   kubectl delete pod -n falcon-system -l app.kubernetes.io/managed-by=kubectl-debug
   ```

   `kubectl debug` mounts the node filesystem at `/host`.

5. Uninstall the cleanup release, delete the namespace, and delete the CRDs:

   ```bash
   helm uninstall falcon-clusterguard-cleanup -n falcon-system
   kubectl delete ns falcon-system
   kubectl delete crd installguardowners.falcon.crowdstrike.com
   ```

## Troubleshooting

### `no matches for kind "InstallGuardOwner"`

```text
error: resource mapping not found for name: "falcon-clusterguard" namespace: "" from "falcon-clusterguard.yaml": no matches for kind "InstallGuardOwner" in version "falcon.crowdstrike.com/v1alpha1"
ensure CRDs are installed first
```

The `InstallGuardOwner` CRD isn't in the cluster. This happens in two cases:

- You applied `helm template` output. `helm template` leaves out the chart's CRDs.
- You upgraded an existing `falcon-platform` release to FCG. `helm upgrade` doesn't install CRDs.

Apply the CRD, then apply the manifests or run the upgrade again:

```bash
helm show crds crowdstrike/falcon-clusterguard --version <chart-version> | kubectl apply --server-side -f -
```

For a `falcon-platform` upgrade, use `crowdstrike/falcon-platform` in this command.

### Node Sensor Cleanup Does Not Complete

The cleanup runs in the `cleanup-opt-crowdstrike` init container of each cleanup pod. On a node where the cleanup
fails, the pod shows `Init:Error` or `Init:CrashLoopBackOff` and retries. List the cleanup pods that are not ready, then read the
log of the failed node:

```bash
kubectl get pods -n falcon-system -o wide \
  -l app.kubernetes.io/name=falcon-clusterguard-node-cleanup,app.kubernetes.io/instance=falcon-clusterguard-cleanup
kubectl logs -n falcon-system <pod> -c cleanup-opt-crowdstrike
```

The cleanup runs only on nodes that the tolerations and `nodeAffinity` in your values file allow. Use the values file
that you used for FCG. After you resolve the cause, the pod retries automatically. Uninstall the cleanup release only
after `kubectl rollout status` succeeds.

### Admission Webhook Not Receiving Requests

Ensure `clusterguardController.admissionControl.enabled=true`. The clusterguard controller Deployment can run
without a webhook (visibility-only mode) — the webhook is disabled by default.

Check that the ValidatingWebhookConfiguration exists:

```bash
kubectl get validatingwebhookconfiguration | grep falcon
```

If it is missing, upgrade with `clusterguardController.admissionControl.enabled=true`.

### Image Analyzer Not Starting

If the pod does not become ready, check its status and logs:

```bash
kubectl get pods -n falcon-system -l app=falcon-image-analyzer
kubectl logs -n falcon-system -l app=falcon-image-analyzer --tail=100
```

Common causes:

- Pod rejected by Pod Security Admission: IAR runs as root, so the namespace needs the `privileged` (or at least `baseline`) enforcement label.
- Authentication errors in the logs: verify that the `falconSecret` Secret contains `AGENT_CLIENT_ID`, `AGENT_CLIENT_SECRET`, and `AGENT_CID` (or that the Key Vault has `falcon-client-id`, `falcon-client-secret`, and `falcon-cid`), and check `imageAnalyzer.crowdstrikeConfig.agentRegion`.
- DaemonSet pods stuck in `ContainerCreating` with a `hostPath type check failed` event: the runtime socket is not at the expected path. Check `crowdstrikeConfig.agentRuntime`, or set `crowdstrikeConfig.agentRuntimeSocket` to the socket on your nodes.

### Upgrade Errors

#### `spec.selector: Invalid value: ... field is immutable`

##### Node sensor DaemonSet

```text
Error: UPGRADE FAILED: ... DaemonSet.apps "falcon-sensor" is invalid: spec.selector: Invalid value: {...}: field is immutable
```

The release already has a DaemonSet with the same name but different selector labels. Kubernetes
doesn't allow a workload's selector to change after it is created. The node sensor selector includes the
release name and `nameOverride`, so you see this error when an existing FCG node DaemonSet was created
with a different release name or `nameOverride`.

A `falcon-platform` upgrade to FCG doesn't cause it: the old `falcon-sensor` node DaemonSet has a
different name, so Helm deletes it and creates the FCG DaemonSet.

`--force-replace`, `--server-side --force-conflicts`, and `--take-ownership` don't fix this error.
They change how Helm writes the object, but the API server still rejects the new selector. Delete the
DaemonSet, then run the upgrade again:

```bash
kubectl delete daemonset falcon-sensor -n falcon-system
helm upgrade <release> <chart> -n <release-namespace> -f <values-file>
```

Nodes aren't protected between the delete and the new pods starting, so run the upgrade right away.
Each node keeps its agent ID (AID), because the sensor stores it on the node and only a `cleanupOnly`
release removes it. Don't delete with `--cascade=orphan`: the new DaemonSet doesn't adopt the old pods,
so each node would run two node sensors.

##### Clusterguard controller Deployment

```text
Error: UPGRADE FAILED: ... Deployment.apps "falcon-clusterguard-controller" is invalid: spec.selector: Invalid value: {...}: field is immutable
```

The clusterguard controller selector changed in this chart version: the `app` label is now
`falcon-clusterguard-controller`, and the selector adds `app.kubernetes.io/instance`,
`app.kubernetes.io/component`, and `crowdstrike.com/provider`. An upgrade from an earlier FCG build fails with this
error. Delete the Deployment, then run the upgrade:

```bash
kubectl delete deployment falcon-clusterguard-controller -n falcon-system
helm upgrade <release> <chart> -n <release-namespace> -f <values-file>
```

Admission control and cluster visibility stop until the new controller pod is ready, so run the upgrade right away.
Don't delete with `--cascade=orphan`: the old pods don't match the new selector, so the old controller would keep
running next to the new one.

##### Image analyzer Deployment or DaemonSet

```text
Error: UPGRADE FAILED: ... Deployment.apps "falcon-clusterguard-iar" is invalid: spec.selector: Invalid value: {...}: field is immutable
```

The image analyzer selector also changed in this chart version: it adds `crowdstrike.com/provider`. An upgrade from
an earlier FCG build with `imageAnalyzer.enabled=true` fails with this error, for a Deployment or, with
`imageAnalyzer.mode: daemonset`, a DaemonSet. Delete it together with the controller Deployment, then run the
upgrade:

```bash
kubectl delete deployment falcon-clusterguard-controller -n falcon-system
kubectl delete deployment falcon-clusterguard-iar -n falcon-system   # or: kubectl delete daemonset falcon-clusterguard-iar
helm upgrade <release> <chart> -n <release-namespace> -f <values-file>
```

Image scanning stops until the new image analyzer pods are ready.

> [!NOTE]
> Helm applies objects one at a time, so a failed upgrade can leave the release partly upgraded: the node sensor
> DaemonSet and other objects at the new version, and the Deployments at the old one. Either delete the Deployments
> and run the upgrade again as shown above, or go back with `helm rollback <release> -n <release-namespace>`.

#### `exists and cannot be imported into the current release`

```text
Error: UPGRADE FAILED: Unable to continue with update: Secret "falcon-cg-controller-tls" in namespace "falcon-system" exists and cannot be imported into the current release: invalid ownership metadata
```

Helm won't create an object that already exists unless the object belongs to the same release.
Common causes:

- **A standalone `falcon-sensor`, `falcon-kac`, or `falcon-image-analyzer` release owns the object.**
  Uninstall it first. See [Migrating from falcon-sensor and falcon-kac](#migrating-from-falcon-sensor-and-falcon-kac).
- **You set `certManager.enabled=false` after using cert-manager.** cert-manager created the
  certificate Secrets, so Helm doesn't own them. Delete the `Certificate` objects first, so
  cert-manager doesn't recreate the Secrets, then delete the Secrets and upgrade. Helm generates new
  certificates, and the clusterguard controller restarts to pick them up:

  ```bash
  NS=falcon-system
  kubectl delete certificate -n $NS -l app.kubernetes.io/instance=<release>
  kubectl delete secret -n $NS falcon-cg-controller-tls falcon-api-tls falcon-node-sensor-tls falcon-grpc-ca falcon-clusterguard-iar-tls
  helm upgrade <release> <chart> -n <release-namespace> -f <values-file>
  ```

  Turning cert-manager on doesn't need these steps. Helm removes the Secrets it generated, and
  cert-manager issues new ones. Pods that start before cert-manager has issued their certificates
  wait in `ContainerCreating` until it does.
- **You reinstall without cert-manager after uninstalling a release that used it.** `helm uninstall`
  deletes the `Certificate` objects, but cert-manager keeps the Secrets it issued, and the next
  install fails on them:

  ```text
  Error: INSTALLATION FAILED: unable to continue with install: Secret "falcon-cg-controller-tls" in namespace "falcon-system" exists and cannot be imported into the current release: invalid ownership metadata
  ```

  Delete the Secrets, then install again:

  ```bash
  kubectl delete secret -n falcon-system --ignore-not-found \
    falcon-cg-controller-tls falcon-api-tls falcon-node-sensor-tls falcon-grpc-ca falcon-clusterguard-iar-tls
  ```

- **ConfigMap `falcon-kac-meta` is left from an earlier controller.** You set `clusterName` on an
  install or upgrade, and the namespace already has a `falcon-kac-meta` ConfigMap that the
  clusterguard controller or a standalone `falcon-kac` created (see
  [Objects Left After Uninstall](#objects-left-after-uninstall)). The chart creates this ConfigMap
  when `clusterName` is set, so Helm can't import the existing one:

  ```text
  Error: INSTALLATION FAILED: unable to continue with install: ConfigMap "falcon-kac-meta" in namespace "falcon-system" exists and cannot be imported into the current release: invalid ownership metadata
  ```

  Delete the ConfigMap, then install or upgrade again. Keep the other `falcon-kac-*` ConfigMaps;
  they hold the controller's agent ID (AID) and don't block an install.

  ```bash
  kubectl delete configmap falcon-kac-meta -n falcon-system
  ```

#### `Apply failed with N conflicts: conflict with "<manager>"`

Helm 4 upgrades with server-side apply. This error means a field Helm sets was last changed by
another tool, for example `kubectl edit`, `kubectl set image`, or `kubectl scale`. To let Helm take
the fields back, add `--force-conflicts`:

```bash
helm upgrade <release> <chart> -n <release-namespace> -f <values-file> --server-side=true --force-conflicts
```

To keep a manual change, set it in your values file instead, so the next upgrade doesn't revert it.

##### AKS: conflict with `admissionsenforcer` on the webhook `namespaceSelector`

On AKS, `helm upgrade` can fail on the admission webhook configuration:

```text
Error: UPGRADE FAILED: conflict occurred while applying object /validating.falcon-kac.crowdstrike.com admissionregistration.k8s.io/v1, Kind=ValidatingWebhookConfiguration: Apply failed with 2 conflicts: conflicts with "admissionsenforcer" using admissionregistration.k8s.io/v1:
- .webhooks[name="validating.falcon-kac.crowdstrike.com"].namespaceSelector
- .webhooks[name="workload.validating.falcon-kac.crowdstrike.com"].namespaceSelector
```

The [AKS admissions enforcer](https://learn.microsoft.com/en-us/azure/aks/faq#can-admission-controller-webhooks-affect-kube-system-and-internal-aks-namespaces)
adds its own exclusions to the `namespaceSelector` of every admission webhook, to keep `kube-system`
and the AKS system namespaces out of admission control. That makes it an owner of the
`namespaceSelector` field, so Helm's server-side apply stops with a conflict. This happens only when
the release was installed with Helm 4, which installs with server-side apply by default. Releases
installed with Helm 3 upgrade without this error.

Upgrade with `--force-conflicts` so Helm takes back the `namespaceSelector`:

```bash
helm upgrade <release> <chart> -n <release-namespace> -f <values-file> --server-side=true --force-conflicts
```

The enforcer adds its exclusions again after the upgrade, so later upgrades fail the same way. Add
`--force-conflicts` to every `helm upgrade` on AKS.

#### `CREDENTIALS SET AS HELM VALUES`

```text
WARNING: CREDENTIALS SET AS HELM VALUES
  ...
  Move each one to a self-managed secret, then remove it from your values:
    - falcon.cid: set FALCONCTL_OPT_CID in the falconSecret Secret, or use secretsStore
```

The install or upgrade output shows this warning when the release values set a credential. These
values still work, but they are deprecated and support for them will be removed in a future release.
Move each listed value into a secret (see
[Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets)), then remove it from your
values file in the same upgrade that sets `falconSecret`. The chart rejects `falconSecret` combined
with `falcon.cid` or the image analyzer client credentials.

On GKE Autopilot, the chart stores these values in a Secret named `falcon-clusterguard-secret`, and
removes it in the upgrade that switches to `falconSecret`. Name your Secret
`falcon-node-sensor-secret`, the other name the WorkloadAllowlist accepts, so the upgrade doesn't
remove it.

With `--reuse-values`, Helm also reuses the credentials stored in the previous release, even after
you remove them from your values file. Upgrade with `--reset-values` and your full values file, or
clear each listed value. With `--reuse-values`, set it to an empty string; with
`--reset-then-reuse-values`, set it to `null`:

```bash
helm upgrade <release> <chart> -n <release-namespace> --reuse-values \
  --set falconSecret.enabled=true --set falconSecret.secretName=<secret-name> \
  --set falcon.cid=
```

The previous release revisions still store the old values. After the upgrade, rotate the
credentials that were set as values (API client secret, provisioning token, registry
credentials). To remove the old revisions, delete their Secrets. Keep the current revision, or
`helm rollback` no longer works:

```bash
kubectl get secrets -n <release-namespace> -l owner=helm,name=<release>
kubectl delete secret -n <release-namespace> sh.helm.release.v1.<release>.v<N>
```

## Chart Layout

Templates are grouped by component under `templates/`:

| Path                        | Contents                                                                                                                                 |
|:----------------------------|:-----------------------------------------------------------------------------------------------------------------------------------------|
| `templates/` (top level)    | Resources used by more than one component: Secrets, Secrets Store CSI SecretProviderClass, chart-wide validation, `NOTES.txt`            |
| `templates/node-sensor/`    | Node sensor DaemonSet, ConfigMap, RBAC, SCC, PriorityClass, Guardian proxy Service, and the `cleanupOnly` cleanup DaemonSet              |
| `templates/cg-controller/`  | Cluster Guard controller Deployment, webhook configuration, ConfigMap, RBAC, SCC, ResourceQuota, Services, and certificates              |
| `templates/image-analyzer/` | Image Analyzer Deployment or DaemonSet and supporting resources, plus `_helpers.tpl` and `_pod.tpl`                                      |
| `templates/tests/`          | `helm test` hooks                                                                                                                        |

Shared helpers live in `templates/_helpers.tpl`. Templates that compute a checksum of another
template must use its full path under `templates/`, for example
`include (print $.Template.BasePath "/node-sensor/configmap.yaml") .`.
