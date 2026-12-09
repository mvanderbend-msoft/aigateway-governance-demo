# Azure AI Gateway governance demo

This repo shows how to test [Azure AI Gateway](https://azure.github.io/aigateway/) governance in CI/CD. Access is managed through Entra groups (for example, filled by access packages). Limits live on model aliases. On every push and pull request, the pipeline checks both.

## What the pipeline tests

**1. Policies.** `scripts/check-policies.ps1` reads the live gateway and compares every alias and the gateway-wide policies with [`tests/expected-policies.json`](tests/expected-policies.json). If someone changes a limit in the portal, the pipeline fails. It also fails if a new alias has no cost limit.

**2. Access per Entra group.** `scripts/test-access.ps1` signs in as three identities and calls the aliases listed in [`tests/access-scenarios.json`](tests/access-scenarios.json):

| Identity | Entra group | Expected |
|---|---|---|
| `regular-user` | AI Gateway - Claude Coding Users | Regular aliases work, `-power` aliases return 403 |
| `power-user` | AI Gateway - Claude Coding Power Users | Regular and `-power` aliases work |
| `outsider` | none (only Reader on the gateway) | Everything returns 403 |

Each call uses `max_tokens: 1`, so a full run costs a fraction of a cent.

## How the gateway is set up

```
Access package ──> Entra group ──> runtime role on alias ──> alias policies
                                                              ├─ requests per minute, per user
                                                              ├─ daily cost limit, per user
                                                              └─ monthly budget, shared by everyone on the alias
Gateway ──> monthly cost cap, shared by all aliases
```

Limits can't target an Entra group directly, because AI Gateway tokens don't carry `groups` or `roles` claims. That's why each group gets its own aliases (`claude-*` and `claude-*-power`).

## Setup

The pipeline signs in with OpenID Connect (federated credentials), so there are no secrets. Every identity is an app registration with a federated credential for `repo:<owner>/<repo>:ref:refs/heads/main` and `repo:<owner>/<repo>:pull_request`.

Set these **repository variables** (Settings > Secrets and variables > Actions > Variables):

| Variable | Value |
|---|---|
| `AZURE_TENANT_ID` | Entra tenant ID |
| `GATEWAY_ID` | ARM ID of the gateway (`/subscriptions/.../providers/Microsoft.ApiManagement/aigateways/<name>`) |
| `GATEWAY_URL` | `https://<gateway-host>/default/models/anthropic/v1/messages` |
| `REGULAR_USER_CLIENT_ID` | Client ID of the identity in the regular group |
| `POWER_USER_CLIENT_ID` | Client ID of the identity in the power group |
| `OUTSIDER_CLIENT_ID` | Client ID of the identity with no group (needs Reader on the gateway for the policy check) |

## Making a change

To change a limit, update `tests/expected-policies.json` and the gateway in the same pull request. To add a scenario, add a line to `tests/access-scenarios.json`.

## Troubleshooting

- **AADSTS700213 (no matching federated identity record):** GitHub can use immutable IDs in the subject, for example `repo:<owner>@<owner-id>/<repo>@<repo-id>:ref:refs/heads/main`. Copy the exact subject from the error into the federated credential.
- **AADSTS53003 (blocked by Conditional Access):** a tenant policy for workload identities blocked the runner's IP. Rerun the job, or use a self-hosted runner in an allowed network.
