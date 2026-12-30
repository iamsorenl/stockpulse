# The app as a zip package (infra/build-zip.sh) on Lambda's Python runtime.
# Zip code is stored free by Lambda; container images are billed per GB in ECR.

# Deploys pass through here because Lambda takes at most 50 MB directly. The
# workflow deletes the zip after each deploy; the expiry catches failed runs.
resource "aws_s3_bucket" "deploy" {
  bucket        = "stockpulse-deploy-${data.aws_caller_identity.me.account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "deploy" {
  bucket                  = aws_s3_bucket.deploy.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "deploy" {
  bucket = aws_s3_bucket.deploy.id
  rule {
    id     = "expire-packages"
    status = "Enabled"
    filter {}
    expiration {
      days = 1
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

resource "aws_cloudwatch_log_group" "web" {
  name              = "/aws/lambda/stockpulse-web"
  retention_in_days = 14
}

resource "aws_lambda_function" "web" {
  function_name = "stockpulse-web"
  role          = aws_iam_role.lambda.arn
  runtime       = "python3.12"
  handler       = "run.sh"
  architectures = ["arm64"]
  memory_size   = 1024
  timeout       = 180 # cold-ticker sentiment takes 90-130 s
  s3_bucket     = aws_s3_bucket.deploy.id
  s3_key        = "stockpulse.zip"

  # Lambda Web Adapter 1.1.0: runs uvicorn as a normal web server.
  layers = ["arn:aws:lambda:${var.region}:753240598075:layer:LambdaAdapterLayerArm64:30"]

  depends_on = [aws_cloudwatch_log_group.web]

  # CI deploys new code (.github/workflows/deploy.yml); don't roll it back.
  lifecycle {
    ignore_changes = [s3_bucket, s3_key]
  }

  environment {
    variables = {
      AWS_LAMBDA_EXEC_WRAPPER      = "/opt/bootstrap" # hands startup to the adapter
      AWS_LWA_PORT                 = "8080"
      AWS_LWA_READINESS_CHECK_PATH = "/health"
      GROQ_API_KEY_PARAM           = var.groq_key_param
      STOCKPULSE_DB_PATH           = "/tmp/stockpulse.db"
      STOCKPULSE_STORE             = "dynamodb"
      STOCKPULSE_TABLE             = aws_dynamodb_table.app.name
    }
  }
}

resource "aws_lambda_function_url" "web" {
  function_name      = aws_lambda_function.web.function_name
  authorization_type = "NONE"
}

resource "aws_lambda_permission" "web_url" {
  statement_id           = "public-url"
  action                 = "lambda:InvokeFunctionUrl"
  function_name          = aws_lambda_function.web.function_name
  principal              = "*"
  function_url_auth_type = "NONE"
}

resource "aws_lambda_permission" "web_invoke" {
  statement_id             = "public-invoke-via-url"
  action                   = "lambda:InvokeFunction"
  function_name            = aws_lambda_function.web.function_name
  principal                = "*"
  invoked_via_function_url = true
}

output "url" {
  value = aws_lambda_function_url.web.function_url
}
