# Plan-time tests for the module. The azurerm provider is mocked, so no credentials, no
# features block, and no cloud calls are needed:
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  location          = "uksouth"
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01"

  cognitive_accounts = {
    "ais-ldo-uks-tst-01" = {
      deployments = {
        "gpt" = {
          model = { name = "gpt-4.1-mini", version = "2025-04-14" }
        }
      }
    }
  }
}

# The defaults are secure: a Foundry (AIServices) account with Entra-only auth, no public endpoint,
# a system-assigned identity, a custom subdomain derived from the name, a hardened default RAI policy
# of ten filters (eight harm plus two Prompt Shields), and a deployment bound to that policy.
run "creates_secure_foundry_account" {
  command = plan

  assert {
    condition     = azurerm_cognitive_account.this["ais-ldo-uks-tst-01"].kind == "AIServices"
    error_message = "Default account kind should be AIServices (the unified Foundry resource)."
  }

  assert {
    condition     = azurerm_cognitive_account.this["ais-ldo-uks-tst-01"].local_auth_enabled == false
    error_message = "Accounts must be Entra-only (account keys disabled) by default."
  }

  assert {
    condition     = azurerm_cognitive_account.this["ais-ldo-uks-tst-01"].public_network_access_enabled == false
    error_message = "The public endpoint must be disabled by default."
  }

  assert {
    condition     = azurerm_cognitive_account.this["ais-ldo-uks-tst-01"].custom_subdomain_name == "ais-ldo-uks-tst-01"
    error_message = "custom_subdomain_name should default to the account name."
  }

  assert {
    condition     = azurerm_cognitive_account.this["ais-ldo-uks-tst-01"].identity[0].type == "SystemAssigned"
    error_message = "The account should get a system-assigned identity by default."
  }

  assert {
    condition     = length(azurerm_cognitive_account_rai_policy.default) == 1
    error_message = "A default RAI policy should be built for an AIServices account."
  }

  # Four harm categories times two directions (8), plus the two Prompt Shields (10).
  assert {
    condition     = length(azurerm_cognitive_account_rai_policy.default["ais-ldo-uks-tst-01"].content_filter) == 10
    error_message = "The default RAI policy should carry the eight harm filters and both Prompt Shields."
  }

  assert {
    condition     = anytrue([for f in azurerm_cognitive_account_rai_policy.default["ais-ldo-uks-tst-01"].content_filter : f.name == "Indirect Attack"])
    error_message = "The Indirect Attack (XPIA) Prompt Shield must be present by default."
  }

  # The provider refuses a severity on a Prompt Shield, which a mocked plan does not show.
  assert {
    condition = alltrue([
      for f in azurerm_cognitive_account_rai_policy.default["ais-ldo-uks-tst-01"].content_filter :
      contains(["Jailbreak", "Indirect Attack"], f.name) ? f.severity_threshold == null : f.severity_threshold == "Medium"
    ])
    error_message = "The harm filters should have the Medium severity, and the Prompt Shields none."
  }

  assert {
    condition     = alltrue([for f in azurerm_cognitive_account_rai_policy.default["ais-ldo-uks-tst-01"].content_filter : f.filter_enabled && f.block_enabled])
    error_message = "Every filter of the default RAI policy should be on and should block."
  }

  assert {
    condition     = azurerm_cognitive_deployment.this["ais-ldo-uks-tst-01/gpt"].rai_policy_name == "ais-ldo-uks-tst-01-rai"
    error_message = "A deployment with no explicit policy should bind to the account's default RAI policy."
  }

  assert {
    condition     = azurerm_cognitive_deployment.this["ais-ldo-uks-tst-01/gpt"].sku[0].name == "GlobalStandard"
    error_message = "Deployments should default to the GlobalStandard (consumption) SKU."
  }
}

