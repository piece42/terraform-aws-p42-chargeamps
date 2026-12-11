# One policy per capability; local.role_policies says which Lambda gets which.
locals {
  arn_prefix = "arn:aws:ssm:${data.aws_region.current.id}:${data.aws_caller_identity.current.account_id}:parameter"

  table_arns   = [aws_dynamodb_table.chargeamps_ddb.arn, "${aws_dynamodb_table.chargeamps_ddb.arn}/*"]
  account_arns = [aws_dynamodb_table.chargeamps_accounts.arn, "${aws_dynamodb_table.chargeamps_accounts.arn}/*"]

  config_parameter_arns = [for name in [
    var.chargeamps_api_key_parameter_name,
    var.chargeamps_base_url_parameter_name,
    var.chargeamps_default_retention_days_parameter_name,
    var.chargeamps_api_time_zone_parameter_name,
  ] : "${local.arn_prefix}${name}"]

  policy_statements = {
    data_write = [{
      Effect = "Allow"
      Action = ["dynamodb:BatchGetItem", "dynamodb:BatchWriteItem", "dynamodb:DescribeTable", "dynamodb:GetItem",
      "dynamodb:PutItem", "dynamodb:Query", "dynamodb:UpdateItem"]
      Resource = local.table_arns
    }]
    # Only the management function: the purge of a location's data (DELETE /management/accounts/{locationid}?purge=true). It queries the keys
    # with data_write, then deletes them in batches (BatchWriteItem, which data_write allows).
    data_delete = [{
      Effect   = "Allow"
      Action   = ["dynamodb:DeleteItem"]
      Resource = local.table_arns
    }]
    data_read = [{
      Effect   = "Allow"
      Action   = ["dynamodb:BatchGetItem", "dynamodb:DescribeTable", "dynamodb:GetItem", "dynamodb:Query"]
      Resource = local.table_arns
    }]
    accounts_list = [{
      Effect   = "Allow"
      Action   = ["dynamodb:Query"]
      Resource = local.account_arns
    }]
    # ConditionCheckItem and UpdateItem are what the transactional token save needs.
    accounts_use = [{
      Effect   = "Allow"
      Action   = ["dynamodb:ConditionCheckItem", "dynamodb:GetItem", "dynamodb:UpdateItem"]
      Resource = local.account_arns
    }]
    accounts_delete = [{
      Effect   = "Allow"
      Action   = ["dynamodb:DeleteItem"]
      Resource = local.account_arns
    }]
    config_read = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameter", "ssm:GetParameters"]
      Resource = local.config_parameter_arns
    }]
    synthetic_read = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameter", "ssm:GetParameters"]
      Resource = ["${local.arn_prefix}/pal/chargeamps/synthetic-*"]
    }]
    # Every call has to bind the ciphertext to a login and field.
    kms = [{
      Effect   = "Allow"
      Action   = ["kms:Encrypt", "kms:Decrypt"]
      Resource = [aws_kms_key.chargeamps_credentials.arn]
      Condition = {
        Null                        = { "kms:EncryptionContextKeys" = "false" }
        "ForAllValues:StringEquals" = { "kms:EncryptionContextKeys" = ["location_id", "kind", "field"] }
      }
    }]
    events_put = [{
      Effect   = "Allow"
      Action   = ["events:PutEvents"]
      Resource = ["arn:aws:events:${data.aws_region.current.id}:${data.aws_caller_identity.current.account_id}:event-bus/${var.eventbus}"]
    }]
    poll_send = [{
      Effect   = "Allow"
      Action   = ["sqs:SendMessage"]
      Resource = [aws_sqs_queue.poll.arn]
    }]
    poll_consume = [{
      Effect   = "Allow"
      Action   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
      Resource = [aws_sqs_queue.poll.arn]
    }]
    history_send = [{
      Effect   = "Allow"
      Action   = ["sqs:SendMessage"]
      Resource = [aws_sqs_queue.history.arn]
    }]
    history_consume = [{
      Effect   = "Allow"
      Action   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
      Resource = [aws_sqs_queue.history.arn]
    }]
  }

  # Role names are only known after the Lambdas exist, so the attachments are keyed by the static names here.
  role_names = {
    mgmt           = module.chargeamps_mgmt_lambda.function_role_name
    dispatcher     = module.chargeamps_dispatcher_lambda.function_role_name
    poll_worker    = module.chargeamps_poll_worker_lambda.function_role_name
    history_worker = module.chargeamps_history_worker_lambda.function_role_name
    event_handler  = module.chargeamps_event_handler_lambda.function_role_name
    api            = module.chargeamps_api_lambda.function_role_name
  }

  role_policies = {
    mgmt = ["data_write", "data_delete", "accounts_list", "accounts_use", "accounts_delete", "config_read",
    "kms", "events_put"]
    dispatcher     = ["accounts_list"]
    poll_worker    = ["data_write", "accounts_use", "config_read", "kms", "events_put", "history_send", "poll_consume"]
    history_worker = ["data_write", "accounts_use", "config_read", "kms", "events_put", "history_consume"]
    event_handler  = ["data_write", "events_put"]
    api            = ["data_read", "synthetic_read", "events_put"]
  }

  # The dispatcher only sends to the poll queue.
  extra_policies = { dispatcher = ["poll_send"] }

  attachments = merge([
    for role, policies in local.role_policies : {
      for policy in concat(policies, lookup(local.extra_policies, role, [])) : "${role}/${policy}" => { role = role, policy = policy }
    }
  ]...)
}

resource "aws_iam_policy" "chargeamps" {
  for_each = local.policy_statements
  name     = "ChargeAmps_${each.key}"
  policy   = jsonencode({ Version = "2012-10-17", Statement = each.value })
}

resource "aws_iam_role_policy_attachment" "chargeamps" {
  for_each   = local.attachments
  role       = local.role_names[each.value.role]
  policy_arn = aws_iam_policy.chargeamps[each.value.policy].arn
}

resource "aws_iam_role" "eventbridge_scheduler_role" {
  name = "eventbridge_scheduler_role_chargeamps"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "eventbridge_scheduler" {
  name = "InvokeChargeAmpsDispatcher"
  role = aws_iam_role.eventbridge_scheduler_role.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["lambda:InvokeFunction"]
      Resource = module.chargeamps_dispatcher_lambda.function_arn
    }]
  })
}
