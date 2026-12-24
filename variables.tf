variable "name" {
  description = "Name of the environment. It prefixes everything the module creates."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,29}$", var.name))
    error_message = "Use up to 30 lowercase letters, numbers and hyphens, starting with a letter."
  }

  validation {
    condition     = !can(regex("(^|[^a-z])prod(uction)?([^a-z]|$)", var.name))
    error_message = "This environment is called prod. The module is for environments that can be off."
  }
}

variable "time_zone" {
  description = "Time zone of the working hours, like Europe/Berlin. Daylight saving time is followed."
  type        = string
}

variable "start" {
  description = "Time everything starts, as HH:MM."
  type        = string
  default     = "08:00"

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.start))
    error_message = "Use a 24-hour time, like 08:00."
  }
}

variable "stop" {
  description = "Time everything stops, as HH:MM. It has to be later than start, on the same day."
  type        = string
  default     = "20:00"

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.stop))
    error_message = "Use a 24-hour time, like 20:00."
  }

  validation {
    condition     = try(tonumber(replace(var.stop, ":", "")) > tonumber(replace(var.start, ":", "")), true)
    error_message = "The day has to stop after it starts."
  }
}

variable "days" {
  description = "Days it runs."
  type        = set(string)
  default     = ["MON", "TUE", "WED", "THU", "FRI"]

  validation {
    condition = length(var.days) > 0 && alltrue([
      for day in var.days : contains(["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"], day)
    ])
    error_message = "Use at least one of MON, TUE, WED, THU, FRI, SAT and SUN."
  }
}

variable "database_lead" {
  description = "Minutes that databases start before the rest, so they are ready when the services arrive."
  type        = number
  default     = 15

  validation {
    condition     = var.database_lead >= 0 && var.database_lead <= 60 && floor(var.database_lead) == var.database_lead
    error_message = "Use a whole number of minutes, from 0 to 60."
  }
}

variable "ecs_services" {
  description = "ECS services, under any name you like. They come back with desired_count tasks."
  type = map(object({
    cluster       = string
    service       = string
    desired_count = optional(number, 1)
  }))
  default = {}

  validation {
    condition     = !can(regex("(^|[^a-z])prod(uction)?([^a-z]|$)", lower(jsonencode(var.ecs_services))))
    error_message = "One of these services is called prod. The module is for environments that can be off."
  }
}

variable "ec2_instances" {
  description = "IDs of the EC2 instances, under any name you like."
  type        = map(string)
  default     = {}

  validation {
    condition     = !can(regex("(^|[^a-z])prod(uction)?([^a-z]|$)", lower(jsonencode(var.ec2_instances))))
    error_message = "One of these instances is called prod. The module is for environments that can be off."
  }
}

variable "rds_instances" {
  description = "Identifiers of the RDS instances, under any name you like."
  type        = map(string)
  default     = {}

  validation {
    condition     = !can(regex("(^|[^a-z])prod(uction)?([^a-z]|$)", lower(jsonencode(var.rds_instances))))
    error_message = "One of these databases is called prod. The module is for environments that can be off."
  }
}
