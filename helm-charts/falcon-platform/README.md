# CrowdStrike Falcon Platform Helm Chart

The Falcon Platform Helm chart deploys CrowdStrike Falcon Kubernetes runtime security with a single
Helm release. It deploys Falcon Cluster Guard (FCG), and optionally the Falcon Container sensor.

> [!NOTE]
> This README covers `falcon-platform` 2.0.0 and later. For `falcon-platform` 1.5.1 and earlier,
> which deploy the separate `falcon-sensor`, `falcon-kac`, and `falcon-image-analyzer` charts, see
> [README-LTS-8_13.md](README-LTS-8_13.md). To upgrade from 1.x, see
> [Migrating to Falcon Cluster Guard (FCG)](#migrating-to-falcon-cluster-guard-fcg).

> [!IMPORTANT]
> **Sensor LTS:** `falcon-platform` 1.5.x is the sensor LTS line. It deploys the `falcon-sensor`
> node sensor, `falcon-kac`, and `falcon-image-analyzer`, and gets security and bug fixes only.
> To stay on the LTS sensors, pin `--version "~1.5"`. `falcon-platform` 2.0.0 and later fail to
> install or upgrade with values for these components; see [Sensor LTS](#sensor-lts).

## Table of Contents
- [Components](#components)
- [Prerequisites](#prerequisites)
- [Install](#install)
- [Verify the Installation](#verify-the-installation)
- [Configuration](#configuration)
  - [Platform Values](#platform-values)
  - [Global Values](#global-values)
  - [Falcon Cluster Guard Values](#falcon-cluster-guard-values)
  - [Falcon Container Sensor Values](#falcon-container-sensor-values)
  - [Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets)
  - [Secrets Store CSI Driver Integration](#secrets-store-csi-driver-integration)
- [Upgrade](#upgrade)
  - [Sensor LTS](#sensor-lts)
- [Uninstall](#uninstall)
  - [Remove FCG Permanently](#remove-fcg-permanently)
- [Migrating to Falcon Cluster Guard (FCG)](#migrating-to-falcon-cluster-guard-fcg)
  - [What Changed](#what-changed)
  - [Step 1 — Run the migration script](#step-1--run-the-migration-script)
  - [Step 2 — Check for deprecated keys](#step-2--check-for-deprecated-keys)
  - [Step 3 — Confirm the image analyzer settings](#step-3--confirm-the-image-analyzer-settings)
  - [Step 4 — Apply the upgrade](#step-4--apply-the-upgrade)
  - [Step 5 — Clean up deprecated namespaces](#step-5--clean-up-deprecated-namespaces)
  - [Example: before and after values](#example-before-and-after-values)
  - [Container sensor + FCG together](#container-sensor--fcg-together)
- [Troubleshooting](#troubleshooting)
  - [Partial Installation - Release Failure](#partial-installation---release-failure)
  - [Upgrade Errors After Migrating to FCG](#upgrade-errors-after-migrating-to-fcg)
  - [Component Logs](#component-logs)

## Components

| Component                                                              | Subchart              | Purpose                                                                                                                | Default  |
|:-----------------------------------------------------------------------|:----------------------|:-----------------------------------------------------------------------------------------------------------------------|:---------|
| [**Falcon Cluster Guard**](/helm-charts/falcon-clusterguard/README.md) | `falcon-clusterguard` | Node sensor DaemonSet, clusterguard controller (admission control and cluster visibility), and optional image analyzer | Enabled  |
| [**Falcon Container Sensor**](/helm-charts/falcon-sensor/README.md)    | `falcon-sensor`       | Sidecar injection for runtime container protection                                                                     | Disabled |

All components install into `falcon-system` by default.

| falcon-platform | falcon-clusterguard | falcon-sensor  |
|:----------------|:--------------------|:---------------|
| `2.0.0`         | `1.0.0`             | `1.37.0`       |

Each `falcon-platform` release pins its subchart versions in [Chart.yaml](./Chart.yaml). To choose
component chart versions yourself, use the individual charts instead.

## Prerequisites

- Helm 3.x
- Falcon Customer ID (CID)
- Cluster permissions to create cluster-scoped resources (cluster-admin) for installation
- Access to the Falcon Cluster Guard image, and the Falcon Container sensor image if you enable it

See [Dependencies](/helm-charts/falcon-clusterguard/README.md#dependencies) in the FCG README for the
full list, including image analyzer API credentials.

## Install

1. Set your environment variables:

   ```bash
   export FALCON_CID=<your-falcon-cid>
   export FCG_IMAGE_REPO=<your-fcg-image-repository>
   export FCG_IMAGE_TAG=<your-fcg-image-tag>
   ```

2. Add the Helm repository:

   ```bash
   helm repo add crowdstrike https://crowdstrike.github.io/falcon-helm
   helm repo update
   ```

3. Create the FCG namespace, the Falcon credentials Secret, and the image pull Secret. See
   [Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets):

   ```bash
   kubectl create namespace falcon-system

   # Write FALCONCTL_OPT_CID=<your-cid> to a file only you can read, then create the Secret from it.
   umask 077; ${EDITOR:-vi} falcon.env
   kubectl create secret generic falcon-secret -n falcon-system --from-env-file=falcon.env
   rm falcon.env

   # Create the image pull Secret from a Docker config.json that is logged in to the registry.
   kubectl create secret docker-registry crowdstrike-pull-secret -n falcon-system \
     --from-file=.dockerconfigjson=$HOME/.docker/config.json
   ```

4. Install the chart. This deploys the FCG node sensor and clusterguard controller into
   `falcon-system`:

   ```bash
   helm install falcon-platform crowdstrike/falcon-platform \
     --namespace falcon-platform \
     --create-namespace \
     --set global.falconSecret.enabled=true \
     --set global.falconSecret.secretName=falcon-secret \
     --set global.containerRegistry.pullSecret=crowdstrike-pull-secret \
     --set falcon-clusterguard.image.repository=$FCG_IMAGE_REPO \
     --set falcon-clusterguard.image.tag=$FCG_IMAGE_TAG
   ```

   `helm install` also creates the `InstallGuardOwner` CRD that FCG needs.

To enable admission control or the image analyzer, see
[Falcon Cluster Guard Values](#falcon-cluster-guard-values).

## Verify the Installation

```bash
# Release status
helm list -n falcon-platform

# FCG workloads
kubectl get daemonsets,deployments,pods -n falcon-system

# Wait for the node sensor and clusterguard controller
kubectl rollout status daemonset/falcon-sensor -n falcon-system
kubectl rollout status deployment/falcon-clusterguard-controller -n falcon-system
```

The node sensor DaemonSet is `falcon-sensor`, and the clusterguard controller Deployment is
`falcon-clusterguard-controller`. With `falcon-clusterguard.nameOverride`, they are
`<nameOverride>-sensor` and `<nameOverride>-controller`. The chart's install notes print the commands
for your release.

## Configuration

Values are applied in this order, with later levels overriding earlier ones:

1. Chart defaults in each subchart
2. `global.*` values, shared by every component
3. Component values, under `falcon-clusterguard.*` or `falcon-sensor.*`

### Platform Values

| Parameter                             | Default         | Description                                                                                                       |
|:--------------------------------------|:----------------|:------------------------------------------------------------------------------------------------------------------|
| `createComponentNamespaces`           | `false`         | Create the component namespaces on install. Install only; it doesn't create namespaces on upgrade.                |
| `falcon-clusterguard.enabled`         | `true`          | Deploy Falcon Cluster Guard                                                                                       |
| `falcon-clusterguard.namespaceOverride` | `falcon-system` | Namespace for FCG                                                                                               |
| `falcon-sensor.enabled`               | `false`         | Deploy the Falcon Container sensor. Also requires `falcon-sensor.container.enabled=true`.                         |
| `falcon-sensor.namespaceOverride`     | `falcon-system` | Namespace for the Falcon Container sensor injector                                                                |

> [!WARNING]
> `createComponentNamespaces` fails if a component namespace already exists. Create namespaces
> yourself before an upgrade that adds a component in a new namespace.

### Global Values

Every component reads these values. Component values override them.

| Parameter                             | Default          | Description                                                                                                                                                           |
|:--------------------------------------|:-----------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `global.falconSecret.enabled`         | `false`          | Read credentials from an existing secret. Required unless `global.secretsStore` is used. See [Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets). |
| `global.falconSecret.secretName`      | `""`             | Name of the existing secret                                                                                                                                           |
| `global.containerRegistry.pullSecret` | `""`             | Name of an existing docker-registry Secret for pulling Falcon images                                                                                                  |
| `global.openshift.enabled`            | `false`          | Enable OpenShift compatibility for FCG. The Falcon Container sensor isn't supported on OpenShift.                                                                     |
| `global.openshift.createSCC`          | `true`           | Create SecurityContextConstraints. Set to `false` to manage SCCs outside of Helm.                                                                                     |
| `global.secretsStore.*`               | —                | Secrets Store CSI Driver settings shared by every component. See [Secrets Store CSI Driver Integration](#secrets-store-csi-driver-integration).                       |
| `global.helmChart`                    | Set by the chart | Chart name and version that components report. Don't override it.                                                                                                     |

> [!NOTE]
> Existing secrets for `falconSecret` or `containerRegistry.pullSecret` must exist in each
> component's namespace before you install.

### Falcon Cluster Guard Values

Set FCG values under `falcon-clusterguard.*`. The
[falcon-clusterguard README](/helm-charts/falcon-clusterguard/README.md) documents every value.

| Parameter                                                             | Description                                                                                                                                                                         |
|:----------------------------------------------------------------------|:------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `falcon-clusterguard.image.repository`, `image.tag`, `image.digest`   | The FCG image. Required.                                                                                                                                                            |
| `falcon-clusterguard.clusterName`                                     | Cluster name for every FCG component. Auto-discovered when unset.                                                                                                                   |
| `falcon-clusterguard.nodeSensor.enabled`                              | Deploy the node sensor DaemonSet. Default: `true`                                                                                                                                   |
| `falcon-clusterguard.clusterguardController.admissionControl.enabled` | Create the admission control webhook. Default: `false`                                                                                                                              |
| `falcon-clusterguard.imageAnalyzer.enabled`                           | Deploy the image analyzer. Default: `false`. Needs API client credentials; see [Image Analyzer Credentials](/helm-charts/falcon-clusterguard/README.md#image-analyzer-credentials). |

For example, to enable admission control and the image analyzer. The image analyzer reads its API
client credentials from the `global.falconSecret` Secret (see
[Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets)):

```yaml
global:
  falconSecret:
    enabled: true
    secretName: falcon-secret

falcon-clusterguard:
  image:
    repository: registry.crowdstrike.com/falcon-clusterguard/release/falcon-clusterguard
    tag: "<fcg-tag>"
  clusterguardController:
    admissionControl:
      enabled: true
  imageAnalyzer:
    enabled: true
```

### Falcon Container Sensor Values

Set container sensor values under `falcon-sensor.*`. The
[falcon-sensor README](/helm-charts/falcon-sensor/README.md#container-sensor-configuration) documents
every value. Node mode (`falcon-sensor.node.enabled`) isn't supported in `falcon-platform` 2.x; FCG runs the node sensor.

| Parameter                                              | Description                                                         |
|:-------------------------------------------------------|:--------------------------------------------------------------------|
| `falcon-sensor.enabled`                                | Set to `true` to deploy the container sensor                        |
| `falcon-sensor.container.enabled`                      | Set to `true`. The install fails if it's `false`.                   |
| `falcon-sensor.container.image.repository`             | Falcon Container sensor image repository                            |
| `falcon-sensor.container.image.tag`                    | Falcon Container sensor image tag, or set `image.digest`            |
| `falcon-sensor.container.image.pullSecrets.enable`     | Set to `true` if the registry requires authentication               |
| `falcon-sensor.container.image.pullSecrets.namespaces` | Comma-separated namespaces that get the pull secret                 |

### Using Existing Kubernetes Secrets

> [!IMPORTANT]
> The chart doesn't accept credentials as Helm values, because Helm stores release values unencrypted.
> Credentials must come from a Secret you create and manage (`global.falconSecret`) or from a secret store
> ([`global.secretsStore`](#secrets-store-csi-driver-integration)). If you set a removed value, such as
> `global.falcon.cid`, the install fails with an error that lists the values to remove.

Unless you use `global.secretsStore`, set `global.falconSecret.enabled=true` and
`global.falconSecret.secretName` to an existing secret in each component's namespace:

| Key                                | Used by                                                                      |
|:-----------------------------------|:-----------------------------------------------------------------------------|
| `FALCONCTL_OPT_CID`                | FCG node sensor and clusterguard controller, and the Falcon Container sensor |
| `FALCONCTL_OPT_PROVISIONING_TOKEN` | Same as above. Optional.                                                     |
| `AGENT_CLIENT_ID`                  | FCG image analyzer. Required when it's enabled.                              |
| `AGENT_CLIENT_SECRET`              | FCG image analyzer. Required when it's enabled.                              |
| `AGENT_CID`                        | FCG image analyzer. Required when it's enabled.                              |

FCG reads one secret, in the FCG namespace. Create it before you install. Read the values from a file
rather than the command line, so they don't end up in your shell history or the process list:

```bash
export FALCON_SECRET_NAME=<your-falcon-secret-name>

kubectl create namespace falcon-system

# falcon.env, one KEY=value per line:
#   FALCONCTL_OPT_CID=<your-cid>
# With the image analyzer enabled, also add:
#   AGENT_CLIENT_ID=<api-client-id>
#   AGENT_CLIENT_SECRET=<api-client-secret>
#   AGENT_CID=<your-cid>
umask 077; ${EDITOR:-vi} falcon.env
kubectl create secret generic $FALCON_SECRET_NAME -n falcon-system --from-env-file=falcon.env
rm falcon.env
```

The chart doesn't create image pull Secrets. If the registry requires authentication, create a
docker-registry Secret in the same namespace, from a Docker config.json that is logged in to the registry:

```bash
kubectl create secret docker-registry crowdstrike-pull-secret -n falcon-system \
  --from-file=.dockerconfigjson=$HOME/.docker/config.json
```

The Falcon Container sensor's injected pods pull the sensor image with the same Secret, so create it in
each namespace in `falcon-sensor.container.image.pullSecrets.namespaces` too, and set
`falcon-sensor.container.image.pullSecrets.enable=true`.

AITap reads the AI-DR collector token from a Secret in each AITap namespace. Create it from a file with
the token, and set `falcon-sensor.container.aitap.useExistingSecret=true` and
`falcon-sensor.container.aitap.aidrSecretName`:

```bash
kubectl create secret generic <aidr-secret-name> -n <aitap-namespace> \
  --from-file=.collector-aidr-token=aidr-token.txt
```

Then install with the secrets:

```bash
helm install falcon-platform crowdstrike/falcon-platform -n falcon-platform \
  --create-namespace \
  --set global.falconSecret.enabled=true \
  --set global.falconSecret.secretName=$FALCON_SECRET_NAME \
  --set global.containerRegistry.pullSecret=crowdstrike-pull-secret \
  --set falcon-clusterguard.image.repository=$FCG_IMAGE_REPO \
  --set falcon-clusterguard.image.tag=$FCG_IMAGE_TAG
```

### Secrets Store CSI Driver Integration

Components can read credentials from an external secret store through the
[Secrets Store CSI Driver](https://secrets-store-csi-driver.sigs.k8s.io/). The supported provider is
[Azure Key Vault](https://azure.github.io/secrets-store-csi-driver-provider-azure/).

Configure the vault once under `global.secretsStore`. Component values override it.

| Parameter                             | Default | Description                                                                                               |
|:--------------------------------------|:--------|:----------------------------------------------------------------------------------------------------------|
| `global.secretsStore.enabled`         | `false` | Read credentials from the secret store for every component                                                |
| `global.secretsStore.provider`        | `""`    | Secret store provider: `azure`                                                                            |
| `global.secretsStore.azure.vaultName` | `""`    | Azure Key Vault name                                                                                      |
| `global.secretsStore.azure.tenantID`  | `""`    | Azure tenant ID                                                                                           |
| `global.secretsStore.azure.clientID`  | `""`    | Azure Workload Identity client ID. Optional; required only when multiple managed identities are assigned. |
| `global.secretsStore.secretName`      | `""`    | Name of the Kubernetes secret the CSI driver creates. Each component has a default.                       |

**Prerequisites (Azure Key Vault):**

- [Secrets Store CSI Driver](https://secrets-store-csi-driver.sigs.k8s.io/getting-started/installation)
- [Azure Key Vault provider](https://azure.github.io/secrets-store-csi-driver-provider-azure/docs/getting-started/installation/)
- [Azure Workload Identity](https://azure.github.io/azure-workload-identity/docs/installation.html) webhook
- AKS cluster with OIDC issuer enabled
- A user-assigned managed identity with the `Key Vault Secrets User` role on the vault, with a federated
  credential for each component's ServiceAccount

**Key Vault secret names:**

| Component                                        | Key Vault secret name                                                  | Synced key                         |
|:-------------------------------------------------|:-----------------------------------------------------------------------|:-----------------------------------|
| FCG node sensor and controller, container sensor | `falcon-cid`                                                           | `FALCONCTL_OPT_CID`                |
| FCG node sensor and controller, container sensor | `secretsStore.provisioningTokenSecretName` in the component (optional) | `FALCONCTL_OPT_PROVISIONING_TOKEN` |
| FCG image analyzer                               | `falcon-client-id`                                                     | `AGENT_CLIENT_ID`                  |
| FCG image analyzer                               | `falcon-client-secret`                                                 | `AGENT_CLIENT_SECRET`              |
| FCG image analyzer                               | `falcon-cid`                                                           | `AGENT_CID`                        |

FCG creates two SecretProviderClasses in its namespace: `<release-fullname>-csi` for the node sensor
and clusterguard controller, and `<release-fullname>-iar-csi` for the image analyzer, so the node
sensor never mounts the image analyzer's API credentials.

> [!NOTE]
> With the secret store enabled, FCG reads every credential from it. Leave `falconSecret` unset.

`global.secretsStore` sets the vault connection only. Azure Workload Identity also needs the
ServiceAccount annotation and pod label on each component:

```yaml
global:
  secretsStore:
    enabled: true
    provider: azure
    azure:
      vaultName: "my-keyvault"
      tenantID: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"

falcon-clusterguard:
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
  imageAnalyzer:          # only when the image analyzer is enabled
    serviceAccount:
      annotations:
        azure.workload.identity/client-id: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
    podLabels:
      azure.workload.identity/use: "true"
```

With the Falcon Container sensor, add the same annotation under
`falcon-sensor.serviceAccount.annotations` and the label under `falcon-sensor.container.podLabels`.

## Upgrade

Upgrade with your values file. Use the chart version that you upgrade to:

```bash
helm repo update
helm upgrade falcon-platform crowdstrike/falcon-platform --version <chart-version> \
  -n falcon-platform \
  -f my-values.yaml
```

To change only the FCG image, upgrade with your values file and the new tag:

```bash
helm upgrade falcon-platform crowdstrike/falcon-platform --version <chart-version> \
  -n falcon-platform \
  -f my-values.yaml \
  --set falcon-clusterguard.image.tag=<new-fcg-tag>
```

Before an upgrade that adds a component in a new namespace, create that namespace:
`createComponentNamespaces` only runs on install.

### Sensor LTS

`falcon-platform` 2.0.0 removed the sensor LTS components: `falcon-sensor` node mode, `falcon-kac`,
and `falcon-image-analyzer`. To keep running them, stay on the 1.5.x line, which deploys
`falcon-sensor` 1.37.x, `falcon-kac` 1.7.x, and `falcon-image-analyzer` 1.2.x:

```bash
helm upgrade falcon-platform crowdstrike/falcon-platform --version "~1.5" \
  -n falcon-platform \
  -f my-values.yaml
```

The 1.x charts get security and bug fixes only. New features, including Falcon Container sensor
features, ship only in 2.x. See [README-LTS-8_13.md](README-LTS-8_13.md) to configure 1.5.x.

`falcon-platform` 2.0.0 and later fail before changing the cluster if the values still configure an
LTS component: `falcon-kac` or `falcon-image-analyzer` values other than `enabled: false`, or
`falcon-sensor.node.enabled=true`. So an upgrade from 1.x with your existing values or
`--reuse-values` fails, and doesn't remove the LTS sensors. To move to FCG, migrate your values first; see
[Migrating to Falcon Cluster Guard (FCG)](#migrating-to-falcon-cluster-guard-fcg).

> [!TIP]
> If you manage `falcon-platform` with a version range, such as Renovate or an Argo CD `targetRevision`,
> pin it to `~1.5` so a 2.x release isn't picked up.

## Uninstall

```bash
helm uninstall falcon-platform -n falcon-platform
```

`helm uninstall` removes the FCG workloads but not `/opt/CrowdStrike` on the nodes, so a later
reinstall reuses each node's agent ID (AID). It also leaves the `InstallGuardOwner` CRD and some
objects the clusterguard controller creates at runtime; see
[Uninstall Helm Chart](/helm-charts/falcon-clusterguard/README.md#uninstall-helm-chart) in the FCG
README.

To disable one component instead, upgrade with it disabled, for example
`--set falcon-sensor.enabled=false`.

### Remove FCG Permanently

To also remove `/opt/CrowdStrike` from every node, run a separate cleanup release after you uninstall:

```bash
helm uninstall falcon-platform -n falcon-platform

helm install falcon-cleanup crowdstrike/falcon-platform -n falcon-platform \
  -f my-values.yaml --set falcon-clusterguard.cleanupOnly=true
kubectl rollout status daemonset/falcon-cleanup-falcon-clusterguard-node-cleanup -n falcon-system --timeout=10m
helm uninstall falcon-cleanup -n falcon-platform

kubectl delete crd installguardowners.falcon.crowdstrike.com
```

> [!WARNING]
> Run the cleanup only to remove FCG permanently. It removes the sensor and its AID from every node.

Delete the CRD only if no other FCG release uses it. See
[Remove FCG Permanently](/helm-charts/falcon-clusterguard/README.md#remove-fcg-permanently) in the FCG
README for details and troubleshooting.

## Migrating to Falcon Cluster Guard (FCG)

Falcon Cluster Guard (`falcon-clusterguard`) replaces `falcon-sensor` (node mode), `falcon-kac`,
and `falcon-image-analyzer` with a single chart and container image. Follow these steps to upgrade
from `falcon-platform` 1.x. To stay on the LTS sensors instead, see [Sensor LTS](#sensor-lts).

> [!IMPORTANT]
> `falcon-sensor` is still a dependency, for the Falcon Container sensor only. If you run the
> container sensor (`container.enabled: true`), keep `falcon-sensor` enabled.
> `falcon-kac` and `falcon-image-analyzer` are no longer dependencies; FCG provides their features.
> The upgrade fails if your values still configure `falcon-kac` or `falcon-image-analyzer` (anything
> other than `enabled: false`), or set `falcon-sensor.node.enabled=true`.

### What Changed

| Area             | Before (1.x)                                                | After (2.x)                                                                           |
|:-----------------|:------------------------------------------------------------|:--------------------------------------------------------------------------------------|
| Node sensor      | `falcon-sensor.node.*`                                      | `falcon-clusterguard.nodeSensor.*`. `falcon-sensor` node mode is no longer supported. |
| Container sensor | `falcon-sensor.container.*`                                 | **Unchanged**                                                                         |
| KAC              | `falcon-kac` subchart, `falcon-kac.*`                       | `falcon-clusterguard.clusterguardController.*`. `falcon-kac` subchart removed.        |
| Image scanning   | `falcon-image-analyzer` subchart, `falcon-image-analyzer.*` | `falcon-clusterguard.imageAnalyzer.*`. `falcon-image-analyzer` subchart removed.      |
| IAR mode         | `deployment.enabled` or `daemonset.enabled`                 | `falcon-clusterguard.imageAnalyzer.mode` (`deployment` or `daemonset`)                |
| Container image  | Separate images per component                               | Single FCG image                                                                      |
| Namespace        | `falcon-system`, `falcon-kac`, `falcon-image-analyzer`      | `falcon-system` for FCG                                                               |

### Step 1 — Run the migration script

The migration script remaps your existing values file to the FCG schema.

If you installed with `--set` flags, or don't have your current values file, export the release's
values first:

```bash
helm get values falcon-platform -n falcon-platform -o yaml > my-values.yaml
```

**Prerequisites:**
```bash
pip3 install ruamel.yaml
```

**Preview the migration (no files written):**
```bash
python3 scripts/migration/migrate-to-fcg.py --platform-values my-values.yaml --fcg-image-repo <fcg-repo> --fcg-image-tag <fcg-tag> --acknowledge-falcon-secret --dry-run
```

`falcon-platform` 2.x doesn't accept credentials as Helm values. The script removes them, such as
`global.falcon.cid` and `imageAnalyzer.crowdstrikeConfig.clientID`/`clientSecret`, and sets
`falconSecret` to a `falcon-secret` Secret instead. A removed registry config JSON is replaced by a
`crowdstrike-pull-secret` pull Secret. `--acknowledge-falcon-secret` confirms that you'll create and
manage these Secrets. Without it, the script writes nothing, prints the `kubectl create secret`
commands to run, and exits with status 1.

> [!NOTE]
> The script has no default FCG image repository, tag, or digest yet. Pass `--fcg-image-repo`
> and `--fcg-image-tag` (or `--fcg-image-digest`), or enter them when the script prompts.
> Default values will be added once FCG is generally available.

Review the warnings printed to stderr — they flag deprecated keys and anything that needs
manual attention before proceeding.

**Write the migrated file:**
```bash
python3 scripts/migration/migrate-to-fcg.py --platform-values my-values.yaml --fcg-image-repo <fcg-repo> --fcg-image-tag <fcg-tag> --acknowledge-falcon-secret --output my-values-fcg.yaml
```

Create the Secrets that the script prints in the FCG namespace before you upgrade. See
[Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets).

**Diff the result:**
```bash
diff my-values.yaml my-values-fcg.yaml
```

The script stops with an error if a values file can't be migrated, for example invalid YAML or a
file passed with the wrong flag. Add `--validate` to check that the migrated values render with the
`falcon-clusterguard` chart (requires `helm`).

> [!NOTE]
> See [`scripts/migration/README.md`](../../scripts/migration/README.md) for full script documentation, including
> all key mappings, renamed resource keys, and how deprecated keys are annotated in the output.

### Step 2 — Check for deprecated keys

The script drops keys that have no FCG equivalent and prints a warning for each one. Comments in
your values file move with their keys; comments that couldn't be placed, because their key was
dropped or its value changed, are listed in a warning. Review the warnings, particularly for:

| Deprecated key | Action |
|----------------|--------|
| `falcon-sensor.node.backend` | Removed automatically — FCG auto-selects eBPF/kernel |
| `falcon-sensor.node.image.digest`, `falcon-kac.image.digest` | Removed with a warning — the digest belongs to the old image; set `falcon-clusterguard.image.digest` to the FCG image digest if you pin by digest |
| `falcon-image-analyzer.image.repository` / `tag` / `digest` | Removed automatically — the image analyzer runs from the FCG image |
| `falcon-image-analyzer.crowdstrikeConfig.existingSecret` | Removed with a warning — add `AGENT_CLIENT_ID`, `AGENT_CLIENT_SECRET`, and `AGENT_CID` to `falcon-clusterguard.falconSecret` instead |
| `falcon-image-analyzer.secretsStore.*` | Removed with a warning — configure `falcon-clusterguard.secretsStore`, which covers every FCG component |

### Step 3 — Confirm the image analyzer settings

The image analyzer now runs inside FCG, in the FCG namespace and from the FCG image. The migration
script moves `falcon-image-analyzer.*` values to `falcon-clusterguard.imageAnalyzer.*`. It removes
`crowdstrikeConfig.clientID` and `clientSecret`; add them to the `falconSecret` Secret as
`AGENT_CLIENT_ID`, `AGENT_CLIENT_SECRET`, and `AGENT_CID`:

```yaml
falcon-clusterguard:
  imageAnalyzer:
    enabled: true
  falconSecret:
    enabled: true
    secretName: falcon-secret
```

Some settings move outside `imageAnalyzer` because FCG shares them across components:

| Standalone `falcon-image-analyzer` value | FCG value                                                                                                  |
|------------------------------------------|------------------------------------------------------------------------------------------------------------|
| `daemonset.enabled: true`                | `imageAnalyzer.mode: daemonset` (`agentRuntime`, `agentRuntimeSocket`, and `securityContext` move with it) |
| `crowdstrikeConfig.clusterName`          | `clusterName` (top level)                                                                                  |
| `crowdstrikeConfig.cid`                  | Removed. Add it to the `falconSecret` Secret as `FALCONCTL_OPT_CID` and `AGENT_CID`                        |
| `azure.*`                                | `azure.*` (top level)                                                                                      |
| `gcp.enabled`                            | `gke.enabled`                                                                                              |
| `openshift.sccName`                      | `openshift.iarSCCName`                                                                                     |

`kac.namespace` and `namespaceOverride` are no longer used. The output has no
`falcon-image-analyzer` block, because `falcon-platform` no longer includes that subchart. See
[`scripts/migration/README.md`](../../scripts/migration/README.md) for the full list of image analyzer mappings.

### Step 4 — Apply the upgrade

Apply the `InstallGuardOwner` CRD that FCG adds, then upgrade. `helm upgrade` doesn't install CRDs, so the upgrade
fails without it. Use the `falcon-platform` chart version that you upgrade to:

```bash
helm show crds crowdstrike/falcon-platform --version <chart-version> | kubectl apply --server-side -f -

helm upgrade falcon-platform crowdstrike/falcon-platform --version <chart-version> \
  -n falcon-platform \
  -f my-values-fcg.yaml
```

Don't add `--reuse-values`. The migrated file already contains all of your settings, and
`--reuse-values` would bring back the old `falcon-sensor.node`, `falcon-kac`, and
`falcon-image-analyzer` values, which fail the upgrade. See [Upgrade Errors After Migrating to FCG](#upgrade-errors-after-migrating-to-fcg)
if the upgrade fails.

> [!NOTE]
> The upgrade removes the `falcon-kac` and `falcon-image-analyzer` subcharts' objects and the old
> `falcon-sensor` node DaemonSet, and creates FCG's in the same release. You don't need to disable them
> first. The old `falcon-sensor` cleanup DaemonSet doesn't run, because it only runs on
> `helm uninstall`, so each node keeps its agent ID (AID). The FCG image analyzer starts in the FCG
> namespace in the same upgrade.

> [!IMPORTANT]
> If you also run `falcon-sensor` (node mode), `falcon-kac`, or `falcon-image-analyzer` as separate
> Helm releases outside `falcon-platform`, uninstall them before this upgrade. FCG creates some of
> the same objects, such as the ValidatingWebhookConfiguration `validating.falcon-kac.crowdstrike.com`
> and the `falcon-sensor` DaemonSet, and Helm won't take them over from another release. To keep each
> node's agent ID (AID), uninstall `falcon-sensor` with `--no-hooks` so its cleanup doesn't remove the
> AID. See [Migrating from falcon-sensor and falcon-kac](../falcon-clusterguard/README.md#migrating-from-falcon-sensor-and-falcon-kac)
> for the full list.

### Step 5 — Clean up deprecated namespaces

Once the upgrade is confirmed stable:

```bash
kubectl delete ns falcon-kac falcon-image-analyzer
```

### Example: before and after values

**Before:**
```yaml
global:
  falcon:
    cid: 1234567890ABCDEF1234567890ABCDEF-12

falcon-sensor:
  enabled: true
  namespaceOverride: falcon-system
  node:
    clusterName: "my-cluster"
    daemonset:
      tolerations:
        - key: "node-role.kubernetes.io/master"
          operator: "Exists"
          effect: "NoSchedule"

falcon-kac:
  enabled: true
  clusterName: "my-cluster"
  admissionControl:
    enabled: true
  clusterVisibility:
    resourceWatcher:
      enabled: true
  falconClientResources:
    limits:
      memory: 384Mi
    requests:
      cpu: 250m
      memory: 384Mi

falcon-image-analyzer:
  enabled: true
  deployment:
    enabled: true
  crowdstrikeConfig:
    clientID: "<falcon-api-client-id>"
    clientSecret: "<falcon-api-client-secret>"
```

The 1.x values above set credentials as plain values. The script removes them and points FCG at a `falcon-secret` Secret that you create before you upgrade.

**After (output of migration script):**
```yaml
global:
  falconSecret:
    enabled: true
    secretName: falcon-secret

# falcon-sensor.node is deprecated — replaced by falcon-clusterguard.nodeSensor.*
# falcon-kac is deprecated — replaced by falcon-clusterguard.clusterguardController.*
# falcon-image-analyzer is deprecated — replaced by falcon-clusterguard.imageAnalyzer.*

falcon-clusterguard:
  enabled: true
  namespaceOverride: falcon-system
  clusterName: "my-cluster"
  image:
    repository: registry.crowdstrike.com/falcon-clusterguard/release/falcon-clusterguard
    tag: 8.14.0-12345-1
  nodeSensor:
    daemonset:
      tolerations:
        - key: "node-role.kubernetes.io/master"
          operator: "Exists"
          effect: "NoSchedule"
    serviceAccount:
      name: crowdstrike-falcon-sa

  clusterguardController:
    admissionControl:
      enabled: true
    resources:
      client:  # was: falconClientResources
        limits:
          memory: 384Mi
        requests:
          cpu: 250m
          memory: 384Mi
    serviceAccount:
      name: falcon-kac-sa
    visibility:
      resourceWatcher:
        enabled: true

  imageAnalyzer:
    enabled: true
  falconSecret:
    enabled: true
    secretName: falcon-secret
```

### Container sensor + FCG together

To run the Falcon Container sensor with FCG, enable both `falcon-sensor` and `falcon-clusterguard`:

```yaml
# Credentials for both, including the image analyzer's AGENT_* keys
global:
  falconSecret:
    enabled: true
    secretName: falcon-secret

# Falcon Container sensor — stays on the falcon-sensor chart
falcon-sensor:
  enabled: true
  node:
    enabled: false        # node mode moved to falcon-clusterguard
  container:
    enabled: true
    image:
      repository: registry.crowdstrike.com/falcon-container/release/falcon-container
      tag: "<falcon-container-tag>"

# Node sensor, clusterguard controller, and image analyzer — falcon-clusterguard
falcon-clusterguard:
  enabled: true
  image:
    repository: registry.crowdstrike.com/falcon-clusterguard/release/falcon-clusterguard
    tag: "<fcg-tag>"
  imageAnalyzer:
    enabled: true
```

Set `falcon-clusterguard.nodeSensor.enabled: false` only if you don't want the FCG node sensor.

## Troubleshooting

### Partial Installation - Release Failure

If permissions or cluster setup are missing, Helm can create the release but mark it `failed` after
installing only some components. After you fix the cause, either uninstall and reinstall, or run
`helm upgrade --install` with your values file.

### Upgrade Errors After Migrating to FCG

#### `no matches for kind "InstallGuardOwner"`

```text
Error: UPGRADE FAILED: resource mapping not found for name: "falcon-clusterguard" namespace: "" from "": no matches for kind "InstallGuardOwner" in version "falcon.crowdstrike.com/v1alpha1"
```

The upgrade ran before the `InstallGuardOwner` CRD was applied. Apply it, then run the upgrade again:

```bash
helm show crds crowdstrike/falcon-platform --version <chart-version> | kubectl apply --server-side -f -
```

#### `falcon-platform 2.0.0 no longer deploys falcon-kac, falcon-image-analyzer, or the falcon-sensor node sensor`

Your values still configure an LTS component. The error lists each value to fix. This usually comes
from `--reuse-values`, which brings back the values from the previous release, or from a values
file that wasn't migrated. The upgrade made no changes to the cluster.

`falcon-kac` and `falcon-image-analyzer` may stay in your values with only `enabled: false`. If both
are disabled, though, the values are a 1.x configuration that runs only the `falcon-sensor` node
sensor, so the upgrade fails until you remove both blocks. That confirms you're replacing the node
sensor with FCG's.

Either:

- Migrate to FCG: upgrade with only the migrated values file, as shown in
  [Step 4](#step-4--apply-the-upgrade).
- Stay on the LTS sensors: upgrade with `--version "~1.5"`; see [Sensor LTS](#sensor-lts).

#### `falcon-platform doesn't accept credentials as Helm values`

Your values set a credential, such as `global.falcon.cid`, that falcon-platform 2.x no longer
accepts. The error lists each value to remove and where it goes instead. The upgrade made no changes
to the cluster. Create the secrets (see [Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets)),
then remove the values from your values file. The [migration script](#step-1--run-the-migration-script)
removes them for you and prints the secrets to create.

With `--reuse-values`, the credentials from the previous release come back. Upgrade with only your
values file instead, as shown in [Step 4](#step-4--apply-the-upgrade).

The previous release revisions still store the old values. After the upgrade, rotate the
credentials that were set as values (API client secret, provisioning token, registry
credentials, AI-DR collector token). To remove the old revisions, delete their
`sh.helm.release.v1.<release>.v<N>` Secrets, keeping the current revision.

#### `falcon-sensor.enabled=true deploys no sensor`

`falcon-sensor.enabled` is `true`, but `falcon-sensor.container.enabled` isn't. `falcon-platform`
only deploys the Falcon Container sensor from `falcon-sensor`. Set
`falcon-sensor.container.enabled: true`, or set `falcon-sensor.enabled: false` if you don't run the
container sensor.

#### Two node sensor pods on a node during the upgrade

The old node sensor DaemonSet has a different name from FCG's `falcon-sensor` DaemonSet, for example
the default `falcon-platform-falcon-sensor`. During the upgrade, both can run for a short time, so each
node briefly runs an old and a new node sensor pod. The old pods stop when Helm deletes the old
DaemonSet in the same upgrade.

#### Other upgrade errors

For `field is immutable`, `cannot be imported into the current release`, and server-side apply
conflict errors, see [Upgrade Errors](../falcon-clusterguard/README.md#upgrade-errors) in the
`falcon-clusterguard` README.

### Component Logs

To enable debug logging, upgrade with your values file and the debug setting.

**FCG node sensor and clusterguard controller:**

```bash
helm upgrade falcon-platform crowdstrike/falcon-platform --version <chart-version> -n falcon-platform \
  -f my-values.yaml \
  --set falcon-clusterguard.falcon.trace=debug

kubectl logs -n falcon-system daemonset/falcon-sensor
kubectl logs -n falcon-system deployment/falcon-clusterguard-controller --all-containers
```

To set the trace level for only one of them, use `falcon-clusterguard.nodeSensor.falcon.trace` or
`falcon-clusterguard.clusterguardController.falcon.trace`.

**FCG image analyzer:**

```bash
helm upgrade falcon-platform crowdstrike/falcon-platform --version <chart-version> -n falcon-platform \
  -f my-values.yaml \
  --set falcon-clusterguard.imageAnalyzer.log.verbosity=debug

kubectl logs -n falcon-system -l app=falcon-image-analyzer
```

**Falcon Container sensor:**

```bash
helm upgrade falcon-platform crowdstrike/falcon-platform --version <chart-version> -n falcon-platform \
  -f my-values.yaml \
  --set falcon-sensor.falcon.trace=debug

kubectl logs -n falcon-system deployment/falcon-sensor-injector
```

See the [falcon-clusterguard](/helm-charts/falcon-clusterguard/README.md#troubleshooting) and
[falcon-sensor](/helm-charts/falcon-sensor/README.md#troubleshooting) READMEs for more troubleshooting.
