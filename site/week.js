// The week, its numbers and its drawing. No DOM here, so the tests can use it.

export const DAYS = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
export const WEEK = 168

export const hoursOn = ({ days, start, stop }) => days.length * (stop - start)

/** Share of the week that stops being paid, and what it means on a monthly cost. */
export function savings({ days, start, stop, cost }) {
  const off = WEEK - hoursOn({ days, start, stop })
  return { off, percent: Math.round((off / WEEK) * 100), money: Math.round((cost * off) / WEEK) }
}

export const clock = (hour) => `${hour % 12 || 12} ${hour < 12 ? "am" : "pm"}`
const pad = (hour) => String(hour).padStart(2, "0") + ":00"

export function terraform({ days, start, stop, zone }) {
  const list = DAYS.filter((day) => days.includes(day)).map((day) => `"${day}"`)
  return `module "office_hours" {
  source = "github.com/frormoser/terraform-aws-office-hours?ref=v1.0.0"

  name      = "dev"
  time_zone = "${zone}"
  start     = "${pad(start)}"
  stop      = "${pad(stop)}"
  days      = [${list.join(", ")}]

  # What sleeps: use the names of your own resources
  ecs_services  = { api = { cluster = "dev", service = "api" } }
  rds_instances = { database = "dev-postgres" }
}
`
}

/* ---------- Drawing: hours go along x, days along y ---------- */

export const HOUR = 20
export const DAY = 31
export const VIEW = [-206, -16, 676, 398]
const C = Math.cos(Math.PI / 6)
const round = (value) => Math.round(value * 10) / 10

export const at = (x, y, z = 0) => [round((x - y) * C), round((x + y) / 2 - z)]
const points = (list) => list.map((p) => p.join(",")).join(" ")

/** Visible faces of a block that goes from [x0, y0] to [x1, y1]. */
export function block([x0, y0], [x1, y1], z, height) {
  const top = z + height
  return {
    top: points([at(x0, y0, top), at(x1, y0, top), at(x1, y1, top), at(x0, y1, top)]),
    left: points([at(x0, y1, z), at(x1, y1, z), at(x1, y1, top), at(x0, y1, top)]),
    right: points([at(x1, y0, z), at(x1, y1, z), at(x1, y1, top), at(x1, y0, top)]),
  }
}

export const faces = (tone, f) =>
  `<g class="${tone}"><polygon class="l" points="${f.left}"/><polygon class="r" points="${f.right}"/><polygon class="t" points="${f.top}"/></g>`

/** Everything that doesn't change: the plate, its grid and the names. */
export function plate() {
  const W = 24 * HOUR
  const D = 7 * DAY
  const line = (a, b, strong) => `<path class="grid${strong ? " strong" : ""}" d="M${at(...a)}L${at(...b)}"/>`
  let out = faces("plate", block([-8, -8], [W + 8, D + 8], -12, 12))
  for (let h = 0; h <= 24; h++) out += line([h * HOUR, 0], [h * HOUR, D], h % 6 === 0)
  for (let d = 0; d <= 7; d++) out += line([0, d * DAY], [W, d * DAY], d === 0 || d === 5 || d === 7)
  for (const h of [0, 6, 12, 18, 24]) {
    const [x, y] = at(h * HOUR, D + 34)
    out += `<text${h % 24 ? "" : ' class="edge"'} x="${x}" y="${y + 5}" text-anchor="middle">${h === 12 ? "noon" : clock(h % 24)}</text>`
  }
  DAYS.forEach((day, d) => {
    const [x, y] = at(W + 24, (d + 0.5) * DAY)
    // On a phone there is only room for the initial
    out += `<text class="day" x="${x}" y="${y + 5}">${day[0]}<tspan>${day.slice(1).toLowerCase()}</tspan></text>`
  })
  return out
}

/** One bar per day. Each row is { from, to, up }, where up goes from 0 to 1. */
export function bars(rows) {
  let shadows = ""
  let out = ""
  rows.forEach(({ from, to, up }, d) => {
    if (up < 0.02 || to - from < 0.02) return
    const height = 25 * up
    const [a, b] = [from * HOUR, to * HOUR]
    const [y0, y1] = [d * DAY + 5, (d + 1) * DAY - 5]
    const reach = height * 0.62
    shadows += `<polygon class="shadow" points="${points([at(a, y1), at(b, y1), at(b + reach * 0.4, y1 - reach), at(b + reach * 0.4, y0 - reach), at(a + reach * 0.4, y0 - reach), at(a, y0)])}"/>`
    out += faces("on", block([a, y0], [b, y1], 0, height))
    // One notch per hour, to be able to count them
    let notches = ""
    for (let h = Math.ceil(from + 0.05); h < to - 0.05; h++) notches += `M${at(h * HOUR, y0, height)}L${at(h * HOUR, y1, height)}L${at(h * HOUR, y1)}`
    out += `<path class="notch" d="${notches}"/>`
  })
  return shadows + out
}

/** Pin over the current hour. */
export function pin(day, hour, up) {
  const x = (hour + 0.5) * HOUR
  const y = (day + 0.5) * DAY
  const z = up * 25
  const [bx, by] = at(x, y, z)
  const [tx, ty] = at(x, y, z + 34)
  return `<ellipse class="spot" cx="${bx}" cy="${by}" rx="6" ry="3.5"/><path class="stick" d="M${bx},${by}L${tx},${ty}"/><circle class="head" cx="${tx}" cy="${ty}" r="6.5"/>`
}
