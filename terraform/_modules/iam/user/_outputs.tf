output "arns" {
  description = "User ARNs by user name"
  value       = { for name, m in module.iam_user : name => m.iam_user_arn }
}

output "access_key_ids" {
  description = "Access key IDs by user name (empty unless create_access_keys)"
  value       = { for name, m in module.iam_user : name => m.iam_access_key_id }
}

output "access_key_secrets" {
  description = "Access key secrets by user name (empty unless create_access_keys)"
  value       = { for name, m in module.iam_user : name => m.iam_access_key_secret }
  sensitive   = true
}
