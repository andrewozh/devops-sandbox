# Floci only: IAM user with an access key for kubectl.
# EKS token auth in Floci rejects the fake test/test keys, so kubectl needs a key of a real IAM user.
resource "aws_iam_user" "this" {
  name          = var.name
  force_destroy = true
}

resource "aws_iam_access_key" "this" {
  user = aws_iam_user.this.name
}

variable "name" {
  type    = string
  default = "kube-admin"
}

output "arn" {
  value = aws_iam_user.this.arn
}

output "access_key_id" {
  value = aws_iam_access_key.this.id
}

output "secret_access_key" {
  value     = aws_iam_access_key.this.secret
  sensitive = true
}
