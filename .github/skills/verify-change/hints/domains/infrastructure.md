# Infrastructure domain

Additions to the standards files, not replacements.

## Infrastructure

**Identity and access**
- Least privilege: no wildcard action or wildcard resource in a policy; no reuse of an over-broad existing role for convenience.
- No long-lived static credentials where a workload identity / instance role would do.
- Privilege escalation paths (a role that can assume or grant broader roles) flagged.

**Exposure**
- Nothing newly reachable from the public internet without an explicit, justified reason: security groups, ingress rules, public IPs, bucket/blob ACLs, database publicly accessible, management ports.
- Network segmentation preserved; no flattening of a tier boundary.
- Default-deny egress where the environment uses it.

**Data protection**
- Encryption at rest enabled with a managed or customer key as the environment requires; TLS enforced in transit; no plaintext protocol enabled.
- Backups configured, retention set, and restore actually exercisable; deletion protection on stateful resources.

**Secrets**
- No secret in IaC source, `.tfvars`, container image, build arg, environment default, or CI config; secrets come from a manager/vault reference.
- CI/CD: no secret exposed to workflows triggered by untrusted contributors; third-party actions/images pinned to an immutable digest, not a floating tag.

**State and change safety**
- IaC state stored remotely with locking and encryption; no local state.
- Blast radius of the change understood: does the plan destroy or replace a stateful resource? A forced replacement of a database, volume, or load balancer is a Blocker until confirmed.
- Change is reviewable as a plan, idempotent on re-apply, and has a stated rollback.
- Resources are declared, not manually created; drift from the declared state called out.

**Containers and orchestration**
- Image: pinned base by digest, non-root user, no unnecessary packages or build tooling in the final layer, no secret in a layer, minimal capabilities, read-only root filesystem where possible.
- Kubernetes: resource requests and limits set, liveness and readiness probes distinct and correct, `PodDisruptionBudget` for anything with availability requirements, no `privileged`/`hostNetwork`/`hostPath` without justification, `imagePullPolicy` and tag strategy consistent, secrets mounted rather than inlined in env where the platform supports it.
- Autoscaling bounds set, and the scale-to-zero / cold-start implication considered.

**Operability and cost**
- Logs, metrics, and alerts wired for the new resource; a failure here is detectable.
- Tagging/labelling conventions followed so the resource is attributable.
- Cost implication of the shape chosen (instance class, storage tier, always-on vs on-demand, cross-AZ or cross-region traffic) noted when non-trivial.
- Single points of failure: single-AZ deployment, one replica, no failover path.

---

