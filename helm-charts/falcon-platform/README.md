# CrowdStrike Falcon Platform Helm Chart

> [!IMPORTANT]
> **Announcement:** In January 2027, the Falcon sensor for Linux (DaemonSet), Kubernetes Admission Controller (KAC), and Image Assessment at Runtime (IAR) will be consolidated into Falcon Cluster Guard. Read the [Falcon Cluster Guard Announcement](https://github.com/CrowdStrike/falcon-helm/blob/main/FALCON_CLUSTER_GUARD.md) to prepare your environment.

The Falcon Platform Helm Chart deploys the complete CrowdStrike Falcon Kubernetes runtime security
platform. This umbrella chart manages all individual Falcon components as dependencies, providing
unified deployment and configuration.

## Table of Contents
- [Overview](#overview)
  - [Components](#components)
  - [Falcon Platform Support for Falcon Component Subcharts](#falcon-platform-support-for-falcon-component-subcharts)
  - [Namespace Isolation Strategy](#namespace-isolation-strategy)
  - [Sensor Uninstall and Maintenance Protection](#sensor-uninstall-and-maintenance-protection)
- [Prerequisites](#prerequisites)
  - [Minimum Requirements](#minimum-requirements)
- [Deploy the Falcon Platform](#deploy-the-falcon-platform)
- [Verify Falcon Platform Deployment](#verify-falcon-platform-deployment)
  - [Check Installation Status](#check-installation-status)
  - [Verify Individual Component Health](#verify-individual-component-health)
- [Configure Falcon Platform](#configure-falcon-platform)
  - [Configuration Priority](#configuration-priority)
  - [Component-Specific Requirements](#component-specific-requirements)
  - [Falcon Platform Configuration](#falcon-platform-configuration)
  - [Global Configuration](#global-configuration)
  - [Component-Specific Configuration](#component-specific-configuration)
  - [Using Existing Kubernetes Secrets](#using-existing-kubernetes-secrets)
  - [Secrets Store CSI Driver Integration](#secrets-store-csi-driver-integration)
- [Upgrade Strategy](#upgrade-strategy)
  - [Install/Reinstall a Single Component](#installreinstall-a-single-component)
  - [Upgrade the Falcon Platform Helm Chart Version](#upgrade-the-falcon-platform-helm-chart-version)
  - [Individual Component Updates](#individual-component-updates)
- [Uninstall](#uninstall)
  - [Uninstall a Single Component](#uninstall-a-single-component)
  - [Uninstall the Falcon Platform Helm Chart](#uninstall-the-falcon-platform-helm-chart)
- [Migrating from Individual Component Helm Charts](#migrating-from-individual-component-helm-charts)
- [Migrating to Falcon Cluster Guard (FCG)](#migrating-to-falcon-cluster-guard-fcg)
  - [What changed](#what-changed)
  - [Run the migration script](#step-1--run-the-migration-script)
  - [Step 4 — Apply the upgrade](#step-4--apply-the-upgrade)
  - [Step 5 — Clean up deprecated namespaces](#step-5--clean-up-deprecated-namespaces)
  - [Example: before and after values](#example-before-and-after-values)
  - [Container sensor + FCG together](#container-sensor--fcg-together)
- [Troubleshooting](#troubleshooting)
  - [Partial Falcon Platform Installation - Release Failure](#partial-falcon-platform-installation---release-failure)
  - [Upgrade Errors After Migrating to FCG](#upgrade-errors-after-migrating-to-fcg)
  - [Falcon Sensor Troubleshooting Guides](#falcon-sensor-troubleshooting-guides)
  - [Falcon Image Analyzer Troubleshooting Guides](#falcon-image-analyzer-troubleshooting-guides)
  - [Component Logs](#component-logs)

## Overview

The Falcon Platform Helm chart allows you to deploy and manage the entire CrowdStrike Falcon
Kubernetes runtime security stack with a single Helm installation. It coordinates the deployment
of multiple security components while providing centralized configuration management and deployment
orchestration.

### Components
The platform manages three core security components as dependencies, with the Falcon Sensor
supporting one of two deployment modes.

| Component                                                                 | Purpose                                                 | Default Status |
|---------------------------------------------------------------------------|---------------------------------------------------------|----------------|
| [**Falcon Node Sensor**](/helm-charts/falcon-sensor/README.md)            | Daemonset for runtime node protection and monitoring    | Enabled        |
| [**Falcon Container Sensor**](/helm-charts/falcon-sensor/README.md)       | Sidecar for runtime container protection and monitoring | Disabled       |
| [**Falcon KAC**](/helm-charts/falcon-kac/README.md)                       | Kubernetes admission controller for policy enforcement  | Enabled        |
| [**Falcon Image Analyzer**](/helm-charts/falcon-image-analyzer/README.md) | Container image vulnerability scanning and assessment   | Enabled        |

### Falcon Platform Support for Falcon Component Subcharts
The Falcon Platform uses Helm's dependency management system to orchestrate multiple subcharts.
Each component is declared as a dependency in the umbrella chart's [Chart.yaml](./Chart.yaml)
file with specific version constraints. Helm automatically downloads and manages the specified
versions of each component chart during installation.

The table below shows the subchart versions bundled with each falcon-platform release.

| falcon-platform | falcon-sensor | falcon-kac | falcon-image-analyzer |
|:----------------|:--------------|:-----------|:----------------------|
| `1.5.1`         | `1.37.0`      | `1.7.0`    | `1.2.1`               |
| `1.5.0`         | `1.37.0`      | `1.7.0`    | `1.2.0`               |
| `1.4.0`         | `1.36.0`      | `1.6.0`    | `1.1.20`              |
| `1.3.0`         | `1.35.0`      | `1.6.0`    | `1.1.20`              |
| `1.2.0`         | `1.34.2`      | `1.6.0`    | `1.1.18`              |
| `1.1.0`         | `1.34.1`      | `1.5.2`    | `1.1.17`              |
| `1.0.0`         | `1.34.1`      | `1.5.1`    | `1.1.16`              |


<details>
<summary><b>falcon-platform 1.5.1</b></summary>

| Component                 | Helm Version | Sensor Version | Notes                                                          |
|:--------------------------|:-------------|:---------------|:---------------------------------------------------------------|
| falcon-sensor (node)      | `1.37.0`     | `>= 7.40`      | Deprecated backend option. Added new CrowdStrike config volume |
| falcon-sensor (container) | `1.37.0`     | `>= 7.37`      | —                                                              |
| falcon-kac                | `1.7.0`      | `>= 7.33`      | Fixes missing endpointslices permissions                       |
| falcon-image-analyzer     | `1.2.1`      | `>= 1.0.26`    | Added `log.verbosity`                                          |

</details>

<details>
<summary><b>falcon-platform 1.5.0</b></summary>

| Component                 | Helm Version | Sensor Version | Notes                                                          |
|:--------------------------|:-------------|:---------------|:---------------------------------------------------------------|
| falcon-sensor (node)      | `1.37.0`     | `>= 7.40`      | Deprecated backend option. Added new CrowdStrike config volume |
| falcon-sensor (container) | `1.37.0`     | `>= 7.37`      | —                                                              |
| falcon-kac                | `1.7.0`      | `>= 7.33`      | Fixes missing endpointslices permissions                       |
| falcon-image-analyzer     | `1.2.0`      | `>= 1.0.24`    | —                                                              |

</details>

<details>
<summary><b>falcon-platform 1.4.0</b></summary>

| Component | Helm Version | Sensor Version | Notes |
|:----------|:--------|:---------------|:------|
| falcon-sensor (node) | `1.36.0` | `>= 7.35` | — |
| falcon-sensor (container) | `1.36.0` | `>= 7.37` | Added AI-DR support. |
| falcon-kac | `1.6.0` | `>= 7.33` | — |
| falcon-image-analyzer | `1.1.20` | `>= 1.0.24` | — |

</details>

<details>
<summary><b>falcon-platform 1.3.0</b></summary>

| Component | Helm Version | Sensor Version | Notes |
|:----------|:--------|:---------------|:------|
| falcon-sensor (node) | `1.35.0` | `>= 7.35` | Added Falcon Data Protection for Cloud support for self-managed Kubernetes clusters. |
| falcon-sensor (container) | `1.35.0` | `>= 7.31` | — |
| falcon-kac | `1.6.0` | `>= 7.33` | — |
| falcon-image-analyzer | `1.1.20` | `>= 1.0.24` | falcon-imageanalyzer images now use a non-regionalized unified image repo, starting with 1.0.24. |

</details>

<details>
<summary><b>falcon-platform 1.2.0</b></summary>

| Component | Helm Version | Sensor Version | Notes |
|:----------|:--------|:---------------|:------|
| falcon-sensor (node) | `1.34.2` | `>= 7.31` | — |
| falcon-sensor (container) | `1.34.2` | `>= 7.31` | falcon-container images now use a non-regionalized unified image repo, starting with 7.33. |
| falcon-kac | `1.6.0` | `>= 7.33` | Added KAC extended resource monitoring capabilities which require additional RBAC permissions.<br/>falcon-kac images now use a non-regionalized unified image repo, starting with 7.33. |
| falcon-image-analyzer | `1.1.18` | `>= 1.0.21` | — |

</details>

<details>
<summary><b>falcon-platform 1.1.0</b></summary>

| Component | Helm Version | Sensor Version | Notes |
|:----------|:--------|:---------------|:------|
| falcon-sensor (node) | `1.34.1` | `>= 7.31` | — |
| falcon-sensor (container) | `1.34.1` | `>= 7.31` | — |
| falcon-kac | `1.5.2` | `<= 7.32` | Added `falconImageAnalyzerNamespace` param to support communication with Falcon Image Analyzer. |
| falcon-image-analyzer | `1.1.17` | `>= 1.0.21` | Added Image Analyzer Agent service to allow Falcon KAC to request image scan data. |

</details>

<details>
<summary><b>falcon-platform 1.0.0</b></summary>

| Component | Version | Sensor Version | Notes |
|:----------|:--------|:---------------|:------|
| falcon-sensor (node) | `1.34.1` | `>= 7.31` | falcon-sensor images now use a non-regionalized unified image repo, starting with 7.31. |
| falcon-sensor (container) | `1.34.1` | `>= 7.31` | — |
| falcon-kac | `1.5.1` | `<= 7.32` | — |
| falcon-image-analyzer | `1.1.16` | — | — |

</details>

### Namespace Isolation Strategy
Each Falcon component operates in its own dedicated namespace.

> [!NOTE]
> Either the Falcon Sensor for Linux (Node) or Falcon Sensor for Linux (Container) is deployed, but not both.

| Namespace             | Component                                      |
|-----------------------|------------------------------------------------|
| falcon-system         | Falcon Sensor for Linux (Node)                 |
| falcon-system         | Falcon Sensor for Linux (Container)            |
| falcon-kac            | Falcon Kubernetes Admission Controller (KAC)   |
| falcon-image-analyzer | Falcon Image Assessment at Runtime agent (IAR) |

This isolation provides security boundaries with individual RBAC policies and service accounts,
independent resource quotas and limits per component, and operational isolation where component
failures don't impact other components.

### Sensor uninstall and maintenance protection
Important notes for Kubernetes and other container deployments of the Falcon sensor.
- **Falcon Node sensor for Linux with sensor version 7.33 and earlier:** We do not recommend enabling the **Uninstall and maintenance protection** policy setting for DaemonSet deployments. This setting can cause operational issues that require manual intervention.
- **Falcon Node sensor for Linux with sensors version 7.34 and later:** DaemonSet deployments do not support the **Uninstall and maintenance protection** policy setting and automatically ignores it.
- **Falcon Container sensor for Linux:** Deployed as a sidecar container within application pods. This sensor does not support the **Uninstall and maintenance protection** policy setting and automatically ignores it.

## Prerequisites
### Minimum Requirements
- Helm 3.x
- Falcon Customer ID (CID)
- Appropriate cluster permissions (cluster-admin) for installation
- Falcon registry access to pull Falcon component container images
- Falcon OAuth client credentials
  - Required Permissions:
    - Falcon Container CLI: Write
    - Falcon Container Image: Read/Write
    - Falcon Images Download: Read
    - Sensor Download: Read

## Deploy the Falcon Platform

> [!NOTE]
> - The falcon-platform Helm chart uses the latest version of each Falcon component subchart and does not allow version customization for individual subcharts. For granular version control, use the individual Falcon component Helm charts instead.
> - The falcon-platform Helm chart creates dedicated namespaces for each Falcon component automatically. For optimal security and resource management, we recommend deploying each component in its own dedicated namespace.
> - The falcon-platform Helm chart treats all CrowdStrike components as a single deployment. Running `helm uninstall` will remove all components - follow the [guide here](#uninstall-a-single-component) to uninstall a single component.

### 1. Set your environment variables:
```bash
export FALCON_CID=<your-falcon-cid>
export ENCODED_DOCKER_CONFIG=<your-base64-encoded-docker-config>
export SENSOR_REGISTRY=<your-sensor-registry>
export SENSOR_IMAGE_TAG=<your-falcon-sensor-image-tag>
export KAC_REGISTRY=<your-kac-registry>
export KAC_IMAGE_TAG=<your-falcon-kac-image-tag>
export IAR_REGISTRY=<your-iar-registry>
export IAR_IMAGE_TAG=<your-falcon-iar-image-tag>
export CLUSTER_NAME=<your-cluster-name>
export FALCON_CLIENT_ID=<your-falcon-client-id>
export FALCON_CLIENT_SECRET=<your-falcon-client-secret>
```

### 2. Add the Helm Repository
```bash
helm repo add crowdstrike https://crowdstrike.github.io/falcon-helm
helm repo update
```

### 3. Deploy the Helm Chart

Deploy all 3 components using `--set` arguments to pass configuration values directly. The
`createComponentNamespaces=true` setting automatically creates the required namespaces for each
component.

```bash
helm install falcon-platform crowdstrike/falcon-platform --version 1.0.0 \
  --namespace falcon-platform \
  --create-namespace \
  --set createComponentNamespaces=true \
  --set global.falcon.cid=$FALCON_CID \
  --set global.containerRegistry.configJSON=$ENCODED_DOCKER_CONFIG \
  --set falcon-sensor.node.image.repository=$SENSOR_REGISTRY \
  --set falcon-sensor.node.image.tag=$SENSOR_IMAGE_TAG \
  --set falcon-kac.image.repository=$KAC_REGISTRY \
  --set falcon-kac.image.tag=$KAC_IMAGE_TAG \
  --set falcon-image-analyzer.deployment.enabled=true \
  --set falcon-image-analyzer.image.repository=$IAR_REGISTRY \
  --set falcon-image-analyzer.image.tag=$IAR_IMAGE_TAG \
  --set falcon-image-analyzer.crowdstrikeConfig.clusterName=$CLUSTER_NAME \
  --set falcon-image-analyzer.crowdstrikeConfig.clientID=$FALCON_CLIENT_ID \
  --set falcon-image-analyzer.crowdstrikeConfig.clientSecret=$FALCON_CLIENT_SECRET
```

## Verify Falcon Platform Deployment

### Check Installation Status

```bash
# Check overall falcon-platform release status
helm list -n falcon-platform

# Expected Output:
NAME           	NAMESPACE      	REVISION	UPDATED                             	STATUS  	CHART                	APP VERSION
falcon-platform	falcon-platform	1       	2025-10-06 16:54:28.315583 -0400 EDT	deployed	falcon-platform-1.0.0

# Check all pods with the falcon-platform label
kubectl get pods -l app.kubernetes.io/instance=falcon-platform -A

# Expected Output:
NAMESPACE               NAME                                          READY   STATUS    RESTARTS   AGE
falcon-image-analyzer   falcon-platform-falcon-image-analyzer-xxxxx   1/1     Running   0          2m
falcon-kac              falcon-kac-xxxxxxxxx-xxxxx                    3/3     Running   0          2m
falcon-system           falcon-platform-falcon-sensor-xxxxx           1/1     Running   0          2m
```

### Verify Individual Component Health

```bash
# Node sensor daemonset
# Falcon Sensor is deployed to falcon-system namespace by default
kubectl get deployments,daemonsets,pods -n falcon-system

# Expected Output:
NAME                                           DESIRED   CURRENT   READY   UP-TO-DATE   AVAILABLE   NODE SELECTOR            AGE
daemonset.apps/falcon-platform-falcon-sensor   1         1         1       1            1           kubernetes.io/os=linux   2m

NAME                                      READY   STATUS    RESTARTS   AGE
pod/falcon-platform-falcon-sensor-xxxxx   1/1     Running   0          2m

# KAC webhook registration
# Falcon KAC is deployed to falcon-kac namespace by default
kubectl get deployments,pods -n falcon-kac

# Expected Output:
NAME                         READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/falcon-kac   1/1     1            1           2m

NAME                              READY   STATUS    RESTARTS   AGE
pod/falcon-kac-xxxxxxxxx-xxxxx   3/3     Running   0          2m

# Image analyzer deployment
# Falcon Image Analyzer is deployed to falcon-image-analyzer namespace by default
kubectl get deployments,daemonsets,pods -n falcon-image-analyzer

# Expected Output:
NAME                                                    READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/falcon-platform-falcon-image-analyzer   1/1     1            1           2m

NAME                                                        READY   STATUS    RESTARTS   AGE
pod/falcon-platform-falcon-image-analyzer-xxxxxxxxx-xxxxx   1/1     Running   0          2m
```

## Configure Falcon Platform

### Configuration Priority
The umbrella chart implements a hierarchical configuration system with three levels:

- Global configuration: Settings that apply to all components
- Component-specific configuration: Settings that apply to the specific component - overrides globals
- Chart defaults: Default values defined in each component's individual chart

### Component-Specific Requirements

**Falcon Sensor:**
- Falcon CID
- CrowdStrike container registry access

**Falcon KAC:**
- Falcon CID
- CrowdStrike container registry access

**Falcon Image Analyzer:**
- Falcon CID
- CrowdStrike container registry access
- Kubernetes cluster name
- Falcon OAuth client credentials (Client ID + Secret)
  - Required Permissions:
    - Falcon Container CLI: Write
    - Falcon Container Image: Read/Write
    - Falcon Images Download: Read

### Falcon Platform Configuration
Falcon Platform specific configurations apply to top level resources managed by Falcon Platform,
rather than the Falcon component subcharts.

| Parameter                               | Default               | Description                                                                                |
|-----------------------------------------|-----------------------|--------------------------------------------------------------------------------------------|
| createComponentNamespaces               | false                 | Create namespaces for each Falcon component. Pre-install only, does not work for upgrades. |
| falcon-sensor.namespaceOverride         | falcon-system         | Name of dedicated namespace for Falcon Linux Node or Container sensor.                     |
| falcon-kac.namespaceOverride            | falcon-kac            | Name of dedicated namespace for Falcon Kubernetes Admission Controller.                    |
| falcon-image-analyzer.namespaceOverride | falcon-image-analyzer | Name of dedicated namespace for Falcon Image Analyzer.                                     |

> [!WARNING]
> `createComponentNamespaces` will fail if the component namespaces already exist.
> Falcon component namespace(s) have to be created manually before upgrades that enable new components.

### Global Configuration
Global settings apply to all components unless component specific values are set as overrides.

| Parameter                           | Default | Description                                                                                        |
|-------------------------------------|---------|----------------------------------------------------------------------------------------------------|
| global.falcon.cid                   | null    | Required for all components unless using an existing secret (`falconSecret`) with CID data         |
| global.falconSecret.enabled         | false   | Enable existing secret injection as an alternative to setting plain text values for sensitive data |
| global.falconSecret.secretName      | ""      | Name of existing Kubernetes secret with sensitive data necessary for Falcon component installation |
| global.containerRegistry.configJSON | ""      | Your container registry config json as a base64 encoded string                                     |
| global.containerRegistry.pullSecret | ""      | Name of existing container registry pull secret as an alternative to `registryConfigJSON`          |
| global.openshift.enabled            | false   | Enable OpenShift compatibility mode for all Falcon components                                      |
| global.openshift.createSCC          | true    | Create SecurityContextConstraints resources. Set to `false` to manage SCCs outside of Helm         |
| global.secretsStore.enabled         | false   | Enable Secrets Store CSI Driver as the secret source for all components. See [Secrets Store CSI Driver Integration](#secrets-store-csi-driver-integration). |
| global.secretsStore.provider        | ""      | Secrets Store CSI Driver provider (`azure`)                                          |
| global.secretsStore.azure.vaultName | ""      | Azure Key Vault name shared across all components                                                  |
| global.secretsStore.azure.tenantID  | ""      | Azure Tenant ID shared across all components                                                       |
| global.secretsStore.azure.clientID  | ""      | Azure Workload Identity client ID (optional; required only when multiple managed identities are assigned) |
| global.secretsStore.secretName      | ""      | Name of the Kubernetes secret created by the CSI driver (overridable per component)               |

> [!NOTE]
Any existing secrets for `falconSecret` or `containerRegistry.pullSecret` must exist in the namespace dedicated to the respective Falcon component before installing the Helm chart. For example, you must already have an existing secret matching `global.falconSecret.secretName` in the `falcon-sensor` default namespace, or custom namespace you choose for your `falcon-sensor.namespaceOverride`.

### Component-Specific Configuration
Each Falcon component supports the existing configuration options for each subchart.

#### Falcon Sensor
Falcon Sensor specific configurations must be prefixed with `falcon-sensor`. For comprehensive configuration options please see the linked documentation below.
- [Falcon Sensor - Falcon Configuration Options](/helm-charts/falcon-sensor/README.md#falcon-configuration-options)
- [Falcon Sensor - Daemonset Configuration Options](/helm-charts/falcon-sensor/README.md#node-configuration)
- [Falcon Sensor - Container Configuration Options](/helm-charts/falcon-sensor/README.md#container-sensor-configuration)
- [Falcon Sensor - GKE Autopilot Configuration](/helm-charts/falcon-sensor/README.md#gke-autopilot-configuration)

**Required Daemonset Values:**

| Parameter                              | Description                          |
|:---------------------------------------|:-------------------------------------|
| `falcon-sensor.node.image.repository`  | Falcon Sensor container registry URL |
| `falcon-sensor.node.image.tag`         | Falcon Sensor container image tag    |

**Optional Daemonset Values:**

| Parameter                                     | Description                                                           |
|:----------------------------------------------|:----------------------------------------------------------------------|
| `falcon-sensor.enabled`                       | Default: true                                                         |
| `falcon-sensor.falcon.trace`                  | Set trace level (`none`,`err`,`warn`,`info`,`debug`); Default: `none` |
| `falcon-sensor.node.image.digest`             | Falcon Node Sensor container image digest (alternative to `tag`)      |
| `falcon-sensor.node.image.pullSecrets`        | Overrides global.containerRegistry.pullSecret                         |
| `falcon-sensor.node.image.registryConfigJSON` | Overrides global.containerRegistry.configJSON                         |

**Required Container Values:**

| Parameter                                              | Description                                                                 |
|:-------------------------------------------------------|:----------------------------------------------------------------------------|
| `falcon-sensor.node.enabled`                           | Disable daemonset installation (must be `false`)                            |
| `falcon-sensor.container.enabled`                      | Enable sensor installation as a sidecar container (must be `true`)          |
| `falcon-sensor.container.image.repository`             | Falcon Container Sensor container registry URL                              |
| `falcon-sensor.container.image.tag`                    | Falcon Container Sensor container image tag                                 |
| `falcon-sensor.container.image.pullSecrets.enable`     | Required if connecting to a container registry that requires authentication |
| `falcon-sensor.container.image.pullSecrets.namespaces` | List of allowed namespaces to use given pull secrets                        |

**Optional Container Values:**

| Parameter                                                      | Description                                                              |
|:---------------------------------------------------------------|:-------------------------------------------------------------------------|
| `falcon-sensor.enabled`                                        | Default: true                                                            |
| `falcon-sensor.falcon.trace`                                   | Set trace level (`none`,`err`,`warn`,`info`,`debug`); Default: `none`    |
| `falcon-sensor.container.image.digest`                         | Falcon Container Sensor container image digest (alternative to `tag`)    |
| `falcon-sensor.container.image.pullSecrets.allNamespaces`      | Allow all namespaces to use given pull secrets - Not supported on ArgoCD |
| `falcon-sensor.container.image.pullSecrets.name`               | Overrides global.containerRegistry.pullSecret                            |
| `falcon-sensor.container.image.pullSecrets.registryConfigJSON` | Overrides global.containerRegistry.configJSON                            |


**Shared Global Overrides:**
The following falcon-sensor parameters apply to both Node and Container sensors

| Parameter                               | Description                              |
|:----------------------------------------|:-----------------------------------------|
| `falcon-sensor.falcon.cid`              | Overrides global.falcon.cid              |
| `falcon-sensor.falconSecret.enabled`    | Overrides global.falconSecret.enabled    |
| `falcon-sensor.falconSecret.secretName` | Overrides global.falconSecret.secretName |
| `falcon-sensor.secretsStore.enabled`                       | Overrides global.secretsStore.enabled for this component. See [Secrets Store CSI Driver Integration](#secrets-store-csi-driver-integration). |
| `falcon-sensor.secretsStore.provider`                      | Overrides global.secretsStore.provider for this component |
| `falcon-sensor.secretsStore.azure.vaultName`               | Overrides global.secretsStore.azure.vaultName for this component |
| `falcon-sensor.secretsStore.azure.tenantID`                | Overrides global.secretsStore.azure.tenantID for this component |
| `falcon-sensor.secretsStore.azure.clientID`                | Overrides global.secretsStore.azure.clientID for this component |
| `falcon-sensor.secretsStore.provisioningTokenSecretName`   | Secrets store secret name for `FALCONCTL_OPT_PROVISIONING_TOKEN` (optional) |

#### Falcon KAC
Falcon KAC specific configurations must be prefixed with `falcon-kac`. For comprehensive configuration options please see the linked documentation below.
- [Falcon KAC - Falcon Configuration Options](/helm-charts/falcon-kac/README.md#falcon-configuration-options)

**Required Values:**

| Parameter                      | Description                       |
|:-------------------------------|:----------------------------------|
| `falcon-kac.image.repository`  | Falcon KAC container registry URL |
| `falcon-kac.image.tag`         | Falcon KAC container image tag    |

**Optional Values:**

| Parameter                             | Description                                                           |
|:--------------------------------------|:----------------------------------------------------------------------|
| `falcon-kac.enabled`                  | Default: true                                                         |
| `falcon-kac.falcon.trace`             | Set trace level (`none`,`err`,`warn`,`info`,`debug`); Default: `none` |
| `falcon-kac.image.digest`             | Falcon KAC container image digest (alternative to `tag`)              |
| `falcon-kac.image.pullSecrets`        | Overrides global.containerRegistry.pullSecret                         |
| `falcon-kac.image.registryConfigJSON` | Overrides global.containerRegistry.configJSON                         |
| `falcon-kac.falcon.cid`               | Overrides global.falcon.cid                                           |
| `falcon-kac.falconSecret.enabled`     | Overrides global.falconSecret.enabled                                 |
| `falcon-kac.falconSecret.secretName`  | Overrides global.falconSecret.secretName                              |
| `falcon-kac.secretsStore.enabled`                       | Overrides global.secretsStore.enabled for this component. See [Secrets Store CSI Driver Integration](#secrets-store-csi-driver-integration). |
| `falcon-kac.secretsStore.provider`                      | Overrides global.secretsStore.provider for this component |
| `falcon-kac.secretsStore.azure.vaultName`               | Overrides global.secretsStore.azure.vaultName for this component |
| `falcon-kac.secretsStore.azure.tenantID`                | Overrides global.secretsStore.azure.tenantID for this component |
| `falcon-kac.secretsStore.azure.clientID`                | Overrides global.secretsStore.azure.clientID for this component |
| `falcon-kac.secretsStore.provisioningTokenSecretName`   | Secrets store secret name for `FALCONCTL_OPT_PROVISIONING_TOKEN` (optional) |

#### Falcon Image Analyzer
Falcon Image Analyzer specific configurations must be prefixed with `falcon-image-analyzer`. For comprehensive configuration options please see the linked documentation below.
- [Falcon Image Analyzer - Configuration Options](/helm-charts/falcon-image-analyzer/README.md#falcon-configuration-options)

**Required Values:**

| Parameter                                              | Description                                        |
|:-------------------------------------------------------|:---------------------------------------------------|
| `falcon-image-analyzer.deployment.enabled`             | Enable for watcher mode (cannot enable both modes) |
| `falcon-image-analyzer.daemonset.enabled`              | Enable for socket mode (cannot enable both modes)  |
| `falcon-image-analyzer.image.repository`               | Falcon Image Analyzer container registry URL       |
| `falcon-image-analyzer.image.tag`                      | Falcon Image Analyzer container image tag          |
| `falcon-image-analyzer.crowdstrikeConfig.clusterName`  | Kubernetes cluster name                            |
| `falcon-image-analyzer.crowdstrikeConfig.agentRuntime` | Required if daemonset enabled                      |
| `falcon-image-analyzer.crowdstrikeConfig.clientId`     | CrowdStrike Falcon OAuth client ID                 |
| `falcon-image-analyzer.crowdstrikeConfig.clientSecret` | CrowdStrike Falcon OAuth client secret             |

**Optional Values:**

| Parameter                                                | Description                                                         |
|:---------------------------------------------------------|:--------------------------------------------------------------------|
| `falcon-image-analyzer.enabled`                          | Default: true                                                       |
| `falcon-image-analyzer.enableDebug`                      | Set to `true` for debug level log verbosity                         |
| `falcon-image-analyzer.image.digest`                     | Falcon Image Analyzer container image digest (alternative to `tag`) |
| `falcon-image-analyzer.image.pullSecret`                 | Overrides global.containerRegistry.pullSecret                       |
| `falcon-image-analyzer.image.registryConfigJSON`         | Overrides global.containerRegistry.configJSON                       |
| `falcon-image-analyzer.crowdstrikeConfig.cid`            | Overrides global.falcon.cid                                         |
| `falcon-image-analyzer.crowdstrikeConfig.existingSecret` | Overrides global.falconSecret.secretName                            |
| `falcon-image-analyzer.secretsStore.enabled`                        | Overrides global.secretsStore.enabled for this component. See [Secrets Store CSI Driver Integration](#secrets-store-csi-driver-integration). |
| `falcon-image-analyzer.secretsStore.provider`                       | Overrides global.secretsStore.provider for this component |
| `falcon-image-analyzer.secretsStore.azure.vaultName`                | Overrides global.secretsStore.azure.vaultName for this component |
| `falcon-image-analyzer.secretsStore.azure.tenantID`                 | Overrides global.secretsStore.azure.tenantID for this component |
| `falcon-image-analyzer.secretsStore.azure.clientID`                 | Overrides global.secretsStore.azure.clientID for this component |


### Using Existing Kubernetes Secrets

Instead of specifying sensitive values directly in Helm values, you can use existing Kubernetes secrets for the following env vars:
- `FALCONCTL_OPT_CID`: Falcon CID - Required for falcon-sensor and falcon-kac
- `FALCONCTL_OPT_PROVISIONING_TOKEN`: Falcon provisioning token - Optional for falcon-sensor and falcon-kac
- `AGENT_CLIENT_ID`: Falcon OAuth client ID - Required for falcon-image-analyzer
- `AGENT_CLIENT_SECRET`: Falcon OAuth client secret - Required for falcon-image-analyzer
- `AGENT_CID`: Falcon CID - Required for falcon-image-analyzer

When using `falconSecret`, create the secret in each respective namespace beforehand:

```bash
# Set additional environment variables
export FALCON_SECRET_NAME=<your-falcon-secret-name>
export FALCON_PROVISIONING_TOKEN=<your-falcon-provisioning-token>

# First create each component namespace
kubectl create namespace falcon-system
kubectl create namespace falcon-kac
kubectl create namespace falcon-image-analyzer

# Create secret with required values for falcon-sensor
kubectl create secret generic $FALCON_SECRET_NAME -n falcon-system \
  --from-literal=FALCONCTL_OPT_CID=$FALCON_CID \
  --from-literal=FALCONCTL_OPT_PROVISIONING_TOKEN=$FALCON_PROVISIONING_TOKEN

# Create secret with required values for falcon-kac
kubectl create secret generic $FALCON_SECRET_NAME -n falcon-kac \
  --from-literal=FALCONCTL_OPT_CID=$FALCON_CID

# Create secret with required values for falcon-image-analyzer
kubectl create secret generic $FALCON_SECRET_NAME -n falcon-image-analyzer \
  --from-literal=AGENT_CLIENT_ID=$FALCON_CLIENT_ID \
  --from-literal=AGENT_CLIENT_SECRET=$FALCON_CLIENT_SECRET \
  --from-literal=AGENT_CID=$FALCON_CID
```

Once you have created your Kubernetes secrets, you can install the falcon-platform Helm chart with the following global options:

```bash
helm install falcon-platform crowdstrike/falcon-platform --version 1.0.0 -n falcon-platform \
  --create-namespace \
  --set global.falconSecret.enabled=true \
  --set global.falconSecret.secretName=$FALCON_SECRET_NAME \
  --set global.containerRegistry.configJSON=$ENCODED_DOCKER_CONFIG \
  --set falcon-sensor.node.image.repository=$SENSOR_REGISTRY \
  --set falcon-sensor.node.image.tag=$SENSOR_IMAGE_TAG \
  --set falcon-kac.image.repository=$KAC_REGISTRY \
  --set falcon-kac.image.tag=$KAC_IMAGE_TAG \
  --set falcon-image-analyzer.daemonset.enabled=true \
  --set falcon-image-analyzer.image.repository=$IAR_REGISTRY \
  --set falcon-image-analyzer.image.tag=$IAR_IMAGE_TAG \
  --set falcon-image-analyzer.crowdstrikeConfig.agentRuntime=$IAR_AGENT_RUNTIME \
  --set falcon-image-analyzer.crowdstrikeConfig.clusterName=$CLUSTER_NAME
```

### Secrets Store CSI Driver Integration

The Falcon Platform supports sourcing credentials from external secret stores via the [Secrets Store CSI Driver](https://secrets-store-csi-driver.sigs.k8s.io/). Supported providers include:
- [Azure Key Vault](https://azure.microsoft.com/en-us/products/key-vault) via the [Azure Key Vault provider](https://azure.github.io/secrets-store-csi-driver-provider-azure/)

For Azure Key Vault, the vault name, tenant ID, and optional workload identity client ID can be configured once under `global.secretsStore` and shared across all components. Per-component values override globals when both are set.

> [!NOTE]
> `falcon-clusterguard` uses one `secretsStore` block for the node sensor, clusterguard controller, and image analyzer. When it is enabled, it is mutually exclusive with `falcon.cid`/`global.falcon.cid` and `falconSecret`, so every FCG component (including the image analyzer) reads the CID from `falcon-cid`. The image analyzer also cannot be combined with `imageAnalyzer.crowdstrikeConfig.clientID`/`clientSecret`. In general, the FCG image analyzer's client ID, client secret, and CID must all come from one source: Helm values, the `falconSecret`/`global.falconSecret` secret (keys `AGENT_CLIENT_ID`, `AGENT_CLIENT_SECRET`, `AGENT_CID`), or the secrets store.

#### Prerequisites (all components)

**For Azure Key Vault:**

- [Secrets Store CSI Driver](https://secrets-store-csi-driver.sigs.k8s.io/getting-started/installation)
- [Azure Key Vault Provider for Secrets Store CSI Driver](https://azure.github.io/secrets-store-csi-driver-provider-azure/docs/getting-started/installation/)
- [Azure Workload Identity](https://azure.github.io/azure-workload-identity/docs/installation.html) webhook installed on the cluster
- AKS cluster with OIDC issuer enabled
- A user-assigned managed identity with `Key Vault Secrets User` role on the vault, with federated credentials bound to each component's ServiceAccount in its respective namespace

#### Required secrets per component

**Azure Key Vault** (fixed secret names):

| Component              | Secret name (Azure)                                  | Env var mapped                      |
|:-----------------------|:-----------------------------------------------------|:------------------------------------|
| falcon-sensor          | `falcon-cid`                                         | `FALCONCTL_OPT_CID`                 |
| falcon-sensor          | `falcon-provisioning-token` (optional, configurable) | `FALCONCTL_OPT_PROVISIONING_TOKEN`  |
| falcon-clusterguard (node sensor, cg-controller) | `falcon-cid`                                          | `FALCONCTL_OPT_CID`                |
| falcon-clusterguard (node sensor, cg-controller) | `secretsStore.provisioningTokenSecretName` (optional) | `FALCONCTL_OPT_PROVISIONING_TOKEN` |
| falcon-clusterguard (image analyzer)             | `falcon-client-id`     | `AGENT_CLIENT_ID`             |
| falcon-clusterguard (image analyzer)             | `falcon-client-secret` | `AGENT_CLIENT_SECRET`         |
| falcon-clusterguard (image analyzer)             | `falcon-cid`           | `AGENT_CID`                   |

`falcon-clusterguard` creates two SecretProviderClasses in its namespace, `<release-fullname>-csi` for the node sensor and clusterguard controller and `<release-fullname>-iar-csi` for the Image Analyzer, so the Image Analyzer's API client credentials are never mounted by the node sensor. If `global.secretsStore.secretName` is set, FCG uses it for the node sensor/controller secret and `<secretName>-iar` for the Image Analyzer secret.

#### Example configuration

**Azure Key Vault:**

Use `global.secretsStore` to configure the shared secrets store once. Secret names are fixed per component (`falcon-cid`, `falcon-client-id`, `falcon-client-secret`) — only the Workload Identity `serviceAccount.annotations` and pod labels must be configured per component.

> [!NOTE]
> The global config populates secrets store connection details in each `SecretProviderClass`. It does **not** automatically set the per-component `serviceAccount.annotations` or pod labels required by Azure Workload Identity — those must still be configured per component as shown below.

```yaml
global:
  secretsStore:
    enabled: true
    provider: azure
    azure:
      vaultName: "my-keyvault"
      tenantID: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
      # clientID: ""  # optional: required only when multiple managed identities are assigned

falcon-sensor:
  serviceAccount:
    annotations:
      azure.workload.identity/client-id: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
  container:
    podLabels:
      azure.workload.identity/use: "true"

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
  imageAnalyzer:          # only when the FCG Image Analyzer is enabled
    serviceAccount:
      annotations:
        azure.workload.identity/client-id: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
    podLabels:
      azure.workload.identity/use: "true"
```

To use a custom provisioning token secret name for `falcon-sensor` or `falcon-clusterguard`, set `secretsStore.provisioningTokenSecretName` in that component's section.

Each component can still override `vaultName`, `tenantID`, or `clientID` individually if needed — per-component values take precedence over globals.

## Upgrade Strategy

### Install/Reinstall a Single Component
When installing a new component for the first time, make sure the component namespace exists.
`createComponentNamespaces` does not support namespace creation for Helm upgrades.

```bash
# Create component namespace if it does not already exist
kubectl create namespace falcon-kac

# Upgrade Helm chart with new component enabled and required values - for example to install falcon-kac after initial Helm install
helm upgrade --install falcon-platform crowdstrike/falcon-platform --version 1.0.0 -n falcon-platform \
  --reuse-values \
  --set falcon-kac.enabled=true \
  --set falcon-kac.image.repository=$KAC_REGISTRY \
  --set falcon-kac.image.tag=$KAC_IMAGE_TAG
```

### Upgrade the Falcon Platform Helm Chart Version
```bash
# Update Helm repository
helm repo update

# Upgrade Helm chart with existing Helm values
helm upgrade falcon-platform crowdstrike/falcon-platform --version 1.0.1 -n falcon-platform \
  --reuse-values
```

### Individual Component Updates

> [!NOTE]
> DaemonSet deployments of sensor versions 7.33 and earlier of the Falcon sensor for Linux are blocked from updates and
> uninstallation if their sensor update policy has the **Uninstall and maintenance protection** setting enabled. Before
> upgrading or uninstalling these versions of the sensor, move the sensors to a new sensor update policy with this
> policy setting turned off. For more info, see [Sensor update and uninstallation for DaemonSet sensor versions 7.33
> and lower](https://falcon.crowdstrike.com/documentation/anchor/sc632f2e).

```bash
# Upgrade the version of each Falcon component image
helm upgrade falcon-platform crowdstrike/falcon-platform --version 1.0.0 -n falcon-platform \
  --reuse-values \
  --set falcon-sensor.node.image.tag=$SENSOR_IMAGE_TAG \
  --set falcon-kac.image.tag=$KAC_IMAGE_TAG \
  --set falcon-image-analyzer.image.tag=$IAR_IMAGE_TAG
```

> [!IMPORTANT]
> You cannot customize which helm chart version is being used for each individual Falcon component
> subchart. Component versions are managed through the falcon-platform chart's [dependencies](./Chart.yaml).
> The dependent subchart versions are locked. Update the umbrella chart to get the latest Falcon component
> helm chart versions for each subchart.

## Uninstall

### Uninstall a Single Component

> [!NOTE]
> DaemonSet deployments of sensor versions 7.33 and earlier of the Falcon sensor for Linux are blocked from updates and
> uninstallation if their sensor update policy has the **Uninstall and maintenance protection** setting enabled. Before
> upgrading or uninstalling these versions of the sensor, move the sensors to a new sensor update policy with this
> policy setting turned off. For more info, see [Sensor update and uninstallation for DaemonSet sensor versions 7.33
> and lower](https://falcon.crowdstrike.com/documentation/anchor/sc632f2e).

```bash
# Upgrade your helm release with the component disabled - for example to uninstall falcon-image-analyzer only:
helm upgrade falcon-platform crowdstrike/falcon-platform --version 1.0.0 -n falcon-platform \
  --reuse-values \
  --set falcon-image-analyzer.enabled=false

# Optionally delete the component namespace
kubectl delete namespace falcon-image-analyzer
```

### Uninstall the Falcon Platform Helm Chart
```bash
# Remove Falcon Platform and all components
helm uninstall falcon-platform -n falcon-platform

# Optionally delete the release namespace, and the namespace for each Falcon component subchart
kubectl delete namespace falcon-platform falcon-system falcon-kac falcon-image-analyzer

# helm uninstall leaves the InstallGuardOwner CRD. If no other release uses it, delete it
kubectl delete crd installguardowners.falcon.crowdstrike.com
```

## Migrating from Individual Component Helm Charts
> [!WARNING]
> If you are already using the individual Falcon component Helm charts,
> we recommend to continue doing so. We do not have any plans to stop supporting the
> component Helm charts. We will continue supporting each Falcon component chart
> to make updates to the unified falcon-platform Helm chart. Migrating to the unified
> falcon-platform Helm chart requires completely uninstalling and reinstalling your
> Falcon components, which is not recommended.

## Migrating to Falcon Cluster Guard (FCG)

Falcon Cluster Guard (`falcon-clusterguard`) replaces `falcon-sensor` (node mode), `falcon-kac`,
and `falcon-image-analyzer` with a single unified chart and container image. If you are upgrading to a version
of `falcon-platform` that includes FCG, follow the steps below.

> [!IMPORTANT]
> **`falcon-sensor` is NOT fully deprecated.** It still supports the Falcon Container sensor.
> **Container mode** (`container.enabled: true`) — has no FCG equivalent. `falcon-sensor`
> must remain deployed for any cluster running container sensor workloads.
>
> `falcon-kac` and `falcon-image-analyzer` are fully deprecated and equivalent features have been migrated to `falcon-clusterguard`.

### What Changed

| Area             | Before                                                      | After                                                                            |
|------------------|-------------------------------------------------------------|----------------------------------------------------------------------------------|
| Node sensor      | `falcon-sensor` subchart, `falcon-sensor.node.*`            | `falcon-clusterguard.nodeSensor.*` — `falcon-sensor` subchart removed            |
| Container sensor | `falcon-sensor.container.*`                                 | **Unchanged** — `falcon-sensor` subchart retained if container mode is needed    |
| KAC              | `falcon-kac` subchart, `falcon-kac.*`                       | `falcon-clusterguard.clusterguardController.*` — `falcon-kac` subchart removed   |
| Image scanning   | `falcon-image-analyzer` subchart, `falcon-image-analyzer.*` | `falcon-clusterguard.imageAnalyzer.*` — `falcon-image-analyzer` subchart removed |
| IAR mode         | `deployment.enabled` or `daemonset.enabled`                 | `falcon-clusterguard.imageAnalyzer.mode` (`deployment` or `daemonset`)           |
| Container image  | Separate images per component                               | Single unified FCG image                                                         |
| Namespace        | `falcon-system`, `falcon-kac`, `falcon-image-analyzer`      | `falcon-system` for FCG                                                          |

> [!NOTE]
> `falcon-sensor` (node mode), `falcon-kac`, and `falcon-image-analyzer` have been **removed as
> subchart dependencies** from `falcon-platform`. Their existing Kubernetes resources are
> automatically pruned by `helm upgrade` — no manual deletion needed, and the `falcon-sensor`
> cleanup DaemonSet will not run.

### Step 1 — Run the migration script

The migration script automatically remaps your existing values file to the FCG schema.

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
python3 scripts/migration/migrate-to-fcg.py --platform-values my-values.yaml --fcg-image-repo <fcg-repo> --fcg-image-tag <fcg-tag> --dry-run
```

> [!NOTE]
> The script has no default FCG image repository, tag, or digest yet. Pass `--fcg-image-repo`
> and `--fcg-image-tag` (or `--fcg-image-digest`), or enter them when the script prompts.
> Default values will be added once FCG is generally available.

Review the warnings printed to stderr — they flag deprecated keys and anything that needs
manual attention before proceeding.

**Write the migrated file:**
```bash
python3 scripts/migration/migrate-to-fcg.py --platform-values my-values.yaml --fcg-image-repo <fcg-repo> --fcg-image-tag <fcg-tag> --output my-values-fcg.yaml
```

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
script moves `falcon-image-analyzer.*` values to `falcon-clusterguard.imageAnalyzer.*`:

```yaml
falcon-clusterguard:
  imageAnalyzer:
    enabled: true
    crowdstrikeConfig:
      clientID: "abc123"
      clientSecret: "secret"
```

Some settings move outside `imageAnalyzer` because FCG shares them across components:

| Standalone `falcon-image-analyzer` value | FCG value                                                                                                  |
|------------------------------------------|------------------------------------------------------------------------------------------------------------|
| `daemonset.enabled: true`                | `imageAnalyzer.mode: daemonset` (`agentRuntime`, `agentRuntimeSocket`, and `securityContext` move with it) |
| `crowdstrikeConfig.clusterName`          | `clusterName` (top level)                                                                                  |
| `crowdstrikeConfig.cid`                  | `falcon.cid`, if no FCG or global CID is set                                                               |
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

helm upgrade falcon-platform crowdstrike/falcon-platform \
  -n falcon-platform \
  -f my-values-fcg.yaml
```

Don't add `--reuse-values`. The migrated file already contains all of your settings, and
`--reuse-values` would bring back the old `falcon-sensor.node`, `falcon-kac`, and
`falcon-image-analyzer` values. See [Upgrade Errors After Migrating to FCG](#upgrade-errors-after-migrating-to-fcg)
if the upgrade fails.

> [!NOTE]
> `falcon-sensor` (node mode), `falcon-kac`, and `falcon-image-analyzer` have been removed as
> subchart dependencies from `falcon-platform`. Running `helm upgrade` will automatically remove
> their Kubernetes resources (DaemonSet, Deployment, RBAC, etc.) as part of the normal diff — no
> explicit `enabled: false` flag is required, and the `falcon-sensor` cleanup DaemonSet will
> **not** run (that only fires on `helm uninstall`). The FCG image analyzer starts in the FCG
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
    cid: YOUR-CID-HERE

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
    clientID: "abc123"
    clientSecret: "secret"
```

**After (output of migration script):**
```yaml
global:
  falcon:
    cid: YOUR-CID-HERE

# Falcon Cluster Guard — replaces falcon-sensor.node, falcon-kac, and falcon-image-analyzer.
falcon-clusterguard:
  enabled: true
  namespaceOverride: falcon-system
  clusterName: my-cluster
  image:
    repository: registry.crowdstrike.com/falcon-clusterguard/release/falcon-clusterguard
    tag: "<fcg-tag>"
    pullSecret: YOUR-IMAGE-PULL-SECRET-NAME

  nodeSensor:
    daemonset:
      tolerations:
        - key: node-role.kubernetes.io/master
          operator: Exists
          effect: NoSchedule

  clusterguardController:
    resources:
      client:  # was: falconClientResources
        limits:
          memory: 384Mi
        requests:
          cpu: 250m
          memory: 384Mi
    visibility:
      resourceWatcher:
        enabled: true

  imageAnalyzer:
    enabled: true
    crowdstrikeConfig:
      clientID: "abc123"
      clientSecret: "secret"
```

### Container sensor + FCG together

If your cluster uses container sensor, KAC and/or IAR, the migrated values file should have
**both** `falcon-sensor` and `falcon-clusterguard` enabled. The image analyzer runs in FCG:

```yaml
# Container sensor — stays on falcon-sensor chart
falcon-sensor:
  enabled: true
  node:
    enabled: false        # node mode moved to falcon-clusterguard
  container:
    enabled: true         # container mode continues here
    image:
      repository: registry.crowdstrike.com/falcon-container/release/falcon-container
      tag: "<falcon-container-tag>"

# Node sensor + clusterguard controller — new FCG chart
falcon-clusterguard:
  enabled: true
  image:
    repository: registry.crowdstrike.com/falcon-clusterguard/release/falcon-clusterguard
    tag: "<fcg-tag>"

  nodeSensor:
    enabled: false
  imageAnalyzer:
    enabled: true         # image analyzer moved to falcon-clusterguard
```

## Troubleshooting

### Partial Falcon Platform Installation - Release Failure
In some cases you might be missing some permissions or your cluster might not be set up the way you expected. This can lead to a scenario where the Helm release was created, but the release `failed` and it only installed some of the Falcon components.

Once you have diagnosed the root cause of the failure and addressed the issue, you can either:
1. Do a complete uninstall, then reinstall.
2. Or run a `helm upgrade --install` with the necessary Helm values to [install the remaining Falcon components](#installreinstall-a-single-component).

### Upgrade Errors After Migrating to FCG

#### `no matches for kind "InstallGuardOwner"`

```text
Error: UPGRADE FAILED: resource mapping not found for name: "falcon-clusterguard" namespace: "" from "": no matches for kind "InstallGuardOwner" in version "falcon.crowdstrike.com/v1alpha1"
```

The upgrade ran before the `InstallGuardOwner` CRD was applied. Apply it, then run the upgrade again:

```bash
helm show crds crowdstrike/falcon-platform --version <chart-version> | kubectl apply --server-side -f -
```

#### `node.enabled=true is no longer supported starting with falcon-sensor chart version 2.0.0`

Your values still set `falcon-sensor.node.enabled: true`. This usually comes from `--reuse-values`,
which brings back the values from the previous release, or from a values file that wasn't migrated.
Upgrade with only the migrated values file, as shown in [Step 4](#step-4--apply-the-upgrade). If you
still run the Falcon Container sensor, set `falcon-sensor.node.enabled: false` and
`falcon-sensor.container.enabled: true`.

#### Two node sensor pods on a node during the upgrade

If the old node sensor DaemonSet has a different name from FCG's `falcon-sensor` DaemonSet, for
example the default `falcon-platform-falcon-sensor`, Helm creates the FCG DaemonSet before it deletes
the old one. For a short time, each node runs an old and a new node sensor pod. The old pods stop
when Helm deletes the old DaemonSet later in the same upgrade.

#### Other upgrade errors

For `field is immutable`, `cannot be imported into the current release`, and server-side apply
conflict errors, see [Upgrade Errors](../falcon-clusterguard/README.md#upgrade-errors) in the
`falcon-clusterguard` README.

### Falcon Sensor Troubleshooting Guides
- [Falcon Sensor - Node Deployment Considerations](/helm-charts/falcon-sensor/README.md#deployment-considerations)
- [Falcon Sensor - Container Deployment Considerations](/helm-charts/falcon-sensor/README.md#deployment-considerations-1)
- [Falcon Sensor - Pod Security Standards](/helm-charts/falcon-sensor/README.md#pod-security-standards)
- [Falcon Sensor - More Troubleshooting](/helm-charts/falcon-sensor/README.md#troubleshooting)

### Falcon Image Analyzer Troubleshooting Guides
- [Falcon Image Analyzer - Deployment Considerations](/helm-charts/falcon-image-analyzer/README.md#deployment-considerations)
- [Falcon Image Analyzer - Allow traffic to CrowdStrike servers](/helm-charts/falcon-image-analyzer/README.md#allow-traffic-to-crowdstrike-servers)
- [Falcon Image Analyzer - Pod Security Standards](/helm-charts/falcon-image-analyzer/README.md#pod-security-standards)
- [Falcon Image Analyzer - Pod Eviction](/helm-charts/falcon-image-analyzer/README.md#pod-eviction)
- [Falcon Image Analyzer - Exclusions](/helm-charts/falcon-image-analyzer/README.md#exclusions)

### Component Logs
For debugging purposes make sure to enable debug level logging for the relevant Falcon components.

#### Sensor Logs
```bash
# Enable debug level logs for falcon-sensor
helm upgrade falcon-platform crowdstrike/falcon-platform --version 1.0.0 -n falcon-platform \
  --reuse-values \
  --set falcon-sensor.falcon.trace=debug

# Get all falcon-sensor logs
kubectl logs -n falcon-system -l app.kubernetes.io/instance=falcon-platform
```

#### KAC Logs
```bash
# Enable debug level logs for falcon-kac
helm upgrade falcon-platform crowdstrike/falcon-platform --version 1.0.0 -n falcon-platform \
  --reuse-values \
  --set falcon-kac.falcon.trace=debug

# Get all falcon-kac logs
kubectl logs -n falcon-kac -l app.kubernetes.io/instance=falcon-platform
```

### Image Analyzer Logs

```bash
# Enable debug level logs for falcon-image-analyzer
helm upgrade falcon-platform crowdstrike/falcon-platform --version 1.0.0 -n falcon-platform \
  --reuse-values \
  --set falcon-image-analyzer.crowdstrikeConfig.enableDebug=true

# Get all falcon-image-analyzer logs
kubectl logs -n falcon-image-analyzer -l app.kubernetes.io/instance=falcon-platform
```