# Prompt Shields can be turned off, leaving only the eight harm-category filters.
run "prompt_shields_can_be_disabled" {
  command = plan

  variables {
    cognitive_accounts = {
      "ais-ldo-uks-tst-01" = {
        default_rai_policy = { enable_prompt_shields = false }
      }
    }
  }

  assert {
    condition     = length(azurerm_cognitive_account_rai_policy.default["ais-ldo-uks-tst-01"].content_filter) == 8
    error_message = "Disabling Prompt Shields should leave only the eight harm-category filters."
  }
}

# The default policy can be opted out entirely; deployments then carry no RAI policy name.
run "default_rai_policy_can_be_opted_out" {
  command = plan

  variables {
    cognitive_accounts = {
      "ais-ldo-uks-tst-01" = {
        create_default_rai_policy = false
        deployments = {
          "gpt" = { model = { name = "gpt-4.1-mini" } }
        }
      }
    }
  }

  assert {
    condition     = length(azurerm_cognitive_account_rai_policy.default) == 0
    error_message = "create_default_rai_policy = false should build no default policy."
  }

  assert {
    condition     = length(azurerm_cognitive_deployment.this) == 1
    error_message = "The deployment should still be created when the default RAI policy is opted out."
  }
}

# A custom RAI policy is created and keyed as "<account>/<policy>".
run "custom_rai_policy_is_created" {
  command = plan

  variables {
    cognitive_accounts = {
      "ais-ldo-uks-tst-01" = {
        rai_policies = {
          "strict" = {
            content_filters = [
              { name = "Hate", source = "Prompt" },
              { name = "Hate", source = "Completion" },
            ]
          }
        }
      }
    }
  }

  assert {
    condition     = length(azurerm_cognitive_account_rai_policy.custom["ais-ldo-uks-tst-01/strict"].content_filter) == 2
    error_message = "A custom RAI policy should be created with its supplied content filters."
  }
}

# A custom filter is Medium unless it says otherwise. The four filters that are only on or off get no
# severity, because the provider refuses one there, which a mocked plan does not show.
run "custom_filter_severity" {
  command = plan

  variables {
    cognitive_accounts = {
      "ais-ldo-uks-tst-01" = {
        rai_policies = {
          "mixed" = {
            content_filters = [
              { name = "Hate", source = "Prompt" },
              { name = "Violence", source = "Completion", severity_threshold = "Low", filter_enabled = false, block_enabled = false },
              { name = "Profanity", source = "Prompt" },
              { name = "Jailbreak", source = "Prompt" },
              { name = "Indirect Attack", source = "Prompt" },
              { name = "Protected Material Text", source = "Completion" },
              { name = "Protected Material Code", source = "Completion" },
            ]
          }
          "one-filter" = {
            content_filters = [{ name = "Sexual", source = "Completion" }]
          }
        }
      }
    }
  }

  assert {
    condition = [
      for f in azurerm_cognitive_account_rai_policy.custom["ais-ldo-uks-tst-01/mixed"].content_filter : f.severity_threshold == null ? "none" : f.severity_threshold
    ] == ["Medium", "Low", "Medium", "none", "none", "none", "none"]
    error_message = "A filter should be Medium, or what the caller gives, and a filter without a severity should get none."
  }

  assert {
    condition = [
      for f in azurerm_cognitive_account_rai_policy.custom["ais-ldo-uks-tst-01/mixed"].content_filter : [f.name, f.source, f.filter_enabled, f.block_enabled]
      ] == [
      for f in var.cognitive_accounts["ais-ldo-uks-tst-01"].rai_policies["mixed"].content_filters : [f.name, f.source, f.filter_enabled, f.block_enabled]
    ]
    error_message = "Everything else about a filter should be what the caller gives."
  }

  assert {
    condition     = azurerm_cognitive_account_rai_policy.custom["ais-ldo-uks-tst-01/one-filter"].content_filter[0].severity_threshold == "Medium"
    error_message = "Two custom policies with a different number of filters should both be created."
  }
}

