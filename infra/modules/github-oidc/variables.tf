variable "role_name" {
  description = "Name of the IAM role that GitHub Actions assumes, for example stage-certlab-ci-deploy."
  type        = string
}

variable "github_subject" {
  description = "Exact immutable `sub` claim allowed to assume the role: repo:<owner>@<owner-id>/<repo>@<repo-id>:environment:<name>. Wildcards are rejected."
  type        = string

  validation {
    condition     = can(regex("^repo:[A-Za-z0-9_.-]+@[0-9]+/[A-Za-z0-9_.-]+@[0-9]+:environment:[A-Za-z0-9_.-]+$", var.github_subject))
    error_message = "The subject must be repo:<owner>@<owner-id>/<repo>@<repo-id>:environment:<name>, with no wildcard."
  }
}

variable "state_bucket_name" {
  description = "Name of the Terraform state bucket. Supplied privately, never committed."
  type        = string
  sensitive   = true
}

variable "state_key" {
  description = "Key of the state object the role may read and write, for example envs/stage/terraform.tfstate."
  type        = string
}

variable "max_session_duration" {
  description = "Maximum session duration of the role, in seconds."
  type        = number
  default     = 3600

  validation {
    condition     = var.max_session_duration == 3600
    error_message = "Keep the session at one hour, the IAM minimum. A longer session needs its own decision."
  }
}
