# Deploys from GitHub Actions without storing AWS keys in GitHub.
#
# GitHub signs a short-lived token for each workflow run (OIDC). AWS trusts
# tokens from GitHub's issuer, and this role accepts only ones issued to pushes
# on main of this repo. The workflow trades the token for temporary credentials.

variable "github_repo" {
  type    = string
  default = "iamsorenl/stockpulse"
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "deploy" {
  name = "stockpulse-github-deploy"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          # Only pushes to main. Pull requests and other branches get no access.
          "token.actions.githubusercontent.com:sub" = "repo:${var.github_repo}:ref:refs/heads/main"
        }
      }
    }]
  })
}

# What a deploy needs: upload the package to the deploy bucket, point the app's
# function at it, and read the function URL for the smoke test.
resource "aws_iam_role_policy" "deploy" {
  name = "deploy-stockpulse"
  role = aws_iam_role.deploy.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Lambda reads the package with the caller's permissions, hence GetObject.
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:GetObject", "s3:DeleteObject"]
        Resource = "${aws_s3_bucket.deploy.arn}/stockpulse.zip"
      },
      {
        Effect = "Allow"
        Action = [
          "lambda:UpdateFunctionCode", "lambda:GetFunction",
          "lambda:GetFunctionConfiguration", # `aws lambda wait function-updated` polls this
          "lambda:GetFunctionUrlConfig",
        ]
        Resource = aws_lambda_function.web.arn
      },
    ]
  })
}

output "deploy_role_arn" {
  value = aws_iam_role.deploy.arn
}
