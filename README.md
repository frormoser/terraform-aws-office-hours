<img src="docs/week.svg" alt="A week has 168 hours. A test environment that works from 8 to 20 on weekdays needs 60." width="100%">

# AWS office hours

Test environments run all night and all weekend for nobody, and AWS charges for it.
This Terraform module switches them off outside working hours, and back on before
the team arrives.

**[Work out your hours](https://frormoser.github.io/terraform-aws-office-hours/)**:
choose the days and the hours, see how much you stop paying and copy the Terraform.

A personal lab by [Federico Joel Rormoser](https://federicorormoser.netlify.app/).

## Use it

```hcl
module "office_hours" {
  source = "github.com/frormoser/terraform-aws-office-hours?ref=v1.0.0"

  name      = "dev"
  time_zone = "Europe/Berlin"
  start     = "08:00"
  stop      = "20:00"
  days      = ["MON", "TUE", "WED", "THU", "FRI"]

  ecs_services = {
    api    = { cluster = "dev", service = "api", desired_count = 2 }
    worker = { cluster = "dev", service = "worker" }
  }
  ec2_instances = { runner = "i-0123456789abcdef0" }
  rds_instances = { database = "dev-postgres" }
}
```

Then `terraform init` and `terraform apply`. There is a complete example in
[examples/dev](examples/dev/main.tf).

## What it creates

Two schedules per resource, one to start it and one to stop it, in a group of their
own. [EventBridge Scheduler](https://docs.aws.amazon.com/scheduler/latest/UserGuide/managing-targets-universal.html)
calls the AWS API directly: there is no Lambda, no server and no code to keep up to
date.

| | On | Off |
|---|---|---|
| ECS services | Their tasks come back, as many as `desired_count` says | Zero tasks |
| EC2 instances | Started | Stopped, the disk stays |
| RDS instances | Started 15 minutes before the rest | Stopped, the data stays |

## Why it is safe to leave alone

- **It refuses production.** Anything called `prod` or `production` is rejected before
  it reaches AWS.
- **It only reaches what you list.** The role has one permission per resource, and no
  wildcards.
- **It follows your clock.** The hours are the ones of your time zone, daylight saving
  time included.

## Inputs

| Name | What it is | Default |
|---|---|---|
| `name` | Name of the environment. It prefixes everything the module creates | |
| `time_zone` | Time zone of the working hours, like `Europe/Berlin` | |
| `start`, `stop` | Hours it runs, as `HH:MM`, on the same day | `08:00`, `20:00` |
| `days` | Days it runs | Monday to Friday |
| `database_lead` | Minutes that databases start before the rest | `15` |
| `ecs_services` | Services with their cluster and number of tasks | none |
| `ec2_instances` | IDs of the instances | none |
| `rds_instances` | Identifiers of the databases | none |

Outputs: `schedules` says what runs and when, `hours_on` counts the hours a week, and
`start_now` and `stop_now` give the commands for the day someone works on a Saturday.

## Before you use it

- Only what is charged by the hour stops: tasks, instances and databases. Disks, IP
  addresses and load balancers are charged as always.
- If Terraform also manages the ECS service, add
  `lifecycle { ignore_changes = [desired_count] }` to it. Otherwise the next `apply`
  turns it back on.
- A service with auto scaling needs a minimum of zero tasks, for the same reason.
- An instance with a disk encrypted with your own KMS key needs one more permission to
  start: `kms:CreateGrant` on that key.
- It has no calendar: on a holiday it starts like on any other weekday.

## Checks

On every push, `terraform test` reads the plan against a mocked AWS: the hours in each
time zone, the tasks that come back, what the role can reach and that production is
rejected. Checkov looks for insecure settings, and the calculator has its own tests.
None of it needs an AWS account:

```bash
terraform init && terraform test
node --test
```

When everything passes on `main`, the same workflow publishes the page.

## Licence

[MIT](LICENSE). The typeface is a subset of
[Mona Sans](https://github.com/github/mona-sans), under the
[SIL Open Font License](site/fonts/OFL.txt).
