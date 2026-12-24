# A development environment that works from Monday to Friday, from 8 to 20.
# Replace the names with yours and run: terraform init && terraform apply

terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "office_hours" {
  source = "../.."

  name      = "dev"
  time_zone = "America/Argentina/Buenos_Aires"
  start     = "08:00"
  stop      = "20:00"

  ecs_services = {
    api    = { cluster = "dev", service = "api", desired_count = 2 }
    worker = { cluster = "dev", service = "worker" }
  }
  rds_instances = {
    database = "dev-postgres"
  }
}

output "schedules" {
  value = module.office_hours.schedules
}

output "start_now" {
  value = module.office_hours.start_now
}
