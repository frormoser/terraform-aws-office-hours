data "aws_partition" "current" {}
data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

locals {
  partition = data.aws_partition.current.partition
  here      = "${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}"

  # Minutes since midnight, to be able to start the databases earlier.
  start = tonumber(split(":", var.start)[0]) * 60 + tonumber(split(":", var.start)[1])
  stop  = tonumber(split(":", var.stop)[0]) * 60 + tonumber(split(":", var.stop)[1])
  days  = join(",", [for day in ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"] : day if contains(var.days, day)])

  services = { for key, service in var.ecs_services : "ecs-${key}" => {
    arn     = "arn:${local.partition}:ecs:${local.here}:service/${service.cluster}/${service.service}"
    actions = ["ecs:UpdateService"]
    start = {
      minute  = local.start
      call    = "ecs:updateService"
      input   = jsonencode({ Cluster = service.cluster, Service = service.service, DesiredCount = service.desired_count })
      command = "aws ecs update-service --cluster ${service.cluster} --service ${service.service} --desired-count ${service.desired_count}"
    }
    stop = {
      minute  = local.stop
      call    = "ecs:updateService"
      input   = jsonencode({ Cluster = service.cluster, Service = service.service, DesiredCount = 0 })
      command = "aws ecs update-service --cluster ${service.cluster} --service ${service.service} --desired-count 0"
    }
  } }

  instances = { for key, id in var.ec2_instances : "ec2-${key}" => {
    arn     = "arn:${local.partition}:ec2:${local.here}:instance/${id}"
    actions = ["ec2:StartInstances", "ec2:StopInstances"]
    start = {
      minute  = local.start
      call    = "ec2:startInstances"
      input   = jsonencode({ InstanceIds = [id] })
      command = "aws ec2 start-instances --instance-ids ${id}"
    }
    stop = {
      minute  = local.stop
      call    = "ec2:stopInstances"
      input   = jsonencode({ InstanceIds = [id] })
      command = "aws ec2 stop-instances --instance-ids ${id}"
    }
  } }

  databases = { for key, id in var.rds_instances : "rds-${key}" => {
    arn     = "arn:${local.partition}:rds:${local.here}:db:${id}"
    actions = ["rds:StartDBInstance", "rds:StopDBInstance"]
    start = {
      minute  = local.start - var.database_lead
      call    = "rds:startDBInstance"
      input   = jsonencode({ DbInstanceIdentifier = id })
      command = "aws rds start-db-instance --db-instance-identifier ${id}"
    }
    stop = {
      minute  = local.stop
      call    = "rds:stopDBInstance"
      input   = jsonencode({ DbInstanceIdentifier = id })
      command = "aws rds stop-db-instance --db-instance-identifier ${id}"
    }
  } }

  resources = merge(local.services, local.instances, local.databases)
  schedules = merge(
    { for key, resource in local.resources : "${key}-start" => resource.start },
    { for key, resource in local.resources : "${key}-stop" => resource.stop },
  )
}

resource "aws_scheduler_schedule_group" "this" {
  name = "${var.name}-office-hours"
}

# The scheduler calls the AWS API by itself: there is no Lambda to maintain.
resource "aws_scheduler_schedule" "this" {
  #checkov:skip=CKV_AWS_297:The payload only has the names of the resources, and AWS encrypts it with its own key
  for_each = local.schedules

  name       = each.key
  group_name = aws_scheduler_schedule_group.this.name

  schedule_expression          = "cron(${each.value.minute % 60} ${floor(each.value.minute / 60)} ? * ${local.days} *)"
  schedule_expression_timezone = var.time_zone

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:${local.partition}:scheduler:::aws-sdk:${each.value.call}"
    role_arn = aws_iam_role.scheduler.arn
    input    = each.value.input

    retry_policy {
      maximum_event_age_in_seconds = 3600
      maximum_retry_attempts       = 10
    }
  }

  lifecycle {
    precondition {
      condition     = each.value.minute >= 0
      error_message = "The databases would have to start the day before. Use a later start or a shorter database_lead."
    }
  }
}

resource "aws_iam_role" "scheduler" {
  name = "${var.name}-office-hours"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "scheduler.amazonaws.com" }
      Condition = { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id } }
    }]
  })
}

# One statement per resource: the role can't touch anything that is not on the list.
resource "aws_iam_role_policy" "scheduler" {
  name = "start-and-stop"
  role = aws_iam_role.scheduler.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [for resource in values(local.resources) : {
      Effect   = "Allow"
      Action   = resource.actions
      Resource = resource.arn
    }]
  })

  lifecycle {
    precondition {
      condition     = length(local.resources) > 0
      error_message = "List at least one ECS service, EC2 instance or RDS instance."
    }
  }
}
