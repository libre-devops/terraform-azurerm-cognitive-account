# The secure defaults of this module's Cognitive Services accounts and Responsible AI policies. In an
# HCP Terraform or Terraform Enterprise policy set they check every azurerm_cognitive_account and
# azurerm_cognitive_account_rai_policy in a plan, whichever module or resource block it comes from.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_cognitive_account" "account_keys_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.local_auth_enabled == false
    error_message = "Set local_auth_enabled to false, so that callers sign in with Microsoft Entra ID and account keys do not work."
  }
}

resource_policy "azurerm_cognitive_account" "network_closed_or_denied_by_default" {
  enforcement_level = "advisory"

  locals {
    public_access_off = attrs.public_network_access_enabled == false
    denied_by_rules   = core::anytrue([for rules in attrs.network_acls : rules.default_action == "Deny"])
  }

  enforce {
    condition     = core::anytrue([local.public_access_off, local.denied_by_rules])
    error_message = "Set public_network_access_enabled to false, or set default_action to Deny in network_acls, so that the account does not answer every network."
  }
}

resource_policy "azurerm_cognitive_account_rai_policy" "content_filters_block" {
  enforcement_level = "advisory"

  enforce {
    condition = core::alltrue([
      for filter in attrs.content_filter : filter.filter_enabled == true && filter.block_enabled == true
    ])
    error_message = "Set filter_enabled and block_enabled to true in every content_filter, so that harmful content is stopped. Ignore this for a filter that is only meant to annotate."
  }
}

resource_policy "azurerm_cognitive_account_rai_policy" "filters_run_before_the_reply" {
  enforcement_level = "advisory"

  enforce {
    # Left out, Azure uses its default, which also holds a reply back until it has been checked.
    condition     = attrs.mode == null || attrs.mode == "Blocking" || attrs.mode == "Default"
    error_message = "Set mode to Blocking, because asynchronous filtering can return harmful text before the filter acts. Ignore this if the application removes text that is filtered late."
  }
}
