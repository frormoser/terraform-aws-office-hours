# AWS is mocked: the tests need no account and no credentials, and create nothing.

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
}

variables {
  name          = "dev"
  time_zone     = "Europe/Berlin"
  ecs_services  = { api = { cluster = "dev", service = "api", desired_count = 2 } }
  ec2_instances = { runner = "i-0123456789abcdef0" }
  rds_instances = { database = "dev-postgres" }
}

run "everything_has_a_start_and_a_stop" {
  command = plan

  assert {
    condition = toset(keys(aws_scheduler_schedule.this)) == toset([
      "ecs-api-start", "ecs-api-stop",
      "ec2-runner-start", "ec2-runner-stop",
      "rds-database-start", "rds-database-stop",
    ])
    error_message = "Each resource needs one schedule to start and one to stop."
  }

  assert {
    condition     = alltrue([for schedule in aws_scheduler_schedule.this : schedule.schedule_expression_timezone == "Europe/Berlin"])
    error_message = "The hours are the ones of the team, not UTC."
  }

  assert {
    condition     = output.hours_on == 60
    error_message = "From 8 to 20, five days a week, is 60 hours."
  }
}

run "it_works_on_weekdays_from_8_to_20" {
  command = plan

  assert {
    condition     = aws_scheduler_schedule.this["ecs-api-start"].schedule_expression == "cron(0 8 ? * MON,TUE,WED,THU,FRI *)"
    error_message = "The service starts at 8 on weekdays."
  }

  assert {
    condition     = aws_scheduler_schedule.this["ecs-api-stop"].schedule_expression == "cron(0 20 ? * MON,TUE,WED,THU,FRI *)"
    error_message = "The service stops at 20 on weekdays."
  }

  assert {
    condition     = aws_scheduler_schedule.this["rds-database-start"].schedule_expression == "cron(45 7 ? * MON,TUE,WED,THU,FRI *)"
    error_message = "The database starts 15 minutes before the rest."
  }
}

run "a_service_comes_back_as_it_was" {
  command = plan

  assert {
    condition     = jsondecode(aws_scheduler_schedule.this["ecs-api-start"].target[0].input).DesiredCount == 2
    error_message = "The service has to return with its two tasks."
  }

  assert {
    condition     = jsondecode(aws_scheduler_schedule.this["ecs-api-stop"].target[0].input).DesiredCount == 0
    error_message = "Off means no tasks."
  }
}

run "the_role_only_reaches_what_is_on_the_list" {
  command = plan

  assert {
    condition = toset([for statement in jsondecode(aws_iam_role_policy.scheduler.policy).Statement : statement.Resource]) == toset([
      "arn:aws:ecs:us-east-1:123456789012:service/dev/api",
      "arn:aws:ec2:us-east-1:123456789012:instance/i-0123456789abcdef0",
      "arn:aws:rds:us-east-1:123456789012:db:dev-postgres",
    ])
    error_message = "The role can't have wildcards or extra resources."
  }

  assert {
    condition     = length(regexall("[*]", aws_iam_role_policy.scheduler.policy)) == 0
    error_message = "No permission can use a wildcard."
  }
}

run "another_working_day" {
  command = plan

  variables {
    start         = "09:30"
    stop          = "18:15"
    days          = ["SAT", "MON"]
    database_lead = 45
  }

  assert {
    condition     = aws_scheduler_schedule.this["rds-database-start"].schedule_expression == "cron(45 8 ? * MON,SAT *)"
    error_message = "45 minutes before 9:30 is 8:45."
  }

  assert {
    condition     = aws_scheduler_schedule.this["ec2-runner-stop"].schedule_expression == "cron(15 18 ? * MON,SAT *)"
    error_message = "The instance stops at 18:15."
  }
}

run "production_is_refused" {
  command = plan

  variables {
    name          = "acme-prod"
    ecs_services  = { api = { cluster = "production", service = "api" } }
    ec2_instances = { prod-runner = "i-0123456789abcdef0" }
    rds_instances = { database = "prod_postgres" }
  }

  expect_failures = [var.name, var.ecs_services, var.ec2_instances, var.rds_instances]
}

run "words_that_only_look_like_prod_are_fine" {
  command = plan

  variables {
    name          = "preprod"
    ecs_services  = { catalog = { cluster = "preprod", service = "products" } }
    ec2_instances = {}
    rds_instances = {}
  }

  assert {
    condition     = length(aws_scheduler_schedule.this) == 2
    error_message = "Preprod can be off, and products is not production."
  }
}

run "a_day_that_stops_before_it_starts" {
  command = plan

  variables {
    start = "20:00"
    stop  = "08:00"
  }

  expect_failures = [var.stop]
}

run "a_database_that_would_start_the_day_before" {
  command = plan

  variables {
    start = "00:10"
  }

  expect_failures = [aws_scheduler_schedule.this]
}

run "nothing_to_switch_off" {
  command = plan

  variables {
    ecs_services  = {}
    ec2_instances = {}
    rds_instances = {}
  }

  expect_failures = [aws_iam_role_policy.scheduler]
}
