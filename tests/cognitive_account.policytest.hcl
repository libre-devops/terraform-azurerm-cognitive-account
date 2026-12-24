policytest {
  targets = ["cognitive_account.policy.hcl"]
}

# What the module builds when only the required inputs are given.
resource "azurerm_cognitive_account" "module_defaults" {
  attrs = {
    local_auth_enabled            = false
    public_network_access_enabled = false
    network_acls                  = []
  }
}

# A public endpoint that lets in only the networks on its list.
resource "azurerm_cognitive_account" "public_with_deny_rules" {
  attrs = {
    local_auth_enabled            = false
    public_network_access_enabled = true
    network_acls                  = [{ default_action = "Deny" }]
  }
}

resource "azurerm_cognitive_account" "account_keys_on" {
  expect_failure = true
  attrs = {
    local_auth_enabled            = true
    public_network_access_enabled = false
    network_acls                  = []
  }
}

resource "azurerm_cognitive_account" "account_keys_not_set" {
  expect_failure = true
  attrs = {
    local_auth_enabled            = null
    public_network_access_enabled = false
    network_acls                  = []
  }
}

resource "azurerm_cognitive_account" "public_without_rules" {
  expect_failure = true
  attrs = {
    local_auth_enabled            = false
    public_network_access_enabled = true
    network_acls                  = []
  }
}

resource "azurerm_cognitive_account" "public_with_allow_rules" {
  expect_failure = true
  attrs = {
    local_auth_enabled            = false
    public_network_access_enabled = true
    network_acls                  = [{ default_action = "Allow" }]
  }
}

resource "azurerm_cognitive_account" "public_access_not_set" {
  expect_failure = true
  attrs = {
    local_auth_enabled            = false
    public_network_access_enabled = null
    network_acls                  = []
  }
}

# What the module builds when only the required inputs are given.
resource "azurerm_cognitive_account_rai_policy" "module_defaults" {
  attrs = {
    mode = "Blocking"
    content_filter = [
      { name = "Hate", source = "Prompt", filter_enabled = true, block_enabled = true, severity_threshold = "Medium" },
      { name = "Hate", source = "Completion", filter_enabled = true, block_enabled = true, severity_threshold = "Medium" },
      { name = "Sexual", source = "Prompt", filter_enabled = true, block_enabled = true, severity_threshold = "Medium" },
      { name = "Sexual", source = "Completion", filter_enabled = true, block_enabled = true, severity_threshold = "Medium" },
      { name = "Violence", source = "Prompt", filter_enabled = true, block_enabled = true, severity_threshold = "Medium" },
      { name = "Violence", source = "Completion", filter_enabled = true, block_enabled = true, severity_threshold = "Medium" },
      { name = "Selfharm", source = "Prompt", filter_enabled = true, block_enabled = true, severity_threshold = "Medium" },
      { name = "Selfharm", source = "Completion", filter_enabled = true, block_enabled = true, severity_threshold = "Medium" },
      { name = "Jailbreak", source = "Prompt", filter_enabled = true, block_enabled = true, severity_threshold = "High" },
      { name = "Indirect Attack", source = "Prompt", filter_enabled = true, block_enabled = true, severity_threshold = "High" },
    ]
  }
}

# Azure's own default checks a reply before it is returned.
resource "azurerm_cognitive_account_rai_policy" "mode_not_set" {
  attrs = {
    mode           = null
    content_filter = [{ name = "Hate", source = "Completion", filter_enabled = true, block_enabled = true }]
  }
}

resource "azurerm_cognitive_account_rai_policy" "default_mode" {
  attrs = {
    mode           = "Default"
    content_filter = [{ name = "Hate", source = "Completion", filter_enabled = true, block_enabled = true }]
  }
}

resource "azurerm_cognitive_account_rai_policy" "asynchronous_mode" {
  expect_failure = true
  attrs = {
    mode           = "Asynchronous_filter"
    content_filter = [{ name = "Hate", source = "Completion", filter_enabled = true, block_enabled = true }]
  }
}

# The older name for the asynchronous mode.
resource "azurerm_cognitive_account_rai_policy" "deferred_mode" {
  expect_failure = true
  attrs = {
    mode           = "Deferred"
    content_filter = [{ name = "Hate", source = "Completion", filter_enabled = true, block_enabled = true }]
  }
}

resource "azurerm_cognitive_account_rai_policy" "one_filter_only_annotates" {
  expect_failure = true
  attrs = {
    mode = "Blocking"
    content_filter = [
      { name = "Hate", source = "Prompt", filter_enabled = true, block_enabled = true },
      { name = "Violence", source = "Prompt", filter_enabled = true, block_enabled = false },
    ]
  }
}

resource "azurerm_cognitive_account_rai_policy" "one_filter_off" {
  expect_failure = true
  attrs = {
    mode = "Blocking"
    content_filter = [
      { name = "Hate", source = "Prompt", filter_enabled = true, block_enabled = true },
      { name = "Violence", source = "Prompt", filter_enabled = false, block_enabled = true },
    ]
  }
}