# A non-AIServices, non-OpenAI account (Document Intelligence) gets no default RAI policy.
run "document_intelligence_has_no_rai_policy" {
  command = plan

  variables {
    cognitive_accounts = {
      "docintel-ldo-uks-tst-01" = {
        kind = "FormRecognizer"
      }
    }
  }

  assert {
    condition     = length(azurerm_cognitive_account_rai_policy.default) == 0
    error_message = "RAI policies apply only to OpenAI / AIServices; FormRecognizer should get none."
  }
}

# Validation: an unsupported kind is rejected.
run "rejects_invalid_kind" {
  command = plan

  variables {
    cognitive_accounts = {
      "bad" = { kind = "NotARealKind" }
    }
  }

  expect_failures = [var.cognitive_accounts]
}

# Validation: deployments are only valid on OpenAI / AIServices accounts.
run "rejects_deployment_on_speech_account" {
  command = plan

  variables {
    cognitive_accounts = {
      "speech" = {
        kind = "SpeechServices"
        deployments = {
          "gpt" = { model = { name = "gpt-4.1-mini" } }
        }
      }
    }
  }

  expect_failures = [var.cognitive_accounts]
}

# Validation: network_acls.bypass is rejected on kinds that do not support it (FormRecognizer).
run "rejects_bypass_on_form_recognizer" {
  command = plan

  variables {
    cognitive_accounts = {
      "docintel-ldo-uks-tst-01" = {
        kind         = "FormRecognizer"
        network_acls = { default_action = "Deny", bypass = "AzureServices" }
      }
    }
  }

  expect_failures = [var.cognitive_accounts]
}

# Validation: project management is only supported on AIServices accounts.
run "rejects_project_management_on_openai" {
  command = plan

  variables {
    cognitive_accounts = {
      "oai-ldo-uks-tst-01" = {
        kind                       = "OpenAI"
        project_management_enabled = true
      }
    }
  }

  expect_failures = [var.cognitive_accounts]
}

# The identity is system-assigned unless the caller says otherwise.
run "identity_none_omits_the_identity_block" {
  command = plan

  variables {
    cognitive_accounts = {
      "ais-ldo-uks-tst-01" = { identity = { type = "None" } }
    }
  }

  assert {
    condition     = length(azurerm_cognitive_account.this["ais-ldo-uks-tst-01"].identity) == 0
    error_message = "identity = { type = \"None\" } should omit the identity block."
  }
}

run "user_assigned_identity_passes_through" {
  command = plan

  variables {
    cognitive_accounts = {
      "ais-ldo-uks-tst-01" = {
        identity = { type = "UserAssigned", identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-01"] }
      }
    }
  }

  assert {
    condition     = azurerm_cognitive_account.this["ais-ldo-uks-tst-01"].identity[0].type == "UserAssigned" && length(azurerm_cognitive_account.this["ais-ldo-uks-tst-01"].identity[0].identity_ids) == 1
    error_message = "A caller's UserAssigned identity should reach the account unchanged."
  }
}

run "rejects_an_unknown_identity_type" {
  command = plan

  variables {
    cognitive_accounts = {
      "ais-ldo-uks-tst-01" = { identity = { type = "Systemassigned" } }
    }
  }

  expect_failures = [var.cognitive_accounts]
}

run "rejects_user_assigned_identity_without_identity_ids" {
  command = plan

  variables {
    cognitive_accounts = {
      "ais-ldo-uks-tst-01" = { identity = { type = "UserAssigned" } }
    }
  }

  expect_failures = [var.cognitive_accounts]
}

run "rejects_project_management_without_an_identity" {
  command = plan

  variables {
    cognitive_accounts = {
      "ais-ldo-uks-tst-01" = {
        project_management_enabled = true
        identity                   = { type = "None" }
      }
    }
  }

  expect_failures = [var.cognitive_accounts]
}
