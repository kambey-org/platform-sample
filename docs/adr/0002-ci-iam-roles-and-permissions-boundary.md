# ADR 0002: CI IAM roles per stack with a permissions boundary

- **Status:** Accepted
- **Date:** 2026-12-13

## Context

GitHub Actions deploys the AWS infrastructure (stacks `vpc` and `eks`) through OIDC, so there are no long-lived keys. The EKS stack has to create IAM roles for the cluster, the nodes, the add-ons and the admin access entry, and attach policies to them.

A CI identity with `iam:CreateRole` and `iam:AttachRolePolicy` and no limits can give itself admin. It only needs to create a new role with `AdministratorAccess` and assume it. The same risk comes from a compromised workflow or a mistake in a pull request. CI permissions must therefore be scoped so that the worst case stays inside one stack.

## Decision

1. **The CI roles live in `bootstrap/`.** They are not part of the stacks they deploy. Bootstrap is applied locally by a human. A stack can't change its own permissions.
2. **Each stack has two roles: plan and apply.** Examples: `vpc-tofu-plan` and `vpc-tofu-apply`, `eks-tofu-plan` and `eks-tofu-apply`.
   - **plan:** only the GitHub environment `dev` can assume it. It is used by pull requests. It has read-only access to AWS, read access to the state, and write access to the lock file only.
   - **apply:** only the GitHub environment `prod` can assume it. It is used only on `main`. It can write resources and its own stack's state.
   - A stack can read another stack's state only where it really needs it. EKS reads the VPC outputs, and nothing else.
3. **The roles CI creates are confined:**
   - CI can only create roles under the path `/k8s-lab/eks/`. IAM actions are scoped to `role/k8s-lab/eks/*`.
   - `iam:CreateRole` and `iam:PutRolePolicy` require the `k8s_lab_eks_boundary` permissions boundary (condition `iam:PermissionsBoundary`).
   - The boundary denies the actions needed for escalation: creating roles, users or access keys, changing policies or the boundary, `iam:PassRole`, and `organizations:*`. A role created by CI therefore can't create more roles.
   - `iam:AttachRolePolicy` and `iam:DetachRolePolicy` require both conditions: the policy must be on the `iam:PolicyARN` allow-list (EKS cluster, worker node, CNI, ECR pull-only, EBS CSI), and the boundary must be set.
   - `iam:PassRole` is limited by `iam:PassedToService` to `eks`, `ec2` and `pods.eks`.
   - `iam:CreateServiceLinkedRole` is limited to the EKS service-linked roles.
4. **The initial IAM action lists were generated** with `pike` (static analysis) and `iamlive` (recording the API calls of a local run). They were then narrowed by hand.

## Alternatives considered

| Option | Why it was rejected |
|---|---|
| One admin role for CI | Simplest, but a compromised or buggy workflow has full control of the account. |
| One role for all AWS stacks | Fewer roles. But a resource added to the wrong stack by mistake (for example EKS code in the VPC stack) would deploy without any error. Separate roles catch this as `AccessDenied`. |
| Scoped CI roles without a boundary | Path and policy allow-lists limit what CI attaches, but inline policies (`PutRolePolicy`) could still give a new role any permission. The boundary caps the permissions of every role CI creates. |
| CI roles defined inside each stack | A stack could grow its own permissions in the same pull request that uses them. |

## Consequences

**Positive**
- Damage from a mistake or a compromise stays inside one stack. There is no path to account admin through role creation.
- Pull-request plans can't change infrastructure: the plan role has no write permissions, and only the `dev` environment can assume it.
- Least privilege is visible in code and can be reviewed in `bootstrap/terraform/*_roles.tf`.

**Negative / trade-offs**
- Every new resource type, add-on or managed policy needs a change in `bootstrap/` and a manual `tofu apply` before CI can use it.
- `pike` and `iamlive` don't find every permission. Calls made on the AWS side, such as EKS checking service-linked roles, and destroy-only actions show up only when they fail in CI. Destroy permissions must be tested explicitly. A typo in a delete action (`els:` instead of `eks:`) wouldn't break apply, only destroy.
- The boundary and the path are tied to `/k8s-lab/eks/`. Changing the path replaces every role, and with it the cluster.
- Bootstrap state is local. It has to be migrated or recreated when the AWS account changes.
