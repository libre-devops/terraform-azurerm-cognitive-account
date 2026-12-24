<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Cognitive Account

Azure Cognitive Services accounts (Azure AI Foundry, OpenAI, Document Intelligence, ...) with secure
defaults, model deployments, and a hardened Responsible AI policy built in.

[![CI](https://github.com/libre-devops/terraform-azurerm-cognitive-account/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-cognitive-account/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-cognitive-account?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-cognitive-account/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-cognitive-account)](./LICENSE)

---

## Overview

Azure Cognitive Services accounts keyed by name, secure by default. One entry provisions one account
of any `kind` (**AIServices** for the unified Azure AI Foundry resource, **OpenAI**, **FormRecognizer**
for Document Intelligence, **ContentSafety**, **SpeechServices**, ...), together with its **model
deployments** and **Responsible AI (RAI) policies**.

Secure defaults, all caller-overridable:

- **Entra-only auth**: `local_auth_enabled = false`, so the only credential is an Entra ID token
  (`DefaultAzureCredential`); grant data-plane roles (`Cognitive Services OpenAI User`) rather than
  handing out account keys.
- **No public endpoint**: `public_network_access_enabled = false`. Pair with a private endpoint (the
  `private-endpoint` module), or set it `true` with a deny-by-default `network_acls` allow-list.
- **System-assigned identity** and a **custom subdomain** (defaulted to the account name), both needed
  for token auth and for Azure AI Foundry project management. Set `identity` for user-assigned
  identities (`UserAssigned` or `"SystemAssigned, UserAssigned"` with `identity_ids`), or
  `identity = { type = "None" }` for none on an account without project management.
- **A hardened default RAI policy** for OpenAI / AIServices accounts: Content Safety harm filters
  (Hate, Sexual, Violence, Self-harm) on both prompts and completions, plus **Prompt Shields**
  (Jailbreak and Indirect Attack / XPIA). It is attached to every deployment that does not name its
  own policy. Opt out per account with `create_default_rai_policy = false`, or supply your own via
  `rai_policies`.

For Azure AI Foundry, set `kind = "AIServices"` and `project_management_enabled = true`, then create
projects with the companion `ai-foundry-project` module. The resource group is passed by id and parsed.

> Model availability moves: models are deprecated and retired, and not every model is offered in every
> region or on every deployment SKU. Confirm what is current before pinning a version:
> `az cognitiveservices account list-models -n <account> -g <rg> -o table`.

## Usage

```hcl
module "cognitive_account" {
  source  = "libre-devops/cognitive-account/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  cognitive_accounts = {
    "ais-ldo-uks-prd-001" = {
      kind                       = "AIServices"
      project_management_enabled = true

      deployments = {
        "gpt-5-mini" = {
          model = { name = "gpt-5-mini", version = "2025-08-07" }
          sku   = { name = "GlobalStandard", capacity = 10 }
        }
      }
    }
  }
}
```

Because keys are disabled, an OpenAI-compatible client authenticates with an Entra token and the
calling identity needs `Cognitive Services OpenAI User` on the account (grant it with the
`role-assignment` module).

## Upgrading to 5.2.1

5.0.0 to 5.2.0 gave the two Prompt Shields of the default RAI policy a severity, which azurerm 5 refuses,
so an OpenAI or AIServices account could not be planned with the defaults. If you set
`enable_prompt_shields = false` or `create_default_rai_policy = false` to get round that, take it out again
to have the Prompt Shields back.

## Upgrading from 5.0.x to 5.1.0

`identity` now takes the shape every Libre DevOps module uses. An account without `identity` still
gets a system-assigned identity, so its plan does not change. What changes:

- `identity = { type = "None" }` leaves an account with no identity. Before 5.1.0 there was no way
  to opt out. An account with `project_management_enabled = true` must keep an identity, and the
  plan says so.
- `identity.type` is required. `identity = {}`, which gave a system-assigned identity before,
  fails the plan: remove the line (unset means SystemAssigned) or write
  `identity = { type = "SystemAssigned" }`.
- `identity.type` must be `None`, `SystemAssigned`, `UserAssigned` or
  `"SystemAssigned, UserAssigned"`, and `identity_ids` is required for a `UserAssigned` type and not
  allowed for the others. The plan checks both.

## Upgrading from 4.x

Version 5 of this module requires Terraform 1.17 or later and azurerm `>= 5.0.0, < 6.0.0`. Go straight to
5.2.1 or later: 5.0.0 to 5.2.0 cannot be planned with the default RAI policy.

azurerm 5 changed one thing this module sets. The content filters `Jailbreak`, `Indirect Attack`,
`Protected Material Text` and `Protected Material Code` needed a `severity_threshold` before, and azurerm 5
refuses one, so take it out of those filters in `rai_policies`. Apart from that and `identity` (above), a
4.x call works unchanged. The first plan changes the default RAI policy in place, to take the severity
off its two Prompt Shields. (azurerm 5 removed `azurerm_ai_services`, which this module never used;
`kind = "AIServices"` here is its replacement.)

azurerm 5 also registers no resource providers by default. The subscription needs
`Microsoft.CognitiveServices` registered; list it in the provider's `resource_providers_to_register`,
as the examples do.

## Examples

- [`examples/minimal`](./examples/minimal) - a single AIServices (Foundry) account with the secure
  defaults, no deployment.
- [`examples/complete`](./examples/complete) - an AIServices account with project management, a chat
  and an embedding deployment, an extra custom RAI policy, and the public endpoint flagged on behind a
  firewall; plus a Document Intelligence account. Both accounts' logs ship to a Log Analytics
  workspace via the `diagnostic-settings` module.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `account_keys_off` | `azurerm_cognitive_account` | Set `local_auth_enabled` to false, so that callers sign in with Microsoft Entra ID and account keys do not work. |
| `network_closed_or_denied_by_default` | `azurerm_cognitive_account` | Set `public_network_access_enabled` to false, or set `default_action` to Deny in `network_acls`, so that the account does not answer every network. |
| `content_filters_block` | `azurerm_cognitive_account_rai_policy` | Set `filter_enabled` and `block_enabled` to true in every `content_filter`, so that harmful content is stopped. Ignore this for a filter that is only meant to annotate. |
| `filters_run_before_the_reply` | `azurerm_cognitive_account_rai_policy` | Set mode to Blocking, because asynchronous filtering can return harmful text before the filter acts. Ignore this if the application removes text that is filtered late. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform
policies and their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy recipes mirror
the action, including the storage firewall dance; `just e2e` applies an example then always
destroys it, defaulting to `minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Where the finding is out of this module's
scope, point the justification at the Libre DevOps module that does address it (for example the
private-endpoint module). Both the file and this table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
