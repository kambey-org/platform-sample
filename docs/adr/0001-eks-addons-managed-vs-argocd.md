# ADR 0001: EKS add-ons — AWS managed add-ons via OpenTofu, not Argo CD

- **Status:** Accepted
- **Date:** 2026-12-13

## Context

The platform is hybrid. An on-prem Kubernetes lab runs Argo CD, which manages the platform components (`platform-addons`) of every cluster. An EKS cluster runs in AWS.

Some cluster components only make sense in AWS because they call AWS APIs or depend on VPC networking. Examples are the VPC CNI and the EBS CSI driver. Others behave the same in the lab and in EKS.

The EKS cluster is short-lived. CI creates it and destroys it, and that happens often. It has to work as soon as `tofu apply` finishes. Networking, DNS, storage and pod IAM can't depend on Argo CD reaching the cluster first.

## Decision

1. **AWS-integrated or cluster-critical components are EKS managed add-ons**, defined in OpenTofu (`aws_eks_addon` in `terraform/aws/modules/eks`):
   - `vpc-cni`
   - `kube-proxy`
   - `eks-pod-identity-agent`
   - `coredns`
   - `aws-ebs-csi-driver`
2. **Components that behave the same in the lab and in EKS are delivered by Argo CD** from `platform-addons`, with per-cluster values.
3. **Pods get AWS permissions through EKS Pod Identity.** The add-on map (`k8s_addons`) is set in the stack and says which service account needs which AWS managed policies. The module creates one role per add-on. Every role uses the path `/k8s-lab/eks/` and the CI permissions boundary (see [ADR 0002](0002-ci-iam-roles-and-permissions-boundary.md)).
4. **Add-on versions are pinned in `terraform.tfvars`.** Versions come from `aws eks describe-addon-versions --kubernetes-version <ver>`. `most_recent = true` is not used.
5. **Creation order follows the workload type:**
   - DaemonSets (`vpc-cni`, `kube-proxy`, `eks-pod-identity-agent`) are created before the node group. Nodes start with the managed configuration.
   - Deployments (`coredns`, `aws-ebs-csi-driver`) are created after the node group. Without nodes their pods can't be scheduled, and the add-on would stay `DEGRADED` until the create times out.

## Alternatives considered

| Option | Why it was rejected |
|---|---|
| Everything through Argo CD (Helm charts) | The cluster isn't usable right after `apply` (no storage, no pod IAM until Argo syncs), and Argo becomes a hard dependency for the cluster's basic functions. We would also have to track version compatibility with Kubernetes ourselves. |
| Self-managed defaults that EKS installs on cluster creation | Their versions aren't in code, upgrades are manual, and there is no Pod Identity binding. |
| IRSA instead of Pod Identity | IRSA needs an OIDC provider for each cluster and a trust policy with the cluster's OIDC URL. That URL changes every time the short-lived cluster is recreated. Pod Identity trust (`pods.eks.amazonaws.com`) doesn't depend on the cluster. |
| `aws_eks_addon_version` with `most_recent = true` | Versions change outside a reviewed change, so plans drift without any code change. |

## Consequences

**Positive**
- The cluster is complete after one `tofu apply`. Networking, DNS, storage and pod IAM are ready before Argo CD connects.
- The boundary is clear: AWS concerns live in OpenTofu, and hybrid concerns live in Argo CD.
- AWS validates that each add-on version is compatible with the Kubernetes version.
- Adding an AWS-integrated add-on means editing `terraform.tfvars`, plus the CI policy if it needs a new managed policy. The module doesn't change.

**Negative / trade-offs**
- Cluster components are managed by two tools, so the reader has to know where to look. This ADR is the rule.
- Versions have to be bumped by hand, for example during an EKS upgrade. Renovate can automate this later.
- Some components fall on the boundary. `metrics-server` is available as an EKS add-on but also runs in the lab. It stays in Argo CD so that it is configured the same way in both places.
- Resources that controllers create at runtime, such as EBS volumes for PVCs, are not in OpenTofu state. Destroying the cluster without deleting PVCs first leaves orphaned volumes. This is tracked as a pre-destroy cleanup task.
- Each new policy given to an add-on role must also be added to the `iam:PolicyARN` allow-list of the EKS CI role in `bootstrap/`.
