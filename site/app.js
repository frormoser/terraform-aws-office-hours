import { DAYS, bars, clock, hoursOn, pin, plate, savings, terraform } from "./week.js"

const $ = (id) => document.getElementById(id)
const keys = [...document.querySelectorAll("[name=day]")]
const calm = matchMedia("(prefers-reduced-motion: reduce)")
const money = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD", maximumFractionDigits: 0 })
const MAX_COST = 1_000_000

/* ---------- State: the form, which can also come in the address ---------- */

function read() {
  return {
    days: keys.filter((key) => key.checked).map((key) => key.value),
    start: $("start").valueAsNumber,
    stop: $("stop").valueAsNumber,
    cost: Math.min(MAX_COST, Number($("cost").value.replace(/\D/g, ""))),
    zone: Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC",
  }
}

function fromAddress() {
  const query = new URLSearchParams(location.search)
  const number = (name, max) => (/^\d+$/.test(query.get(name) ?? "") ? Math.min(max, Number(query.get(name))) : null)
  const [start, stop, cost] = [number("start", 22), number("stop", 23), number("cost", MAX_COST)]
  if (start !== null && stop !== null && start < stop) {
    $("start").value = start
    $("stop").value = stop
  }
  if (cost !== null) $("cost").value = cost
  const days = DAYS.filter((_, i) => query.get("days")?.includes(String(i + 1)))
  if (days.length) keys.forEach((key) => (key.checked = days.includes(key.value)))
}

function toAddress({ days, start, stop, cost }) {
  const query = `?days=${days.map((day) => DAYS.indexOf(day) + 1).join("")}&start=${start}&stop=${stop}&cost=${cost}`
  history.replaceState(null, "", query)
}

/* ---------- Drawing ---------- */

const rows = DAYS.map(() => ({ from: 8, to: 20, up: 0 }))
const speed = DAYS.map(() => ({ from: 0, to: 0, up: 0 }))
let goal = []
let now = { day: 0, hour: 0 }
let frame = 0

const paint = () => ($("bars").innerHTML = bars(rows) + pin(now.day, now.hour, isOn() ? rows[now.day].up : 0))
const isOn = () => goal[now.day]?.up === 1 && now.hour >= goal[now.day].from && now.hour < goal[now.day].to

/** Springs move each bar to where the form says. */
function move() {
  let still = true
  rows.forEach((row, d) => {
    for (const side of ["from", "to", "up"]) {
      const stiff = side === "up" ? 0.13 : 0.2
      speed[d][side] = (speed[d][side] + (goal[d][side] - row[side]) * stiff) * 0.68
      row[side] += speed[d][side]
      if (Math.abs(speed[d][side]) + Math.abs(goal[d][side] - row[side]) > 0.004) still = false
      else row[side] = goal[d][side]
    }
  })
  paint()
  frame = still ? 0 : requestAnimationFrame(move)
}

function draw({ days, start, stop }) {
  goal = DAYS.map((day, d) => ({ from: start, to: stop, up: days.includes(day) ? 1 : 0, d }))
  if (calm.matches) {
    cancelAnimationFrame(frame)
    frame = 0
    goal.forEach(({ from, to, up }, d) => Object.assign(rows[d], { from, to, up }))
    paint()
  } else if (!frame) frame = requestAnimationFrame(move)
}

/* ---------- Numbers and code ---------- */

const shown = {}
/** Counts to the new value, in step with the bars. */
function count(id, value, format = String) {
  const from = shown[id] ?? value
  shown[id] = value
  const node = $(id)
  if (calm.matches || from === value) return void (node.textContent = format(value))
  const begin = performance.now()
  const step = (time) => {
    if (shown[id] !== value) return
    const t = Math.min(1, (time - begin) / 380)
    node.textContent = format(Math.round(from + (value - from) * (1 - (1 - t) ** 3)))
    if (t < 1) requestAnimationFrame(step)
  }
  requestAnimationFrame(step)
}

const escape = (text) => text.replace(/[&<>]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" })[c])
const paintCode = (code) =>
  escape(code).replace(/(#.*)|("[^"\n]*")/g, (_, comment, string) => (comment ? `<i>${comment}</i>` : `<b>${string}</b>`))

let code = ""
function update() {
  const state = read()
  const { percent, money: less } = savings(state)
  count("on", hoursOn(state))
  count("percent", percent, (n) => `${n}%`)
  count("less", less, (n) => money.format(n))
  $("range").textContent = `${clock(state.start)} to ${clock(state.stop)}`
  $("start").setAttribute("aria-valuetext", clock(state.start))
  $("stop").setAttribute("aria-valuetext", clock(state.stop))
  $("dual").style.setProperty("--from", state.start / 23)
  $("dual").style.setProperty("--to", state.stop / 23)
  code = terraform(state)
  $("code").innerHTML = paintCode(code)
  draw(state)
  tellNow()
  return state
}

function tellNow() {
  const date = new Date()
  now = { day: (date.getDay() + 6) % 7, hour: date.getHours() }
  const day = date.toLocaleDateString("en-US", { weekday: "long" })
  $("now").textContent = `Right now, ${day} at ${clock(now.hour)}, it would be ${isOn() ? "on" : "off"}.`
  $("now").parentElement.dataset.on = isOn()
}

/* ---------- Events ---------- */

$("form").addEventListener("input", (event) => {
  const [start, stop] = [$("start"), $("stop")]
  // The handles push each other, and at least one day stays on
  if (event.target === start && start.valueAsNumber >= stop.valueAsNumber) stop.value = start.valueAsNumber + 1
  if (event.target === stop && stop.valueAsNumber <= start.valueAsNumber) start.value = stop.valueAsNumber - 1
  if (stop.valueAsNumber <= start.valueAsNumber) start.value = stop.valueAsNumber - 1
  if (event.target.name === "day" && !keys.some((key) => key.checked)) event.target.checked = true
  toAddress(update())
})
$("form").addEventListener("submit", (event) => event.preventDefault())
$("cost").addEventListener("focus", (event) => event.target.select())
$("cost").addEventListener("blur", () => ($("cost").value = read().cost.toLocaleString("en-US")))

if (navigator.clipboard) {
  const label = $("copy").querySelector("span")
  $("copy").hidden = false
  $("copy").addEventListener("click", async () => {
    await navigator.clipboard.writeText(code)
    label.textContent = "Copied"
    setTimeout(() => (label.textContent = "Copy"), 2000)
  })
}

$("plate").innerHTML = plate()
fromAddress()
$("cost").value = read().cost.toLocaleString("en-US")
update()
setInterval(() => (tellNow(), frame || paint()), 60_000)
document.documentElement.classList.add("ready")
