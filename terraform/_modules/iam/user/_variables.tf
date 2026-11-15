variable "users" {
  description = "List of user names"
  type        = list(string)
}

variable "create_access_keys" {
  description = "Create an access key for every user (long-lived keys, only for local emulators like Floci)"
  type        = bool
  default     = false
}
