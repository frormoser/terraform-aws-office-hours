import assert from "node:assert/strict"
import test from "node:test"
import { DAYS, bars, clock, hoursOn, savings, terraform } from "../site/week.js"

const office = { days: DAYS.slice(0, 5), start: 8, stop: 20, cost: 500, zone: "Europe/Berlin" }

test("office hours are 60 of the 168 hours of the week", () => {
  assert.equal(hoursOn(office), 60)
  assert.deepEqual(savings(office), { off: 108, percent: 64, money: 321 })
})

test("the saving is part of the cost, never more", () => {
  for (let start = 0; start < 23; start++)
    for (let stop = start + 1; stop < 24; stop++)
      for (let n = 1; n <= 7; n++) {
        const { off, percent, money } = savings({ days: DAYS.slice(0, n), start, stop, cost: 1000 })
        assert.equal(off + n * (stop - start), 168)
        assert.ok(percent >= 0 && percent <= 99 && money >= 0 && money < 1000)
      }
})

test("the Terraform has the hours on screen, with the days in order", () => {
  const code = terraform({ ...office, days: ["SUN", "MON"], start: 9, stop: 18 })
  assert.match(code, /days {6}= \["MON", "SUN"\]/)
  assert.match(code, /start {5}= "09:00"/)
  assert.match(code, /stop {6}= "18:00"/)
  assert.match(code, /time_zone = "Europe\/Berlin"/)
})

test("the clock is written as people say it", () => {
  assert.deepEqual([0, 8, 12, 20].map(clock), ["12 am", "8 am", "12 pm", "8 pm"])
})

test("each day that is on has a bar, with a notch between its hours", () => {
  const drawing = bars(DAYS.map((_, d) => ({ from: 8, to: 20, up: d < 5 ? 1 : 0 })))
  assert.equal(drawing.match(/class="t"/g).length, 5)
  assert.equal(drawing.match(/M/g).length, 5 * 11)
})
