output "schedules" {
  description = "What runs, and when."
  value       = { for key, schedule in aws_scheduler_schedule.this : key => "${schedule.schedule_expression} ${schedule.schedule_expression_timezone}" }
}

output "hours_on" {
  description = "Hours a week that the environment is on, out of 168."
  value       = length(var.days) * (local.stop - local.start) / 60
}

output "start_now" {
  description = "Commands to turn everything on outside the schedule, databases first."
  value       = [for resource in concat(values(local.databases), values(local.instances), values(local.services)) : resource.start.command]
}

output "stop_now" {
  description = "Commands to turn everything off right away."
  value       = [for resource in concat(values(local.services), values(local.instances), values(local.databases)) : resource.stop.command]
}
